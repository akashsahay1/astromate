import type { ObjectId } from 'mongodb';
import DatabaseService from './database';
import { GST_PAID_AT_RECHARGE } from './gst';
import { creditBooking } from './earnings';

// Puja / mantra-jaap / consultation bookings made by customers in the app. Shared by the
// admin API (/api/admin/bookings) and the customer API (/api/bookings).
export const BOOKING_TYPES = ['puja', 'mantra', 'consultation'] as const;
export const BOOKING_STATUSES = ['pending', 'assigned', 'confirmed', 'completed', 'cancelled'] as const;
export const PAYMENT_STATUSES = ['pending', 'paid', 'refunded'] as const;
export type BookingType = typeof BOOKING_TYPES[number];
export type BookingStatus = typeof BOOKING_STATUSES[number];
export type PaymentStatus = typeof PAYMENT_STATUSES[number];

export type StatusEvent = { status: BookingStatus; at: Date; by: string; by_name?: string; note?: string };
export type Booking = {
  _id?: ObjectId;
  booking_id: string;
  booking_type: BookingType;
  service_id: string;
  service_name: string;
  customer_id: string;
  customer_name: string;
  customer_phone: string;
  scheduled_at: Date;
  address?: string;
  location?: string;
  notes?: string;
  amount: number;
  /** 'wallet' = GST paid at recharge (from 2026-12-26). Older bookings: gst_rate/gst_amount = GST contained in amount. */
  gst_mode?: 'wallet';
  gst_rate?: number;
  gst_amount?: number;
  /** Platform's cut in ₹, snapshotted from the service at booking time (pandit earns amount - platform_fee). */
  platform_fee?: number;
  /** Set once when the completed booking was credited to the expert's wallet (earnings.ts). */
  earning?: { gross: number; fee: number; net: number; at: Date };
  payment_status: PaymentStatus;
  paid_at?: Date;
  refunded_at?: Date;
  status: BookingStatus;
  assigned_to?: string;
  assigned_name?: string;
  /** Pandit's public handle, shown to the customer instead of the full name when set. */
  assigned_username?: string | null;
  assigned_type?: 'pandit' | 'astrologer';
  assigned_at?: Date;
  cancel_reason?: string;
  /** Expert tapped Start at the booking time (needed before the customer can no longer report a no-show). */
  started_at?: Date;
  /** Reminders sent so far (booking-sweep.ts): to accept an assigned booking / to start a due one. */
  accept_nudges?: number;
  start_nudges?: number;
  /** Set when the expert still hadn't started 15 min after the time: customer may call them and report. */
  late_at?: Date;
  /** Customer's report of lateness / a no-show; the admin confirms (cancel + refund) or dismisses it. */
  issue?: { reason: 'late' | 'no_show' | 'other'; message: string; at: Date; status: 'open' | 'refunded' | 'dismissed'; resolved_at?: Date; resolved_by?: string };
  status_history: StatusEvent[];
  created_at: Date;
  updated_at: Date;
};

/** Which manual status changes are allowed (assign/cancel have their own actions). */
export const NEXT_STATUS: Record<BookingStatus, BookingStatus[]> = {
  pending: [],
  assigned: ['confirmed'],
  confirmed: ['completed'],
  completed: [],
  cancelled: [],
};
export const CAN_ASSIGN: BookingStatus[] = ['pending', 'assigned', 'confirmed'];
export const CAN_CANCEL: BookingStatus[] = ['pending', 'assigned', 'confirmed'];

/** Puja and mantra jaap go to a pandit; consultations to an astrologer. */
export const assigneeType = (t: BookingType): 'pandit' | 'astrologer' => (t === 'consultation' ? 'astrologer' : 'pandit');

/** BK001, BK002… from an atomic counter (same approach as display_id in user-identity.ts). */
export async function nextBookingId(): Promise<string> {
  const counters = await DatabaseService.getCollection('counters');
  const r = await counters.findOneAndUpdate({ _id: 'booking_id' as unknown as ObjectId }, { $inc: { seq: 1 } }, { upsert: true, returnDocument: 'after' });
  return 'BK' + String(r?.seq ?? 1).padStart(3, '0');
}

export type NewBooking = Pick<Booking, 'booking_type' | 'service_id' | 'service_name' | 'customer_id' | 'customer_name' | 'customer_phone' | 'scheduled_at' | 'amount'>
  & Partial<Pick<Booking, 'address' | 'location' | 'notes' | 'platform_fee'>>;

export async function createBooking(input: NewBooking, paid = false): Promise<Booking> {
  const now = new Date();
  const doc: Booking = {
    ...input,
    ...GST_PAID_AT_RECHARGE, // paid from the wallet, whose GST was paid at recharge
    booking_id: await nextBookingId(),
    payment_status: paid ? 'paid' : 'pending',
    ...(paid && { paid_at: now }),
    status: 'pending',
    status_history: [{ status: 'pending', at: now, by: input.customer_id, by_name: input.customer_name, note: 'Booked by customer' }],
    created_at: now,
    updated_at: now,
  };
  const r = await (await DatabaseService.getCollection('bookings')).insertOne(doc);
  return { ...doc, _id: r.insertedId };
}

