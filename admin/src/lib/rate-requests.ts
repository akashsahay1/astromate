import { ObjectId } from 'mongodb';
import DatabaseService from './database';
import { validateSingleRate, type RateType } from './rate-validation';
import { emailService } from './email-service';
import * as T from './email-templates';
import NotificationService, { NotificationChannel, NotificationPriority, NotificationType } from './notifications';

/**
 * Rate change requests: after approval an astrologer's rates are locked; they ask for new ones here
 * and the Astromate team approves (rates change at once) or rejects (with a reason) in the admin panel.
 * One pending request per astrologer.
 */
export type Rates = { chat: number; call: number; video: number };
export type RateRequestStatus = 'pending' | 'approved' | 'rejected' | 'withdrawn';
const TYPES: RateType[] = ['chat', 'call', 'video'];

export const rateRequests = () => DatabaseService.getCollection('rate_change_requests');

export const currentRates = (u: Record<string, unknown>): Rates =>
  ({ chat: Number(u.chat_rate) || 0, call: Number(u.call_rate) || 0, video: Number(u.video_rate) || 0 });

/** Shape sent to the app and the admin panel. */
export function view(r: Record<string, unknown>) {
  return {
    id: String(r._id),
    astrologer_id: r.astrologer_id,
    astrologer_name: r.astrologer_name,
    current: r.current,
    requested: r.requested,
    message: r.message,
    status: r.status,
    reject_reason: r.reject_reason ?? null,
    created_at: r.created_at,
    decided_at: r.decided_at ?? null,
  };
}

/** Validates the three requested rates (shared limits) and the message. Returns an error message or the clean values. */
export function parseRequest(body: Record<string, unknown>, current: Rates): { error: string } | { requested: Rates; message: string } {
  const requested = {} as Rates;
  for (const t of TYPES) {
    const raw = body[`${t}_rate`];
    if (raw === undefined || raw === null || raw === '') return { error: 'Enter all three rates.' };
    const r = validateSingleRate(raw, t);
    if (!r.isValid || r.value === undefined) return { error: r.error || 'Invalid rate' };
    requested[t] = r.value;
  }
  if (TYPES.every(t => requested[t] === current[t])) return { error: 'These are your current rates. Change at least one.' };
  const message = String(body.message ?? '').trim().slice(0, 1000);
  if (message.length < 10) return { error: 'Tell the team why the new rates are fair (at least 10 characters).' };
  return { requested, message };
}

/** Team email for a new request (to the admin mailbox + admins). */
export function notifyTeamOfRequest(r: { astrologer_name: string; current: Rates; requested: Rates; message: string; experience?: number }) {
  return emailService.toAdmins(T.adminRateRequestEmail(r)).catch(e => { console.error('rate request email failed:', e); return false; });
}

/**
 * Approve or reject pending requests in one go. Approving copies the requested rates onto the
 * astrologer; each astrologer gets a push + email. Returns how many were decided.
 */
export async function decide(ids: string[], decision: 'approve' | 'reject', reason: string, adminId: string): Promise<number> {
  const col = await rateRequests();
  const users = await DatabaseService.getCollection('users');
  const oids = ids.filter(id => ObjectId.isValid(id)).map(id => new ObjectId(id));
  const pending = await col.find({ _id: { $in: oids }, status: 'pending' }).toArray();
  let done = 0;
  for (const r of pending) {
    const approved = decision === 'approve';
    // Claim it first so a double click / two admins can't decide it twice
    const claimed = await col.updateOne({ _id: r._id, status: 'pending' }, {
      $set: { status: approved ? 'approved' : 'rejected', decided_at: new Date(), decided_by: adminId, reject_reason: approved ? null : reason },
    });
    if (!claimed.modifiedCount) continue;
    const q = r.requested as Rates;
    if (approved) {
      await users.updateOne({ user_id: r.astrologer_id }, { $set: { chat_rate: q.chat, call_rate: q.call, video_rate: q.video, updated_at: new Date() } });
    }
    done++;
    const u = await users.findOne({ user_id: r.astrologer_id }, { projection: { fcm_token: 1, email_address: 1, user_type: 1, full_name: 1 } });
    if (!u) continue;
    NotificationService.sendToUser(
      { userId: String(r.astrologer_id), userType: 'astrologer', fcmToken: u.fcm_token },
      {
        type: NotificationType.RATE_CHANGE_DECIDED,
        title: approved ? 'New rates approved' : 'Rate change not approved',
        body: approved
          ? `Your rates are now chat ₹${q.chat}, voice ₹${q.call}, video ₹${q.video} per minute.`
          : `Reason: ${reason}`,
        data: { type: 'rate_change_decided', status: approved ? 'approved' : 'rejected' },
        priority: NotificationPriority.NORMAL,
        channels: [NotificationChannel.PUSH],
      },
    ).catch(e => console.error('rate decision push failed:', e));
    emailService.send(u.email_address as string | undefined, T.rateDecisionEmail({ name: String(u.full_name || r.astrologer_name || ''), requested: q, approved, reason }))
      .catch(e => console.error('rate decision email failed:', e));
  }
  return done;
}
