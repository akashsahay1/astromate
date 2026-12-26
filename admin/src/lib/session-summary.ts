import { ObjectId } from 'mongodb';
import DatabaseService from './database';
import { emailService } from './email-service';
import * as T from './email-templates';
import NotificationService from './notifications';

const KIND: Record<string, string> = { chat: 'Chat', voice_call: 'Audio call', call: 'Audio call', video_call: 'Video call', video: 'Video call' };

/**
 * After a paid call/chat ends: one debit / credit push and a summary email to the customer, the expert and the
 * admins. Sent once per session (summary_emailed_at), and only if money was actually debited.
 */
export async function sendSessionSummary(sessionId: string): Promise<void> {
  if (!ObjectId.isValid(sessionId)) return;
  const sessions = await DatabaseService.getCollection('sessions');
  const _id = new ObjectId(sessionId);
  const txns = await DatabaseService.getCollection('transactions');
  const sum = async (q: object) => (await txns.find({ session_id: sessionId, ...q }).toArray()).reduce((s, t) => s + Number(t.amount || 0), 0);
  const charged = await sum({ transaction_type: 'debit' });
  if (charged <= 0) return; // missed / declined / free: nothing to summarise

  // claim it atomically so the several end paths (app, socket, dropped call) send it once
  const session = await sessions.findOneAndUpdate(
    { _id, status: 'completed', summary_emailed_at: { $exists: false } },
    { $set: { summary_emailed_at: new Date() } },
  );
  if (!session) return;

  const users = await DatabaseService.getCollection('users');
  const projection = { full_name: 1, username: 1, email_address: 1 };
  const [customer, expert] = await Promise.all([
    users.findOne({ user_id: session.user_id }, { projection }),
    users.findOne({ user_id: session.astrologer_id }, { projection }),
  ]);
  const rate = Number(session.rate_per_minute) || 0;
  const c: T.Consultation = {
    id: sessionId,
    kind: KIND[session.session_type] || 'Consultation',
    customerName: customer?.full_name || 'Customer',
    expertName: expert?.username || expert?.full_name || 'Expert',
    startedAt: session.start_time || session.created_at,
    minutes: Number(session.duration_minutes) || (rate ? Math.round(charged / rate) : 0),
    rate: rate || (session.duration_minutes ? charged / Number(session.duration_minutes) : 0),
    charged,
    gst: { gst_rate: session.gst_rate, gst_amount: session.gst_amount, gst_mode: session.gst_mode },
    earned: await sum({ transaction_type: 'credit' }),
    commission: await sum({ transaction_type: 'commission' }),
  };
  const sessionType = String(session.session_type || 'chat');
  await Promise.all([
    NotificationService.sendSessionPaymentDebitNotification(session.user_id, sessionType, charged, c.minutes).catch(e => console.error('❌ [SUMMARY] debit push:', e)),
    c.earned > 0 ? NotificationService.sendSessionPaymentCreditNotification(session.astrologer_id, sessionType, c.earned, c.minutes).catch(e => console.error('❌ [SUMMARY] credit push:', e)) : null,
    emailService.send(customer?.email_address, T.consultationSummaryEmail(c)),
    emailService.send(expert?.email_address, T.consultationEarningsEmail(c)),
    emailService.toAdmins(T.adminConsultationEmail(c)),
  ]);
  console.log(`📧 [SUMMARY] Consultation summary sent for ${sessionId} (₹${charged})`);
}

/** Wait for the last per-minute charge to land, then send. Never throws. */
// ponytail: in-process timer; a restart within the delay skips that one email
export function scheduleSessionSummary(sessionId: string, delayMs = 15000): void {
  setTimeout(() => sendSessionSummary(sessionId).catch(e => console.error(`❌ [SUMMARY] ${sessionId}:`, e)), delayMs);
}
