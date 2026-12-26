import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from './database';
import { SecurityMiddleware } from './security';
import { BOOKING_STATUSES, expertUpdateBooking, type BookingStatus, type ExpertAction } from './bookings';
import { bookingAlert } from './booking-alerts';

// Route handlers for the people bookings are assigned to: pandits (puja / mantra jaap, /api/pandit/*)
// and astrologers (consultation plans, /api/astrologer/*). Same endpoints, role-checked caller.
export type ExpertRole = 'pandit' | 'astrologer';
type Ctx = { params: Promise<{ id: string }> };

const fail = (status: number, error: string, message: string) => NextResponse.json({ success: false, error, message }, { status });
const FIELDS = { _id: 0, status_history: 0 };
/** The customer's phone number is never shared: the pandit/astrologer calls them in the app (api/bookings/[id]/call). */
const forExpert = <T extends Record<string, unknown>>(b: T): T => ({ ...b, customer_phone: '' });
const unauthorized = (role: ExpertRole) => fail(401, 'UNAUTHORIZED', `Approved ${role} authentication required`);

/** Caller must be an active, verified (admin-approved) user of this role. */
async function expert(request: NextRequest, role: ExpertRole) {
  try {
    const { user } = await SecurityMiddleware.authenticateAndVerifyUser(request);
    return user.user_type === role && user.account_status === 'active' && user.verification_status === 'verified'
      ? { user_id: String(user.user_id), full_name: String(user.full_name || '') } : null;
  } catch {
    return null;
  }
}

/** GET ?status=assigned,confirmed&page&limit → bookings assigned to the caller (soonest first). */
export const listAssignedBookings = (role: ExpertRole) => async (request: NextRequest) => {
  const me = await expert(request, role);
  if (!me) return unauthorized(role);
  const sp = request.nextUrl.searchParams;
  const statuses = (sp.get('status') || '').split(',').filter((s): s is BookingStatus => (BOOKING_STATUSES as readonly string[]).includes(s));
  const page = Math.max(1, parseInt(sp.get('page') || '1') || 1);
  const limit = Math.min(50, Math.max(1, parseInt(sp.get('limit') || '20') || 20));
  const q = { assigned_to: me.user_id, ...(statuses.length && { status: { $in: statuses } }) };
  const col = await DatabaseService.getCollection('bookings');
  const [bookings, total] = await Promise.all([
    col.find(q, { projection: FIELDS }).sort({ scheduled_at: statuses.includes('completed') ? -1 : 1 }).skip((page - 1) * limit).limit(limit).toArray(),
    col.countDocuments(q),
  ]);
  return NextResponse.json({ success: true, data: { bookings: bookings.map(b => forExpert(b)), pagination: { page, limit, total, totalPages: Math.max(1, Math.ceil(total / limit)) } } });
};

/** PATCH { action: 'accept' | 'complete' | 'decline', reason? } on a booking assigned to the caller. */
export const updateAssignedBooking = (role: ExpertRole) => async (request: NextRequest, { params }: Ctx) => {
  const me = await expert(request, role);
  if (!me) return unauthorized(role);
  const body = await request.json().catch(() => ({}));
  const r = await expertUpdateBooking((await params).id, me, String(body?.action) as ExpertAction, typeof body?.reason === 'string' ? body.reason : undefined, role);
  if (!r.ok) return fail(r.status, 'INVALID_ACTION', r.message);
  const action = String(body?.action);
  if (action === 'accept' || action === 'complete') bookingAlert(action === 'accept' ? 'confirmed' : 'completed', r.booking);
  if (action === 'decline') bookingAlert('declined', r.booking, { reason: String(body?.reason || ''), by: String(me.full_name || role) });
  const { _id, status_history, ...pub } = r.booking; // eslint-disable-line @typescript-eslint/no-unused-vars
  return NextResponse.json({ success: true, data: forExpert(pub) });
};

// GET → { counts: { pending?, assigned, confirmed, completed, cancelled }, upcoming, total, earnings }.
// earnings = what was credited for the caller's completed, paid bookings (earnings.ts). Bookings completed before
// crediting existed have no `earning`: amount − the ₹ fee snapshotted when booked.
export const assignedSummary = (role: ExpertRole) => async (request: NextRequest) => {
  const me = await expert(request, role);
  if (!me) return unauthorized(role);
  const col = await DatabaseService.getCollection('bookings');
  const [byStatus, earned, upcoming] = await Promise.all([
    col.aggregate([{ $match: { assigned_to: me.user_id } }, { $group: { _id: '$status', n: { $sum: 1 } } }]).toArray(),
    col.aggregate([
      { $match: { assigned_to: me.user_id, status: 'completed', payment_status: 'paid' } },
      { $group: { _id: null, sum: { $sum: { $ifNull: ['$earning.net', { $max: [0, { $subtract: [{ $ifNull: ['$amount', 0] }, { $ifNull: ['$platform_fee', 0] }] }] }] } } } },
    ]).toArray(),
    col.countDocuments({ assigned_to: me.user_id, status: 'confirmed', scheduled_at: { $gte: new Date() } }),
  ]);
  const counts = Object.fromEntries(BOOKING_STATUSES.map(s => [s, byStatus.find(r => r._id === s)?.n ?? 0]));
  return NextResponse.json({ success: true, data: {
    counts, upcoming, total: byStatus.reduce((a, r) => a + r.n, 0), earnings: Math.round((earned[0]?.sum ?? 0) * 100) / 100,
  } });
};
