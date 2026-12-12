import DatabaseService from './database';
import { alertTeam, alertUser, shortWhen } from './alerts';
import { NotificationType } from './notifications';
import type { Booking } from './bookings';

// Run every minute (server.mjs → /api/internal/booking-sweep). Two chases, each a reminder to the
// pandit/astrologer every 5 min; after 15 min without an answer the team (and, at booking time, the
// customer) is told. The nudge counter is claimed atomically, so overlapping sweeps never double-send.
const STEP = 5 * 60 * 1000;
const ESCALATE_AFTER = 3; // 3 reminders = 15 minutes
const LOOKBACK = 24 * 60 * 60 * 1000; // ignore anything older (old data, server downtime)
const LABEL = { puja: 'Puja', mantra: 'Mantra jaap', consultation: 'Consultation' } as const;

export async function sweepBookings(now = new Date()): Promise<{ accept: number; start: number }> {
  const col = await DatabaseService.getCollection<Booking>('bookings');
  const sent = { accept: 0, start: 0 };
  const data = (b: Booking) => ({ booking_id: b.booking_id, booking_type: b.booking_type, for: 'expert' });

  // 1. Assigned but not accepted/declined: remind at 5, 10, 15 min after assignment; then tell the team.
  for (const b of await col.find({ status: 'assigned', assigned_at: { $lte: new Date(now.getTime() - STEP), $gte: new Date(now.getTime() - LOOKBACK) } }).toArray()) {
    const n = b.accept_nudges ?? 0;
    const due = Math.min(ESCALATE_AFTER, Math.floor((now.getTime() - new Date(b.assigned_at!).getTime()) / STEP));
    if (due <= n) continue;
    const claimed = await col.updateOne({ _id: b._id, status: 'assigned', assigned_to: b.assigned_to, $or: [{ accept_nudges: n }, ...(n ? [] : [{ accept_nudges: { $exists: false } }])] }, { $set: { accept_nudges: due } });
    if (!claimed.modifiedCount) continue;
    sent.accept++;
    const kind = LABEL[b.booking_type] ?? 'Booking';
    alertUser(b.assigned_to, `Please accept the ${kind.toLowerCase()} booking`,
      `${b.service_name} on ${shortWhen(b.scheduled_at)} for ${b.customer_name || 'a customer'} is waiting for your answer. Tap to accept or decline.`, data(b), NotificationType.BOOKING_UPDATE);
    if (due >= ESCALATE_AFTER) {
      alertTeam(`${b.booking_id}: ${b.assigned_name || 'the expert'} hasn't answered in 15 minutes`,
        `${kind} booking ${b.booking_id} (${b.service_name}, ${shortWhen(b.scheduled_at)}, customer ${b.customer_name}${b.customer_phone ? `, ${b.customer_phone}` : ''}) was assigned to ${b.assigned_name} 15 minutes ago and is still not accepted. Call them or the customer, or reassign it.`,
        { label: 'Open bookings', path: '/bookings' });
    }
  }

  // 2. Due but not started: remind at the booking time and every 5 min; at 15 min late tell the team and the
  // customer, who can then call the expert and report it from My bookings.
  for (const b of await col.find({ status: 'confirmed', started_at: { $exists: false }, scheduled_at: { $lte: now, $gte: new Date(now.getTime() - LOOKBACK) } }).toArray()) {
    const n = b.start_nudges ?? 0;
    const due = Math.min(ESCALATE_AFTER + 1, Math.floor((now.getTime() - new Date(b.scheduled_at).getTime()) / STEP) + 1); // 1 at 0 min … 4 at 15 min
    if (due <= n) continue;
    const late = due > ESCALATE_AFTER;
    const claimed = await col.updateOne({ _id: b._id, status: 'confirmed', started_at: { $exists: false }, $or: [{ start_nudges: n }, ...(n ? [] : [{ start_nudges: { $exists: false } }])] },
      { $set: { start_nudges: due, ...(late && { late_at: now }) } });
    if (!claimed.modifiedCount) continue;
    sent.start++;
    const kind = LABEL[b.booking_type] ?? 'Booking';
    alertUser(b.assigned_to, late ? `${kind} is 15 minutes late` : `${kind} time: tap Start`,
      `${b.service_name} for ${b.customer_name || 'your customer'} was due at ${shortWhen(b.scheduled_at)}. Open the booking and tap Start${late ? ' now — the customer has been told' : ''}.`, data(b), NotificationType.BOOKING_UPDATE);
    if (late) {
      alertUser(b.customer_id, `Your ${kind.toLowerCase()} hasn't started yet`,
        `${b.assigned_username || b.assigned_name || 'Your pandit'} hasn't started ${b.service_name}. You can call them or report it in My bookings.`,
        { booking_id: b.booking_id, booking_type: b.booking_type, for: 'customer' }, NotificationType.BOOKING_UPDATE);
      alertTeam(`${b.booking_id} not started 15 minutes after its time`,
        `${b.assigned_name || 'The expert'} hasn't started ${kind.toLowerCase()} booking ${b.booking_id} (${b.service_name}, due ${shortWhen(b.scheduled_at)}, customer ${b.customer_name}${b.customer_phone ? `, ${b.customer_phone}` : ''}). The customer can now report it.`,
        { label: 'Open bookings', path: '/bookings' });
    }
  }
  return sent;
}