/** Service collection for a bookable type: consultations are the fixed-price Mool Yojana plans. */
export const SERVICE_COLLECTION: Record<BookingType, string> = { puja: 'site_pooja_services', mantra: 'site_mantra_services', consultation: 'site_mool_yojana' };

// ---- Wallet payment / refund ------------------------------------------------------------------

export type WalletShort = { ok: false; error: 'INSUFFICIENT_BALANCE'; required: number; available: number };
const txnId = () => `txn_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;

/** Atomic conditional debit (same pattern as session-billing / wallet orders). */
async function debitWallet(userId: string, amount: number): Promise<{ ok: true } | WalletShort> {
  const users = await DatabaseService.getCollection('users');
  const r = await users.updateOne({ user_id: userId, wallet_balance: { $gte: amount } }, { $inc: { wallet_balance: -amount }, $currentDate: { updated_at: true } });
  if (r.modifiedCount === 1 || amount <= 0) return { ok: true };
  const u = await users.findOne({ user_id: userId }, { projection: { wallet_balance: 1 } });
  return { ok: false, error: 'INSUFFICIENT_BALANCE', required: amount, available: Number(u?.wallet_balance) || 0 };
}
const creditWallet = async (userId: string, amount: number) =>
  (await DatabaseService.getCollection('users')).updateOne({ user_id: userId }, { $inc: { wallet_balance: amount }, $currentDate: { updated_at: true } });

async function recordTxn(b: Booking, type: 'debit' | 'refund') {
  const now = new Date();
  await (await DatabaseService.getCollection('transactions')).insertOne({
    transaction_id: txnId(), user_id: b.customer_id, user_type: 'customer', transaction_type: type, amount: b.amount, ...(b.gst_mode ? { gst_mode: b.gst_mode } : { gst_rate: b.gst_rate, gst_amount: b.gst_amount }),
    description: `${type === 'debit' ? 'Payment' : 'Refund'} for ${b.booking_type} booking ${b.booking_id} (${b.service_name})`,
    booking_id: b.booking_id, reference_id: b.booking_id, purpose: 'booking', service_type: b.booking_type,
    payment_method: 'wallet', status: 'completed', created_at: now, updated_at: now,
  });
}

/** Debit first, then create the booking already paid; nothing is created when the wallet is short. */
export async function createPaidBooking(input: NewBooking): Promise<{ ok: true; booking: Booking } | WalletShort> {
  const debit = await debitWallet(input.customer_id, input.amount);
  if (!debit.ok) return debit;
  let booking: Booking;
  try {
    booking = await createBooking(input, true);
  } catch (e) {
    await creditWallet(input.customer_id, input.amount); // roll back the debit
    throw e;
  }
  await recordTxn(booking, 'debit');
  return { ok: true, booking };
}

export const CAN_PAY: BookingStatus[] = ['pending', 'assigned'];

/** Customer pays an existing unpaid booking from the wallet. */
export async function payBooking(bookingId: string, customerId: string):
  Promise<{ ok: true; booking: Booking } | WalletShort | { ok: false; error: 'NOT_PAYABLE'; message: string }> {
  const col = await DatabaseService.getCollection<Booking>('bookings');
  const b = await col.findOne({ booking_id: bookingId, customer_id: customerId });
  if (!b || !CAN_PAY.includes(b.status) || b.payment_status !== 'pending')
    return { ok: false, error: 'NOT_PAYABLE', message: b ? `This booking is ${b.status} / ${b.payment_status}` : 'Booking not found' };
  const debit = await debitWallet(customerId, b.amount);
  if (!debit.ok) return debit;
  const now = new Date();
  const updated = await col.findOneAndUpdate(
    { _id: b._id, status: { $in: CAN_PAY }, payment_status: 'pending' },
    { $set: { payment_status: 'paid', paid_at: now, updated_at: now } },
    { returnDocument: 'after' },
  );
  if (!updated) { // paid or cancelled meanwhile
    await creditWallet(customerId, b.amount);
    return { ok: false, error: 'NOT_PAYABLE', message: 'The booking changed meanwhile — reload and try again' };
  }
  await recordTxn(updated, 'debit');
  return { ok: true, booking: updated };
}

/** Refunds a paid booking to the wallet. Idempotent: only the caller that flips paid → refunded credits. */
export async function refundBooking(bookingObjectId: ObjectId): Promise<number> {
  const now = new Date();
  const b = await (await DatabaseService.getCollection<Booking>('bookings')).findOneAndUpdate(
    { _id: bookingObjectId, payment_status: 'paid' },
    { $set: { payment_status: 'refunded', refunded_at: now, updated_at: now } },
    { returnDocument: 'after' },
  );
  if (!b) return 0;
  await creditWallet(b.customer_id, b.amount);
  await recordTxn(b, 'refund');
  return b.amount;
}

export const CUSTOMER_CAN_CANCEL: BookingStatus[] = ['pending', 'assigned'];

export async function customerCancelBooking(bookingId: string, customer: { user_id: string; full_name?: string }, reason?: string):
  Promise<{ ok: true; booking: Booking; refunded: number } | { ok: false; message: string }> {
  const col = await DatabaseService.getCollection<Booking>('bookings');
  const now = new Date();
  const note = reason?.trim().slice(0, 500) || 'Cancelled by customer';
  const b = await col.findOneAndUpdate(
    { booking_id: bookingId, customer_id: customer.user_id, status: { $in: CUSTOMER_CAN_CANCEL } },
    { $set: { status: 'cancelled', cancel_reason: note, updated_at: now },
      $push: { status_history: { status: 'cancelled', at: now, by: customer.user_id, by_name: customer.full_name, note } } },
    { returnDocument: 'after' },
  );
  if (!b) return { ok: false, message: 'This booking can no longer be cancelled' };
  const wasPaid = b.payment_status === 'paid';
  const refunded = wasPaid ? await refundBooking(b._id!) : 0;
  return { ok: true, booking: { ...b, ...(wasPaid && { payment_status: 'refunded' as const }) }, refunded };
}

// ---- Assignee side (pandit for puja / mantra, astrologer for consultation) ---------------------

export type ExpertAction = 'accept' | 'start' | 'complete' | 'decline';
export const START_EARLY_MS = 30 * 60 * 1000; // Start opens 30 min before the booking time

export async function expertUpdateBooking(bookingId: string, pandit: { user_id: string; full_name?: string }, action: ExpertAction, reason?: string, role = 'pandit'):
  Promise<{ ok: true; booking: Booking } | { ok: false; status: number; message: string }> {
  const col = await DatabaseService.getCollection<Booking>('bookings');
  const now = new Date();
  const ev = (status: BookingStatus, note?: string): StatusEvent => ({ status, at: now, by: pandit.user_id, by_name: pandit.full_name, ...(note && { note }) });
  const mine = { booking_id: bookingId, assigned_to: pandit.user_id };
  let filter: Record<string, unknown>;
  let update: Record<string, unknown>;
  switch (action) {
    case 'accept':
      filter = { ...mine, status: 'assigned' };
      update = { $set: { status: 'confirmed', updated_at: now }, $push: { status_history: ev('confirmed', `Accepted by ${role}`) } };
      break;
    case 'start':
      filter = { ...mine, status: 'confirmed', started_at: { $exists: false }, scheduled_at: { $lte: new Date(now.getTime() + START_EARLY_MS) } };
      update = { $set: { started_at: now, updated_at: now }, $push: { status_history: ev('confirmed', `Started by ${role}`) } };
      break;
    case 'complete':
      filter = { ...mine, status: 'confirmed', scheduled_at: { $lte: now } };
      update = { $set: { status: 'completed', completed_at: now, updated_at: now }, $push: { status_history: ev('completed', `Marked completed by ${role}`) } };
      break;
    case 'decline': {
      const why = reason?.trim().slice(0, 500);
      if (!why) return { ok: false, status: 400, message: 'A reason is required to decline' };
      filter = { ...mine, status: 'assigned' };
      update = { $set: { status: 'pending', updated_at: now }, $unset: { assigned_to: '', assigned_name: '', assigned_username: '', assigned_type: '', assigned_at: '', accept_nudges: '' },
        $push: { status_history: ev('pending', `Declined by ${pandit.full_name || role}: ${why}`) } };
      break;
    }
    default:
      return { ok: false, status: 400, message: 'action must be accept, start, complete or decline' };
  }
  const b = await col.findOneAndUpdate(filter, update, { returnDocument: 'after' });
  if (b) {
    if (action === 'complete') await creditBooking(b);
    return { ok: true, booking: b };
  }
  const cur = await col.findOne(mine, { projection: { status: 1, scheduled_at: 1, started_at: 1 } });
  if (!cur) return { ok: false, status: 404, message: 'Booking not found' };
  if (action === 'start' && cur.started_at) return { ok: false, status: 409, message: 'Already started' };
  if (action === 'start' && cur.status === 'confirmed') return { ok: false, status: 400, message: 'You can start up to 30 minutes before the booking time' };
  if (action === 'complete' && cur.status === 'confirmed') return { ok: false, status: 400, message: 'You can mark it completed only after the scheduled time' };
  return { ok: false, status: 409, message: `Cannot ${action} a ${cur.status} booking` };
}
