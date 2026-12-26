import { NextRequest, NextResponse } from 'next/server';
import { ObjectId } from 'mongodb';
import DatabaseService from '@/lib/database';
import { denyAccountAccess } from '@/lib/staff-access';
import { ensureUserIdentity } from '@/lib/user-identity';
import { generateUserId } from '@/lib/custom-id';
import { emailService } from '@/lib/email-service';
import { parsePandit, panditFields } from '@/lib/pandit-profile';
import { saveAadhaar } from '@/lib/pandit-kyc';

const fail = (status: number, message: string) => NextResponse.json({ success: false, error: message, message }, { status });

/** Registers a pandit (no id) or saves changes to one, from the six-step form. Staff with the Pandits page only. */
export async function savePandit(request: NextRequest, id?: string) {
  const denied = await denyAccountAccess(request, ['pandit']);
  if (denied) return denied;
  const body = await request.json().catch(() => null);
  const { form, error } = parsePandit(body);
  if (error) return fail(400, error);

  const users = await DatabaseService.getCollection('users');
  const old = id === undefined ? null : ObjectId.isValid(id) ? await users.findOne({ _id: new ObjectId(id), user_type: 'pandit', account_status: { $ne: 'deleted' } }) : null;
  if (id !== undefined && !old) return fail(404, 'Pandit not found');

  // Sign-in looks an account up by phone or email across the app's roles, so neither may be shared
  const others = { ...(old && { _id: { $ne: old._id } }), account_status: { $ne: 'deleted' }, user_type: { $in: ['customer', 'astrologer', 'pandit', 'merch'] } };
  const { email, phone } = form;
  if (email && await users.findOne({ ...(old && { _id: { $ne: old._id } }), email_address: { $in: [email, String((body as { email?: string }).email).trim()] } })) return fail(409, 'Another account already uses this email');
  if (phone && await users.findOne({ ...others, phone_number: { $in: [phone, `+91${phone}`, `91${phone}`] } })) return fail(409, 'Another account already uses this phone number');

  const now = new Date();
  const photo = (body as { profile_image_id?: unknown }).profile_image_id;
  const set: Record<string, unknown> = {
    ...panditFields(form, old ?? {}), updated_at: now,
    ...(phone && { country_code: '+91' }),
    ...(typeof photo === 'string' && photo.startsWith('media_') && { profile_image_id: photo }),
  };
  let _id = old?._id as ObjectId | undefined;
  let user_id = String(old?.user_id ?? '');
  if (old) {
    // a changed address has not been proven to be theirs yet
    if (email !== String(old.email_address ?? '').toLowerCase()) set.email_verified = false;
    await users.updateOne({ _id: old._id }, { $set: set });
  } else {
    user_id = generateUserId();
    const commission = Number((await (await DatabaseService.getCollection('app_settings')).findOne({ type: 'general' }))?.commission?.defaultRate) || 25;
    ({ insertedId: _id } = await users.insertOne({
      profile_image_id: '', gender: '', address: '', state: '', zip: '', country: 'India', qualifications: [], pan_card_id: '',
      bank_details: { account_holder_name: '', account_number: '', bank_name: '', ifsc_code: '' },
      call_rate: 0, chat_rate: 0, video_rate: 0, commission_percentage: { call: commission, chat: commission, video: commission },
      ...set, user_id, user_type: 'pandit', auth_type: email ? 'email' : 'phone', password: null,
      account_status: 'pending_verification', verification_status: 'pending', verification_status_message: '', is_online: false, is_featured: false,
      wallet_balance: 0, total_sessions: 0, total_earnings: 0, rating: 0, reviews_count: 0, created_at: now, last_login: null,
    }));
    await ensureUserIdentity(_id!);
  }
  if (form.aadhaar) await saveAadhaar(user_id, form.aadhaar);
  if (!old && email) emailService.sendWelcomeEmail({ name: String(set.full_name), email, user_type: 'pandit' }).catch(e => console.error('pandit welcome email failed:', e));
  const u = await users.findOne({ _id }, { projection: { password: 0 } });
  return NextResponse.json({ success: true, data: { _id, user_id, display_id: u?.display_id, full_name: u?.full_name } }, { status: old ? 200 : 201 });
}
