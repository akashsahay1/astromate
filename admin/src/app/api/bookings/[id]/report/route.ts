import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { alertTeam, alertUser, shortWhen } from '@/lib/alerts';
import { NotificationType } from '@/lib/notifications';
import type { Booking } from '@/lib/bookings';
import { customer, fail } from '../../auth';

const REASONS = { late: 'Running late', no_show: "Didn't come / didn't start", other: 'Other problem' } as const;

// POST { reason: 'late'|'no_show'|'other', message } → the customer reports that their pandit/astrologer is
// late or didn't turn up. Allowed once the booking is 15 min past its time and not started (late_at set by
// booking-sweep.ts). The team is emailed; the admin then confirms (cancel + wallet refund) or dismisses it.
export async function POST(request: NextRequest, { params }: { params: Promise<{ id: string }> }) {
  const user = await customer(request);
  if (!user) return fail(401, 'UNAUTHORIZED', 'Customer authentication required');
  const body = await request.json().catch(() => ({}));
  const reason = body?.reason as keyof typeof REASONS;
  if (!(reason in REASONS)) return fail(400, 'INVALID_REASON', 'reason must be late, no_show or other');
  const message = String(body?.message || '').trim().slice(0, 1000);
  const now = new Date();
  const col = await DatabaseService.getCollection<Booking>('bookings');
  const b = await col.findOneAndUpdate(
    { booking_id: (await params).id, customer_id: String(user.user_id), status: 'confirmed', started_at: { $exists: false }, late_at: { $exists: true }, 'issue.status': { $ne: 'open' } },
    { $set: { issue: { reason, message, at: now, status: 'open' }, updated_at: now } },
    { returnDocument: 'after' },
  );
  if (!b) return fail(409, 'NOT_REPORTABLE', 'You can report a problem once the booking is 15 minutes late and has not started');
  alertTeam(`Customer reported ${b.booking_id}: ${REASONS[reason]}`,
    `${b.customer_name}${b.customer_phone ? ` (${b.customer_phone})` : ''} reported booking ${b.booking_id} (${b.service_name}, due ${shortWhen(b.scheduled_at)}, assigned to ${b.assigned_name}): ${REASONS[reason]}.${message ? ` "${message}"` : ''} Confirm the no-show to cancel and refund, or dismiss it.`,
    { label: 'Review the report', path: '/bookings' });
  alertUser(b.assigned_to, 'The customer reported a problem', `${b.customer_name || 'The customer'} reported "${REASONS[reason]}" for ${b.service_name}. Start now or contact Astromate.`,
    { booking_id: b.booking_id, booking_type: b.booking_type, for: 'expert' }, NotificationType.BOOKING_UPDATE);
  return NextResponse.json({ success: true, message: 'Reported. Our team will contact you shortly.' });
}
