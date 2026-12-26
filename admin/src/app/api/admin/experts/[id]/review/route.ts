import { NextRequest, NextResponse } from 'next/server';
import { ObjectId } from 'mongodb';
import DatabaseService from '@/lib/database';
import { getAuthUser } from '@/lib/security';
import { denyAccountAccess } from '@/lib/staff-access';
import { expertMissing } from '@/lib/expert-profile';
import { emailService } from '@/lib/email-service';
import { alertUser } from '@/lib/alerts';
import { NotificationType } from '@/lib/notifications';

// Approve or reject an astrologer/pandit application. Only the decision (and a reason for rejecting) is needed —
// the admin never has to fill in the applicant's details. Admin-only via middleware (/api/admin/*).
export async function POST(request: NextRequest, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const { decision, reason } = (await request.json().catch(() => ({}))) as { decision?: string; reason?: string };
  if (!ObjectId.isValid(id) || !['approve', 'reject'].includes(String(decision))) {
    return NextResponse.json({ success: false, message: 'Choose approve or reject' }, { status: 400 });
  }
  const users = await DatabaseService.getCollection('users');
  const u = await users.findOne({ _id: new ObjectId(id), user_type: { $in: ['astrologer', 'pandit'] } });
  if (!u) return NextResponse.json({ success: false, message: 'Application not found' }, { status: 404 });
  const denied = await denyAccountAccess(request, [u.user_type]);
  if (denied) return denied;

  const why = String(reason ?? '').trim();
  if (decision === 'reject' && why.length < 5) {
    return NextResponse.json({ success: false, message: 'Please give a reason (at least 5 characters). The applicant sees it.' }, { status: 400 });
  }
  if (decision === 'approve') {
    const missing = expertMissing(u);
    if (missing.length) {
      return NextResponse.json({ success: false, missing_fields: missing, message: `The application is missing: ${missing.join(', ')}` }, { status: 400 });
    }
  }

  const admin = await getAuthUser(request);
  const approved = decision === 'approve';
  await users.updateOne({ _id: u._id }, {
    $set: approved
      ? { verification_status: 'verified', account_status: 'active', verification_status_message: '', verified_at: new Date(), verified_by: admin?.userId ?? 'admin', updated_at: new Date() }
      : { verification_status: 'rejected', is_online: false, verification_status_message: why, verified_at: null, verified_by: null, updated_at: new Date() },
  });

  const status = approved ? 'verified' : 'rejected';
  const person = { name: String(u.full_name || ''), email: String(u.email_address || ''), user_type: String(u.user_type) };
  if (person.email) {
    emailService.sendAstrologerStatusNotification(person, status, why || undefined).catch(e => console.error('applicant decision email failed:', e));
  }
  alertUser(String(u.user_id), approved ? 'Your profile is approved' : 'Your profile needs changes',
    approved ? (u.user_type === 'pandit' ? 'Welcome to Astromate! Puja and mantra bookings assigned to you will show in the app.' : 'Welcome to Astromate! You can now go online and take consultations.') : `${why || 'Please update your profile'}. Open the app to fix it and resubmit.`,
    { status }, approved ? NotificationType.ASTROLOGER_APPROVED : NotificationType.ASTROLOGER_REJECTED);
  emailService.sendAdminAstrologerDecision(person, status, why || undefined).catch(e => console.error('admin decision email failed:', e));
  return NextResponse.json({ success: true, verification_status: status });
}
