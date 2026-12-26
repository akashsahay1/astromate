import { NextRequest, NextResponse } from 'next/server';
import type { Document } from 'mongodb';
import DatabaseService from '@/lib/database';
import { emailService } from '@/lib/email-service';
import { bookingAssignedCustomerEmail, bookingAssignedExpertEmail } from '@/lib/email-templates';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest, getRequestBody } from '@/lib/api-security';
import { assigneeType, CAN_ASSIGN, CAN_CANCEL, NEXT_STATUS, refundBooking, type BookingStatus, type StatusEvent } from '@/lib/bookings';
import { creditBooking } from '@/lib/earnings';
import { bookingAlert } from '@/lib/booking-alerts';
import { alertUser } from '@/lib/alerts';
import { NotificationType } from '@/lib/notifications';

type Ctx = { params: Promise<{ id: string }> };
const fail = (status: number, message: string) => NextResponse.json({ success: false, message }, { status });

async function findBooking(ctx: Ctx) {
  const { id } = await ctx.params;
  const col = await DatabaseService.getCollection('bookings');
  return { col, booking: /^BK\d+$/.test(id) ? await col.findOne({ booking_id: id }) : null };
}

// GET → the booking. GET ?assignees=1&search= → active, verified pandits (puja/mantra) or astrologers (consultation)
// eligible for it. ponytail: own lookup instead of /api/users, which is administrator-only (managers assign too).
async function handleGET(req: AuthenticatedNextRequest, ctx: Ctx) {
  const { booking } = await findBooking(ctx);
  if (!booking) return fail(404, 'Booking not found');
  if (!req.nextUrl.searchParams.get('assignees')) return NextResponse.json({ success: true, data: booking });
  const search = (req.nextUrl.searchParams.get('search') || '').trim().slice(0, 60).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const re = { $regex: search, $options: 'i' };
  const users = await (await DatabaseService.getCollection('users')).find(
    { user_type: assigneeType(booking.booking_type), account_status: 'active', verification_status: 'verified',
      ...(search && { $or: [{ full_name: re }, { username: re }, { display_id: re }, { phone_number: re }] }) },
    { projection: { _id: 0, user_id: 1, full_name: 1, username: 1, display_id: 1, user_type: 1, city: 1, is_online: 1 } },
  ).sort({ full_name: 1 }).limit(50).toArray();
  return NextResponse.json({ success: true, data: users });
}

