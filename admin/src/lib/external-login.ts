import { NextRequest, NextResponse } from 'next/server';
import { recordLogin } from './login-history';
import { ensureUserIdentity } from './user-identity';
import { ObjectId, type Document } from 'mongodb';
import DatabaseService from './database';
import { JWTSecurity } from './security';
import { generateUserId } from './custom-id';
import { emailService } from './email-service';
import { Media } from '@/models';

// Shared by Sign in with Apple, Firebase phone and Phone / Email code login: the identity is already verified by the
// caller; here we find or create the Astromate user and return the same payload as /auth/login.

export const APP_ROLES = ['customer', 'astrologer', 'pandit', 'merch'] as const;
const STAFF = ['administrator', 'admin', 'manager'];

type Identity = {
  provider: 'apple' | 'phone' | 'email';
  match: Document;            // how to find an existing user, e.g. { apple_id } or phone variants
  email?: string;
  phone?: string;
  name?: string;
  link: Document;             // fields to store on the user for this provider
};

export async function loginOrRegister(request: NextRequest, id: Identity, requestedRole?: string) {
  const users = await DatabaseService.getCollection('users');
  let user: Document | null = await users.findOne({ ...id.match, account_status: { $nin: ['deleted'] } });
  if (!user && id.email) user = await users.findOne({ email_address: id.email.toLowerCase(), account_status: { $nin: ['deleted'] } });

  if (user && STAFF.includes(String(user.user_type))) {
    return NextResponse.json({ success: false, error: 'STAFF_ACCOUNT', message: 'Admin and manager accounts use the admin panel, not the app.' }, { status: 403 });
  }
  if (user?.account_status === 'banned') {
    return NextResponse.json({ success: false, error: 'ACCOUNT_BANNED', message: 'This account has been suspended. Please contact support.' }, { status: 403 });
  }

  const now = new Date();
  let isNew = false;
  if (!user) {
    const role = (APP_ROLES as readonly string[]).includes(String(requestedRole)) ? String(requestedRole) : 'customer';
    const doc: Document = {
      _id: new ObjectId(),
      user_id: generateUserId(),
      full_name: (id.name || '').trim() || (id.provider === 'apple' ? 'Apple user' : 'Astromate user'),
      email_address: id.email?.toLowerCase() || '',
      phone_number: id.phone || '',
      user_type: role,
      auth_type: id.provider,
      account_status: ['astrologer', 'pandit', 'merch'].includes(role) ? 'pending_verification' : 'active',
      verification_status: 'unverified',
      is_online: false,
      wallet_balance: 0,
      email_verified: !!id.email,
      phone_verified: id.provider === 'phone',
      failed_login_attempts: 0,
      login_count: 0,
      created_at: now,
      updated_at: now,
      ...id.link,
    };
    await users.insertOne(doc);
    Object.assign(doc, await ensureUserIdentity(doc._id as ObjectId));
    user = doc;
    isNew = true;
    if (doc.email_address) {
      const mailUser = { name: String(doc.full_name), email: String(doc.email_address), user_type: role, createdAt: now };
      emailService.sendWelcomeEmail(mailUser).catch(e => console.error('welcome email failed:', e));
      if (['astrologer', 'pandit', 'merch'].includes(role)) emailService.sendAdminSignupNotification(mailUser).catch(e => console.error('admin signup email failed:', e));
    }
  } else {
    await users.updateOne({ _id: user._id }, { $set: { ...id.link, last_login: now, updated_at: now }, $inc: { login_count: 1 } });
  }

  if (!user) throw new Error('user not resolved');
  const session_id = crypto.randomUUID();
  await recordLogin(request, user.user_id, id.provider);
  const accessToken = JWTSecurity.generateAccessToken({
    userId: user.user_id, email: user.email_address, full_name: user.full_name,
    user_type: user.user_type, account_status: user.account_status, session_id,
  });
  const refreshToken = JWTSecurity.generateRefreshToken({ userId: user.user_id, session_id });
  const host = request.headers.get('host') || 'api.astromate.online';
  const profileImage = await Media.resolveProfileImage(user, `https://${host}`);

  return NextResponse.json({
    success: true,
    message: isNew ? 'Account created' : 'Login successful',
    data: {
      is_new_user: isNew,
      user: {
        id: user.user_id, full_name: user.full_name, email_address: user.email_address || '', username: user.username || '', display_id: user.display_id || '',
        phone_number: user.phone_number || '', user_type: user.user_type, account_status: user.account_status,
        verification_status: user.verification_status || 'unverified', auth_type: user.auth_type || id.provider,
        profile_image: profileImage || '', wallet_balance: user.wallet_balance || 0, is_online: false,
        gender: user.gender || '', date_of_birth: user.date_of_birth || '', birth_time: user.birth_time || '',
        birth_place: user.birth_place || '', created_at: user.created_at, updated_at: now,
      },
      access_token: accessToken,
      refresh_token: refreshToken,
      expires_in: 7776000,
    },
  });
}
