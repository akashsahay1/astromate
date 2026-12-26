import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser, unauthorized } from '@/lib/security';
import { type Channel, normalise, userMatch, sendCode, checkCode } from '@/lib/otp-login';

// Add or change the logged-in user's mobile number or email (website + app profile), proved with the same
// 6-digit code as Phone / Email login: { action: 'send' | 'verify', channel, value, code? }.
// A number or email already on another account is refused with a clear message, before any code is sent.
export async function POST(request: NextRequest) {
  const me = await getAuthUser(request);
  if (!me) return unauthorized();
  const body = await request.json().catch(() => ({}));
  const channel: Channel = body.channel === 'email' ? 'email' : 'phone';
  const id = normalise(channel, body.value);
  if (!id) {
    return NextResponse.json({ success: false, error: 'INVALID', message: channel === 'email' ? 'Please enter a valid email address' : 'Please enter a valid mobile number' }, { status: 400 });
  }
  const users = await DatabaseService.getCollection('users');
  const mine = await users.findOne({ user_id: me.userId, ...userMatch(channel, id) }, { projection: { _id: 1 } });
  if (mine) return NextResponse.json({ success: false, error: 'SAME', message: channel === 'email' ? 'This is already your email.' : 'This is already your number.' }, { status: 400 });
  const taken = await users.findOne({ user_id: { $ne: me.userId }, account_status: { $ne: 'deleted' }, ...userMatch(channel, id) }, { projection: { _id: 1 } });
  if (taken) {
    return NextResponse.json({ success: false, error: 'IN_USE', message: channel === 'email' ? 'This email is already used by another Astromate account.' : 'This number is already used by another Astromate account.' }, { status: 409 });
  }

  if (body.action !== 'verify') {
    const r = await sendCode(channel, id);
    if (!r.ok) {
      return NextResponse.json({ success: false, error: r.error === 'limited' ? 'RATE_LIMITED' : 'SEND_FAILED', message: r.error === 'limited' ? 'Too many codes requested. Please try again after an hour.' : 'Could not send the code. Please try again.' }, { status: r.error === 'limited' ? 429 : 503 });
    }
    return NextResponse.json({ success: true, data: { sent_to: id, fixed_code: r.fixed } });
  }

  const res = await checkCode(channel, id, String(body.code ?? ''), true);
  if (res !== 'ok') {
    const message = { wrong: 'That code is not right. Please check and try again.', expired: 'This code has expired. Please ask for a new one.', too_many: 'Too many wrong tries. Please ask for a new code.' }[res];
    return NextResponse.json({ success: false, error: res.toUpperCase(), message }, { status: res === 'wrong' ? 400 : 410 });
  }
  // Phone: the old Firebase login link goes too, so the previous number can't sign in to this account any more
  const update = channel === 'email'
    ? { $set: { email_address: id, email_verified: true, updated_at: new Date() } }
    : { $set: { phone_number: id, phone_verified: true, updated_at: new Date() }, $unset: { firebase_uid: '' } };
  await users.updateOne({ user_id: me.userId }, update);
  return NextResponse.json({ success: true, data: channel === 'email' ? { email_address: id } : { phone_number: id } });
}
