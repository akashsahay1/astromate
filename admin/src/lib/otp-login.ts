import crypto from 'crypto';
import { NextRequest } from 'next/server';
import DatabaseService from './database';
import { emailService } from './email-service';
import { otpEmail } from './email-templates';
import { OTP_BYPASS_CODE, OTP_EXPIRY_MINUTES, MAX_OTP_ATTEMPTS, MAX_OTP_REQUESTS_PER_HOUR, generateOTP, isOtpTestPhone, formatPhoneNumber, isValidPhoneNumber } from './otp';

// Phone / Email code login (app + website, 2026-12-26). Codes live in their own collection, keyed by the
// phone or email, so no placeholder users are created before the code is checked; the account is found or
// created afterwards by loginOrRegister. Phones get the fixed 000000 while OTP_TEST_PHONES=* (no SMS until DLT);
// emails always get a real, emailed code.

export type Channel = 'phone' | 'email';
const STAFF = ['administrator', 'admin', 'manager'];
const hash = (code: string) => crypto.createHash('sha256').update(code).digest('hex');
const codes = () => DatabaseService.getCollection('otp_codes');

/** Normalised phone (+91XXXXXXXXXX) or lower-case email, or null when it isn't valid. */
export function normalise(channel: Channel, value: unknown): string | null {
  const v = String(value ?? '').trim();
  if (channel === 'phone') return isValidPhoneNumber(v) ? formatPhoneNumber(v) : null;
  const e = v.toLowerCase();
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e) ? e : null;
}

/** How existing users may have this phone / email stored. */
export function userMatch(channel: Channel, id: string) {
  if (channel === 'email') return { email_address: id };
  const digits = id.replace(/\D/g, '');
  return { phone_number: { $in: [id, digits, digits.slice(-10)] } };
}

export async function isStaff(channel: Channel, id: string) {
  const users = await DatabaseService.getCollection('users');
  const u = await users.findOne({ ...userMatch(channel, id), account_status: { $nin: ['deleted'] } }, { projection: { user_type: 1 } });
  return !!u && STAFF.includes(String(u.user_type));
}

/** Stores a fresh code and sends it. Returns 'limited' after MAX_OTP_REQUESTS_PER_HOUR sends. */
export async function sendCode(channel: Channel, id: string): Promise<{ ok: true; fixed: boolean } | { ok: false; error: 'limited' | 'send_failed' }> {
  const key = `${channel}:${id}`;
  const col = await codes();
  const now = new Date();
  const hourAgo = new Date(now.getTime() - 3600_000);
  const prev = await col.findOne({ key });
  const sends = ((prev?.sends as Date[]) || []).filter(d => new Date(d) > hourAgo);
  if (sends.length >= MAX_OTP_REQUESTS_PER_HOUR) return { ok: false, error: 'limited' };

  // ponytail: phones only get 000000 (OTP_TEST_PHONES=* or listed); real SMS goes here once DLT + provider exist
  const fixed = channel === 'phone' && isOtpTestPhone(id);
  if (channel === 'phone' && !fixed) return { ok: false, error: 'send_failed' };
  const code = fixed ? OTP_BYPASS_CODE : generateOTP();
  await col.updateOne({ key }, { $set: { key, code: hash(code), attempts: 0, expires_at: new Date(now.getTime() + OTP_EXPIRY_MINUTES * 60_000), sends: [...sends, now] } }, { upsert: true });
  if (channel === 'email' && !(await emailService.send(id, otpEmail(code)))) return { ok: false, error: 'send_failed' };
  return { ok: true, fixed };
}

/** Checks a code. A right code is used up only when [consume] (the account step may need a second call). */
export async function checkCode(channel: Channel, id: string, code: string, consume: boolean): Promise<'ok' | 'wrong' | 'expired' | 'too_many'> {
  const col = await codes();
  const key = `${channel}:${id}`;
  const doc = await col.findOne({ key });
  if (!doc?.code || new Date(doc.expires_at) < new Date()) return 'expired';
  if (doc.code !== hash(String(code))) {
    const attempts = (Number(doc.attempts) || 0) + 1;
    if (attempts >= MAX_OTP_ATTEMPTS) { await col.updateOne({ key }, { $unset: { code: '' } }); return 'too_many'; }
    await col.updateOne({ key }, { $set: { attempts } });
    return 'wrong';
  }
  if (consume) await col.updateOne({ key }, { $unset: { code: '' } });
  return 'ok';
}

export const ipOf = (request: NextRequest) => request.headers.get('x-forwarded-for')?.split(',')[0]?.trim() || 'unknown';
