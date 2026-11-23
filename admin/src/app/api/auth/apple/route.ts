import { NextRequest, NextResponse } from 'next/server';
import { createRemoteJWKSet, jwtVerify } from 'jose';
import { loginOrRegister } from '@/lib/external-login';

// Sign in with Apple: the app sends Apple's identity token; we verify its signature against Apple's
// public keys, the issuer and that it was issued for our app (bundle id), then log in / sign up.
const APPLE_KEYS = createRemoteJWKSet(new URL('https://appleid.apple.com/auth/keys'));
const AUDIENCES = (process.env.APPLE_CLIENT_IDS || 'online.astromate').split(',').map(s => s.trim()).filter(Boolean);

export async function POST(request: NextRequest) {
  const body = await request.json().catch(() => ({}));
  const { identity_token, full_name, user_type } = body as { identity_token?: string; full_name?: string; user_type?: string };
  if (!identity_token) {
    return NextResponse.json({ success: false, error: 'MISSING_TOKEN', message: 'Apple identity token is required' }, { status: 400 });
  }
  let claims;
  try {
    ({ payload: claims } = await jwtVerify(identity_token, APPLE_KEYS, { issuer: 'https://appleid.apple.com', audience: AUDIENCES }));
  } catch {
    return NextResponse.json({ success: false, error: 'INVALID_APPLE_TOKEN', message: 'Apple sign-in could not be verified. Please try again.' }, { status: 401 });
  }
  const appleId = String(claims.sub);
  const email = typeof claims.email === 'string' ? claims.email : undefined; // may be a private relay address
  return loginOrRegister(request, {
    provider: 'apple',
    match: { apple_id: appleId },
    email,
    name: full_name,
    link: { apple_id: appleId, ...(email && { apple_email: email }) },
  }, user_type);
}
