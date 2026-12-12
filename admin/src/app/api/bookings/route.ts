import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { customer, fail } from './auth';
import { emailService } from '@/lib/email-service';
import { bookingConfirmedEmail, adminNewBookingEmail } from '@/lib/email-templates';
import { assigneeType, BOOKING_TYPES, createBooking, createPaidBooking, SERVICE_COLLECTION, type BookingType, type NewBooking } from '@/lib/bookings';
import { bookingAlert } from '@/lib/booking-alerts';

// App (customer) bookings: POST books a puja / mantra jaap / consultation plan (Mool Yojana), GET lists the caller's own bookings.
// POST { pay_now: true } debits the wallet and creates the booking already paid (nothing is created when short).
// Otherwise bookings start unpaid; pay later with POST /api/bookings/{booking_id}/pay.
const PUBLIC_FIELDS = { _id: 0, status_history: 0 };
const LEAD_MS = 2 * 60 * 60 * 1000;

export async function GET(request: NextRequest) {
  const user = await customer(request);
  if (!user) return fail(401, 'UNAUTHORIZED', 'Customer authentication required');
  const sp = request.nextUrl.searchParams;
  const page = Math.max(1, parseInt(sp.get('page') || '1') || 1);
  const limit = Math.min(50, Math.max(1, parseInt(sp.get('limit') || '20') || 20));
  const col = await DatabaseService.getCollection('bookings');
  const q = { customer_id: user.user_id };
  const [bookings, total] = await Promise.all([
    col.find(q, { projection: PUBLIC_FIELDS }).sort({ created_at: -1 }).skip((page - 1) * limit).limit(limit).toArray(),
    col.countDocuments(q),
  ]);
  // Late (15 min past its time, not started): the customer may call the expert and report it
  const isLate = (b: Record<string, unknown>) => b.status === 'confirmed' && !!b.late_at && !b.started_at && !!b.assigned_to;
  const late = bookings.filter(isLate);
  const phones = late.length ? new Map((await (await DatabaseService.getCollection('users'))
    .find({ user_id: { $in: late.map(b => b.assigned_to) } }, { projection: { user_id: 1, phone_number: 1 } }).toArray()).map(u => [u.user_id, String(u.phone_number || '')])) : null;
  const out = bookings.map(({ accept_nudges: _a, start_nudges: _s, ...b }) => {
    const l = isLate(b);
    return { ...b, can_report: l && b.issue?.status !== 'open', ...(l && { expert_phone: phones?.get(b.assigned_to) || '' }) };
  });
  return NextResponse.json({ success: true, data: { bookings: out, pagination: { page, limit, total, totalPages: Math.max(1, Math.ceil(total / limit)) } } });
}

export async function POST(request: NextRequest) {
  const user = await customer(request);
  if (!user) return fail(401, 'UNAUTHORIZED', 'Customer authentication required');
  const body = await request.json().catch(() => null);
  if (!body || typeof body !== 'object') return fail(400, 'INVALID_INPUT', 'Invalid request body');

  const type = body.booking_type as BookingType;
  if (!BOOKING_TYPES.includes(type)) return fail(400, 'INVALID_TYPE', 'booking_type must be "puja", "mantra" or "consultation"');
  const collection = SERVICE_COLLECTION[type];
  if (typeof body.service_id !== 'string' || !body.service_id) return fail(400, 'INVALID_SERVICE', 'service_id is required');
  const when = new Date(body.scheduled_at);
  if (isNaN(when.getTime())) return fail(400, 'INVALID_DATE', 'scheduled_at must be a date/time (ISO 8601)');
  // 2h lead time so the team can assign a pandit / astrologer (the app checks the same before sending)
  if (when.getTime() < Date.now() + LEAD_MS) return fail(400, 'INVALID_DATE', 'Choose a time at least 2 hours from now');

  const service = await (await DatabaseService.getCollection(collection)).findOne({ id: body.service_id, status: 'active' });
  if (!service) return fail(404, 'SERVICE_NOT_FOUND', 'This service is not available');
  const amount = Number(service.price);
  if (!Number.isFinite(amount) || amount < 0) return fail(400, 'SERVICE_PRICE', 'This service has no valid price');

  const str = (v: unknown, max: number) => (typeof v === 'string' && v.trim() ? v.trim().slice(0, max) : undefined);
  const fee = Number(service.platform_fee);
  const input: NewBooking = {
    booking_type: type,
    service_id: body.service_id,
    service_name: String(service.name_en || service.name || body.service_id),
    customer_id: String(user.user_id),
    customer_name: String(user.full_name || ''),
    customer_phone: String(user.phone_number || ''),
    scheduled_at: when,
    amount,
    address: str(body.address, 500),
    location: str(body.location, 200),
    notes: str(body.notes, 1000),
    ...(Number.isFinite(fee) && fee > 0 && { platform_fee: Math.min(fee, amount) }),
  };
  let booking;
  if (body.pay_now === true) {
    const r = await createPaidBooking(input);
    if (!r.ok) return NextResponse.json({ success: false, ...r, message: `Wallet balance ₹${r.available} is less than ₹${r.required}` }, { status: 402 });
    booking = r.booking;
  } else booking = await createBooking(input);
  const mailB = { ...booking, address: input.address, location: input.location, notes: input.notes };
  Promise.all([
    emailService.send(user.email_address as string | undefined, bookingConfirmedEmail(String(user.full_name || 'there'), mailB)),
    emailService.toAdmins(adminNewBookingEmail(mailB)),
  ]).catch(e => console.error('booking emails failed:', e));
  bookingAlert('created', booking);
  const { _id, status_history, ...pub } = booking; // eslint-disable-line @typescript-eslint/no-unused-vars
  const who = assigneeType(type) === 'astrologer' ? 'an astrologer' : 'a pandit';
  return NextResponse.json({ success: true, data: pub, message: booking.payment_status === 'paid' ? `Booking confirmed and paid — we will assign ${who} shortly.` : `Booking received — we will assign ${who} shortly.` }, { status: 201 });
}