// PATCH { action: 'assign', assignee_id } | { action: 'status', status } | { action: 'cancel', reason }
async function handlePATCH(req: AuthenticatedNextRequest, ctx: Ctx) {
  const { col, booking } = await findBooking(ctx);
  if (!booking) return fail(404, 'Booking not found');
  const body = (await getRequestBody<Record<string, unknown>>(req)) || {};
  const admin = (req.user || {}) as unknown as { userId?: string; user_id?: string; full_name?: string; email?: string };
  const by = String(admin.userId || admin.user_id || 'admin');
  const byName = admin.full_name || admin.email || 'Admin';
  const now = new Date();
  const current = booking.status as BookingStatus;
  const event = (status: BookingStatus, note?: string): StatusEvent => ({ status, at: now, by, by_name: byName, ...(note && { note }) });
  let set: Record<string, unknown>;
  let ev: StatusEvent;
  let allowedFrom: BookingStatus[];

  switch (body.action) {
    case 'assign': {
      if (!CAN_ASSIGN.includes(current)) return fail(400, `A ${current} booking cannot be assigned`);
      const want = assigneeType(booking.booking_type);
      const u = await (await DatabaseService.getCollection('users')).findOne(
        { user_id: String(body.assignee_id || '') },
        { projection: { user_id: 1, full_name: 1, username: 1, user_type: 1, account_status: 1, verification_status: 1 } },
      );
      if (!u) return fail(404, 'That user does not exist');
      if (u.user_type !== want) return fail(400, `${booking.booking_type} bookings must be assigned to a ${want}`);
      if (u.account_status !== 'active' || u.verification_status !== 'verified') return fail(400, `${u.full_name} is not an active, verified ${want}`);
      ev = event('assigned', `Assigned to ${u.full_name}${u.username ? ` (@${u.username})` : ''}`);
      set = { status: 'assigned', assigned_to: u.user_id, assigned_name: u.full_name, assigned_username: u.username || null, assigned_type: want, assigned_at: now, accept_nudges: 0 };
      allowedFrom = CAN_ASSIGN;
      break;
    }
    case 'status': {
      const next = String(body.status) as BookingStatus;
      if (!NEXT_STATUS[current]?.includes(next)) return fail(400, `Cannot change a ${current} booking to ${next}`);
      ev = event(next);
      set = { status: next };
      allowedFrom = [current];
      break;
    }
    case 'cancel': {
      if (!CAN_CANCEL.includes(current)) return fail(400, `A ${current} booking cannot be cancelled`);
      const reason = String(body.reason || '').trim().slice(0, 500);
      if (!reason) return fail(400, 'A cancellation reason is required');
      ev = event('cancelled', reason);
      set = { status: 'cancelled', cancel_reason: reason,
        ...(booking.issue?.status === 'open' && { 'issue.status': 'refunded', 'issue.resolved_at': now, 'issue.resolved_by': byName }) };
      allowedFrom = CAN_CANCEL;
      break;
    }
    case 'dismiss_issue': {
      if (booking.issue?.status !== 'open') return fail(400, 'There is no open report on this booking');
      ev = event(current, `Customer report dismissed${body.note ? `: ${String(body.note).slice(0, 300)}` : ''}`);
      set = { 'issue.status': 'dismissed', 'issue.resolved_at': now, 'issue.resolved_by': byName };
      allowedFrom = [current];
      break;
    }
    default:
      return fail(400, 'Unknown action');
  }

  // Conditional on the status so two admins acting at once cannot both win.
  const updated = await col.findOneAndUpdate(
    { _id: booking._id, status: { $in: allowedFrom } },
    { $set: { ...set, updated_at: now }, $push: { status_history: ev } as never },
    { returnDocument: 'after' },
  );
  if (!updated) return fail(409, 'The booking changed meanwhile — reload and try again');
  if (body.action === 'status') await creditBooking(updated); // completed + paid → the expert's share, once
  if (body.action === 'assign') {
    emailAssigned(updated).catch(e => console.error('booking assigned emails failed:', e));
    bookingAlert('assigned', updated as never, { previousExpert: booking.assigned_to });
  }
  if (body.action === 'dismiss_issue') alertUser(String(updated.customer_id), 'We looked into your report',
    `Our team reviewed your report on ${updated.service_name}. Contact Astromate support if you still need help.`, { booking_id: String(updated.booking_id), for: 'customer' }, NotificationType.BOOKING_UPDATE);
  if (body.action === 'status' && (updated.status === 'confirmed' || updated.status === 'completed')) bookingAlert(updated.status, updated as never);
  if (body.action === 'cancel') {
    const refunded = updated.payment_status === 'paid' ? await refundBooking(updated._id) : 0; // wallet-paid → money back
    bookingAlert('cancelled_by_admin', updated as never, { reason: String(updated.cancel_reason || ''), refunded });
    if (refunded) return NextResponse.json({ success: true, data: { ...updated, payment_status: 'refunded' } });
  }
  return NextResponse.json({ success: true, data: updated });
}

/** "Your booking is confirmed" to the customer, "new booking assigned" to the pandit / astrologer. */
async function emailAssigned(b: Document) {
  const users = await DatabaseService.getCollection('users');
  const [customer, expert] = await Promise.all([
    users.findOne({ user_id: b.customer_id }, { projection: { full_name: 1, email_address: 1 } }),
    users.findOne({ user_id: b.assigned_to }, { projection: { full_name: 1, email_address: 1 } }),
  ]);
  const mb = b as Parameters<typeof bookingAssignedCustomerEmail>[1];
  await Promise.all([
    emailService.send(customer?.email_address, bookingAssignedCustomerEmail(String(customer?.full_name || b.customer_name || 'there'), mb)),
    emailService.send(expert?.email_address, bookingAssignedExpertEmail(String(expert?.full_name || b.assigned_name || ''), mb)),
  ]);
}

export async function GET(request: NextRequest, ctx: Ctx) {
  return withSecurity(r => handleGET(r, ctx), SecurityPresets.manager)(request);
}
export async function PATCH(request: NextRequest, ctx: Ctx) {
  return withSecurity(r => handlePATCH(r, ctx), SecurityPresets.manager)(request);
}
