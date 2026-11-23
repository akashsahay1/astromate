import { NextRequest, NextResponse } from 'next/server';
import { getFirebaseApp } from '@/lib/notifications';
import { loginOrRegister } from '@/lib/external-login';

// Phone login via Firebase Auth: Firebase sends and checks the SMS code in the app; the app sends us the
// resulting Firebase ID token, which we verify with the Admin SDK (project astromateonline) before logging in.
export async function POST(request: NextRequest) {
  const body = await request.json().catch(() => ({}));
  const { id_token, full_name, user_type } = body as { id_token?: string; full_name?: string; user_type?: string };
  if (!id_token) {
    return NextResponse.json({ success: false, error: 'MISSING_TOKEN', message: 'Firebase ID token is required' }, { status: 400 });
  }
  const app = getFirebaseApp();
  if (!app) {
    return NextResponse.json({ success: false, error: 'SERVICE_UNAVAILABLE', message: 'Phone login is temporarily unavailable' }, { status: 503 });
  }
  let decoded;
  try {
    decoded = await app.auth().verifyIdToken(id_token);
  } catch {
    return NextResponse.json({ success: false, error: 'INVALID_TOKEN', message: 'Phone verification failed. Please try again.' }, { status: 401 });
  }
  const phone = decoded.phone_number; // E.164, e.g. +919876543210
  if (!phone) {
    return NextResponse.json({ success: false, error: 'NO_PHONE', message: 'This sign-in is not a verified phone number' }, { status: 400 });
  }
  // Existing users may have the number stored as +91XXXXXXXXXX, 91XXXXXXXXXX or 10 digits (+ country_code)
  const digits = phone.replace(/\D/g, '');
  const local10 = digits.slice(-10);
  return loginOrRegister(request, {
    provider: 'phone',
    match: { $or: [{ firebase_uid: decoded.uid }, { phone_number: { $in: [phone, digits, local10] } }] },
    phone,
    name: full_name,
    link: { firebase_uid: decoded.uid, phone_verified: true },
  }, user_type);
}
