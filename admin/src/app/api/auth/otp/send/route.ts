import { NextRequest, NextResponse } from 'next/server';
import { rateLimiter } from '@/lib/rate-limiter';
import { type Channel, normalise, isStaff, sendCode } from '@/lib/otp-login';

// Step 1 of Phone / Email login: { channel: 'phone' | 'email', value }. See lib/otp-login.ts.
export async function POST(request: NextRequest) {
  const body = await request.json().catch(() => ({}));
  const channel: Channel = body.channel === 'email' ? 'email' : 'phone';
  const id = normalise(channel, body.value);
  if (!id) {
    return NextResponse.json({ success: false, error: 'INVALID', message: channel === 'email' ? 'Please enter a valid email address' : 'Please enter a valid mobile number' }, { status: 400 });
  }
  const ip = await rateLimiter.checkLimit(request, 'otp-send', { windowMs: 3600_000, max: 30 });
  if (!ip.allowed) return NextResponse.json({ success: false, error: 'RATE_LIMITED', message: 'Too many codes requested. Please try again later.' }, { status: 429 });
  if (await isStaff(channel, id)) {
    return NextResponse.json({ success: false, error: 'STAFF_ACCOUNT', message: 'Admin and manager accounts use the admin panel.' }, { status: 403 });
  }
  const r = await sendCode(channel, id);
  if (!r.ok) {
    return r.error === 'limited'
      ? NextResponse.json({ success: false, error: 'RATE_LIMITED', message: 'Too many codes requested. Please try again after an hour.' }, { status: 429 })
      : NextResponse.json({ success: false, error: 'SEND_FAILED', message: channel === 'email' ? 'Could not send the email. Please try again.' : 'SMS login is not available yet. Please use email.' }, { status: 503 });
  }
  return NextResponse.json({ success: true, data: { sent_to: id, fixed_code: r.fixed, expires_in: 600 } });
}
