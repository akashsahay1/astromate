import { NextRequest, NextResponse } from 'next/server';
import { ObjectId } from 'mongodb';
import DatabaseService from '@/lib/database';
import { getAuthUser, unauthorized } from '@/lib/security';
import { emailService } from '@/lib/email-service';

// App Store / Play require a way to report abusive user content: a participant reports a chat,
// we keep the report with the recent messages as evidence and email the admins.
const REASONS = ['abusive', 'spam', 'inappropriate', 'fraud', 'other'];
const esc = (v: unknown) => String(v ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));

export async function POST(request: NextRequest, { params }: { params: Promise<{ id: string }> }) {
  const auth = await getAuthUser(request);
  if (!auth) return unauthorized();
  const { id } = await params;
  if (!ObjectId.isValid(id)) {
    return NextResponse.json({ success: false, error: 'INVALID_SESSION', message: 'Invalid chat session' }, { status: 400 });
  }

  const body = await request.json().catch(() => ({}));
  const reason = REASONS.includes(body.reason) ? body.reason : 'other';
  const details = String(body.details ?? '').trim().slice(0, 1000);

  const sessions = await DatabaseService.getCollection('sessions');
  const session = await sessions.findOne({ _id: new ObjectId(id) });
  if (!session || (session.user_id !== auth.userId && session.astrologer_id !== auth.userId)) {
    return NextResponse.json({ success: false, error: 'NOT_FOUND', message: 'Chat session not found' }, { status: 404 });
  }
  const reportedUserId = session.user_id === auth.userId ? session.astrologer_id : session.user_id;

  const recent = await (await DatabaseService.getCollection('chat_messages'))
    .find({ $or: [{ session_id: id }, { session_id: new ObjectId(id) }] })
    .sort({ created_at: -1 })
    .limit(20)
    .project({ sender_id: 1, sender_type: 1, content: 1, message: 1, created_at: 1 })
    .toArray();

  const reports = await DatabaseService.getCollection('reports');
  const doc = {
    type: 'chat',
    session_id: id,
    reporter_id: auth.userId,
    reporter_type: auth.userType,
    reported_user_id: reportedUserId,
    reason,
    details,
    recent_messages: recent.reverse(),
    status: 'open',
    created_at: new Date(),
  };
  await reports.insertOne(doc);

  const users = await DatabaseService.getCollection('users');
  const [reporter, reported] = await Promise.all([
    users.findOne({ user_id: auth.userId }, { projection: { full_name: 1, email_address: 1 } }),
    users.findOne({ user_id: reportedUserId }, { projection: { full_name: 1, email_address: 1 } }),
  ]);
  emailService.adminEmails().then(to => !to.length ? false : emailService.sendEmail({
    to,
    subject: `Chat reported (${reason}) - ${reported?.full_name ?? reportedUserId}`,
    html: emailService.layout(`<h2 style="margin:0 0 12px">A chat was reported</h2>
      <p><strong>Reported:</strong> ${esc(reported?.full_name)} (${esc(reportedUserId)})<br>
      <strong>By:</strong> ${esc(reporter?.full_name)} (${esc(auth.userId)}, ${esc(auth.userType)})<br>
      <strong>Reason:</strong> ${esc(reason)}<br><strong>Details:</strong> ${esc(details) || '—'}<br>
      <strong>Session:</strong> ${esc(id)}</p><p>The last ${recent.length} messages are stored with the report (collection <code>reports</code>).</p>`),
    text: `Chat ${id} reported by ${auth.userId} (${reason}): ${details}`,
  })).catch(e => console.error('report email failed:', e));

  return NextResponse.json({ success: true, message: 'Thanks — our team will review this chat within 24 hours.' });
}
