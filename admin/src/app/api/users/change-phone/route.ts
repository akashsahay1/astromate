import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser, unauthorized } from '@/lib/security';
import { getFirebaseApp } from '@/lib/notifications';

// Change the logged-in user's mobile number. The app proves the new number with Firebase phone OTP
// (same as login) and sends the resulting Firebase ID token; we take the number from that token,
// never from the request body, so nobody can claim a number they don't own.
export async function POST(request: NextRequest) {
  const me = await getAuthUser(request);
  if (!me) return unauthorized();
  const { id_token } = await request.json().catch(() => ({}));
  if (typeof id_token !== 'string' || !id_token) {
    return NextResponse.json({ success: false, message: 'Verification is missing. Please try again.' }, { status: 400 });
  }
  const app = getFirebaseApp();
  if (!app) return NextResponse.json({ success: false, message: 'Number change is unavailable right now.' }, { status: 503 });

  let decoded;
  try {
    decoded = await app.auth().verifyIdToken(id_token);
  } catch {
    return NextResponse.json({ success: false, message: 'Verification failed. Please try again.' }, { status: 401 });
  }
  const phone = decoded.phone_number; // E.164, e.g. +919876543210
  if (!phone) return NextResponse.json({ success: false, message: 'This is not a verified mobile number.' }, { status: 400 });
  const digits = phone.replace(/\D/g, '');
  const local10 = digits.slice(-10);

  const users = await DatabaseService.getCollection('users');
  // Phone login finds accounts by firebase_uid or number, so both must be free
  const taken = await users.findOne(
    { user_id: { $ne: me.userId }, account_status: { $ne: 'deleted' }, $or: [{ firebase_uid: decoded.uid }, { phone_number: { $in: [phone, digits, local10] } }] },
    { projection: { _id: 1 } },
  );
  if (taken) {
    return NextResponse.json({ success: false, message: 'This number is already used by another Astromate account.' }, { status: 409 });
  }

  // firebase_uid moves to the new number too, so the old number can no longer log in to this account
  const r = await users.updateOne(
    { user_id: me.userId },
    { $set: { phone_number: phone, phone_verified: true, firebase_uid: decoded.uid, updated_at: new Date() } },
  );
  if (!r.matchedCount) return NextResponse.json({ success: false, message: 'Account not found.' }, { status: 404 });
  console.log(`📱 [PHONE] ${me.userId} changed mobile number to ...${local10.slice(-4)}`);
  return NextResponse.json({ success: true, data: { phone_number: phone } });
}
