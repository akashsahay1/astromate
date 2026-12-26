import { NextRequest, NextResponse } from 'next/server';
import { deleteKyc } from '@/lib/pandit-kyc';
import DatabaseService from '@/lib/database';
import { getAuthUser, unauthorized } from '@/lib/security';

// In-app account deletion (App Store 5.1.1(v), Play user-data policy).
// Personal data is removed and the account closed; orders/transactions keep only the user_id
// (needed for tax and refunds). The same email/phone can sign up again as a new account.
export async function DELETE(request: NextRequest) {
  const auth = await getAuthUser(request);
  if (!auth) return unauthorized();

  const users = await DatabaseService.getCollection('users');
  const user = await users.findOne({ user_id: auth.userId });
  if (!user || user.account_status === 'deleted') {
    return NextResponse.json({ success: false, error: 'NOT_FOUND', message: 'Account not found' }, { status: 404 });
  }
  if (['administrator', 'admin', 'manager'].includes(String(user.user_type))) {
    return NextResponse.json({ success: false, error: 'FORBIDDEN', message: 'Staff accounts are removed from the admin panel' }, { status: 403 });
  }

  const now = new Date();
  await users.updateOne({ _id: user._id }, {
    $set: {
      account_status: 'deleted',
      deleted_at: now,
      full_name: 'Deleted user',
      email_address: `deleted+${user.user_id}@astromate.invalid`,
      is_online: false,
      updated_at: now,
    },
    $unset: {
      phone_number: '', country_code: '', password: '', google_id: '', google_access_token: '', apple_id: '', firebase_uid: '',
      profile_image: '', profile_image_id: '', social_auth_profile_image: '', gender: '', date_of_birth: '',
      birth_time: '', birth_place: '', address: '', city: '', state: '', zip: '', bio: '', bank_details: '',
      pan_card_id: '', pandit_profile: '', fcm_token: '', fcm_token_updated_at: '', voip_token: '', refresh_token: '', refresh_tokens: '',
    },
  });

  // Saved addresses and cart are personal data with no record-keeping need
  await Promise.all([
    (await DatabaseService.getCollection('addresses')).deleteMany({ user_id: auth.userId }),
    (await DatabaseService.getCollection('carts')).deleteMany({ user_id: auth.userId }),
    (await DatabaseService.getCollection('cart_items')).deleteMany({ user_id: auth.userId }),
    deleteKyc(auth.userId),
  ]).catch(e => console.error('delete-account cleanup:', e));

  return NextResponse.json({ success: true, message: 'Your account has been deleted.' });
}
