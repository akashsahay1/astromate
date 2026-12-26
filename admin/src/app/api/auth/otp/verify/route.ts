import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { loginOrRegister } from '@/lib/external-login';
import { type Channel, normalise, userMatch, checkCode } from '@/lib/otp-login';

// Step 2 of Phone / Email login: { channel, value, code, user_type?, full_name?, create? }.
// Existing account → logged in. New person: with full_name (website) or create:true (app, which asks the name
// on its own completion screen) the account is made; otherwise { needs_signup: true } and the code stays valid
// for the name step.
export async function POST(request: NextRequest) {
  const body = await request.json().catch(() => ({}));
  const channel: Channel = body.channel === 'email' ? 'email' : 'phone';
  const id = normalise(channel, body.value);
  if (!id || !/^\d{6}$/.test(String(body.code ?? ''))) {
    return NextResponse.json({ success: false, error: 'INVALID', message: 'Please enter the 6-digit code' }, { status: 400 });
  }
  const users = await DatabaseService.getCollection('users');
  const exists = !!(await users.findOne({ ...userMatch(channel, id), account_status: { $nin: ['deleted'] } }, { projection: { _id: 1 } }));
  const fullName = String(body.full_name ?? '').trim();
  const willLogin = exists || !!fullName || body.create === true;

  const res = await checkCode(channel, id, String(body.code), willLogin);
  if (res !== 'ok') {
    const message = { wrong: 'That code is not right. Please check and try again.', expired: 'This code has expired. Please ask for a new one.', too_many: 'Too many wrong tries. Please ask for a new code.' }[res];
    return NextResponse.json({ success: false, error: res.toUpperCase(), message }, { status: res === 'wrong' ? 400 : 410 });
  }
  if (!willLogin) return NextResponse.json({ success: true, data: { needs_signup: true } });

  return loginOrRegister(request, {
    provider: channel,
    match: userMatch(channel, id),
    ...(channel === 'email' ? { email: id } : { phone: id }),
    name: fullName,
    link: channel === 'email' ? { email_verified: true } : { phone_verified: true },
  }, body.user_type);
}
