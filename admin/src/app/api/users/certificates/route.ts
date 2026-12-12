import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser } from '@/lib/security';
import { UploadService } from '@/lib/upload-service';

// An astrologer's / pandit's certificates (name + photo), shown on their public profile.
// Same lock as the rest of the expert profile (users/profile): editable until submitted for review,
// read-only while under review and after approval (support changes them then).
export type Certificate = { id: string; name: string; media_id: string; url: string; added_at: Date };
const EXPERTS = ['astrologer', 'pandit'];
const MAX = 10;
const fail = (status: number, error: string, message: string) => NextResponse.json({ success: false, error, message }, { status });

async function expert(request: NextRequest) {
  const auth = await getAuthUser(request);
  if (!auth) return null;
  const u = await (await DatabaseService.getCollection('users')).findOne({ user_id: auth.userId });
  return u && EXPERTS.includes(String(u.user_type)) ? u : null;
}
const locked = (u: Record<string, unknown>) =>
  u.verification_status === 'verified' || (!!u.profile_submitted_at && u.verification_status !== 'rejected');
const lockedMessage = (u: Record<string, unknown>) => u.verification_status === 'verified'
  ? 'Your profile is approved. To change your certificates, please contact support@astromate.online.'
  : 'Your profile is under review and cannot be changed right now.';

export async function GET(request: NextRequest) {
  const u = await expert(request);
  if (!u) return fail(401, 'UNAUTHORIZED', 'Astrologer or pandit authentication required');
  return NextResponse.json({ success: true, data: { certificates: u.certificates || [], locked: locked(u) } });
}

/** multipart: name (text), file (image) → adds one certificate. */
export async function POST(request: NextRequest) {
  const u = await expert(request);
  if (!u) return fail(401, 'UNAUTHORIZED', 'Astrologer or pandit authentication required');
  if (locked(u)) return fail(403, 'PROFILE_LOCKED', lockedMessage(u));
  const form = await request.formData().catch(() => null);
  const name = String(form?.get('name') || '').trim().slice(0, 120);
  const file = form?.get('file');
  if (name.length < 2) return fail(400, 'INVALID_NAME', 'Enter the certificate name');
  if (!(file instanceof File) || !file.size) return fail(400, 'NO_FILE', 'Add a photo of the certificate');
  if ((u.certificates || []).length >= MAX) return fail(400, 'TOO_MANY', `You can add up to ${MAX} certificates`);
  const up = await UploadService.uploadFile({ file, fileType: 'certificate', uploadedBy: String(u.user_id), associatedRecord: String(u.user_id) });
  if (!up.success || !up.file_id || !up.file_path) return fail(400, 'UPLOAD_FAILED', up.error || 'Could not upload the photo');
  const cert: Certificate = { id: `cert_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`, name, media_id: up.file_id, url: up.file_path, added_at: new Date() };
  await (await DatabaseService.getCollection('users')).updateOne({ user_id: u.user_id }, { $push: { certificates: cert } as never, $set: { updated_at: new Date() } });
  return NextResponse.json({ success: true, data: { certificate: cert } }, { status: 201 });
}

/** ?id=cert_… → removes one certificate. */
export async function DELETE(request: NextRequest) {
  const u = await expert(request);
  if (!u) return fail(401, 'UNAUTHORIZED', 'Astrologer or pandit authentication required');
  if (locked(u)) return fail(403, 'PROFILE_LOCKED', lockedMessage(u));
  const id = request.nextUrl.searchParams.get('id') || '';
  const r = await (await DatabaseService.getCollection('users')).updateOne({ user_id: u.user_id }, { $pull: { certificates: { id } } as never, $set: { updated_at: new Date() } });
  if (!r.modifiedCount) return fail(404, 'NOT_FOUND', 'Certificate not found');
  return NextResponse.json({ success: true });
}
