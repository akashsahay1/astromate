import { NextRequest, NextResponse } from 'next/server';
import { customerCancelBooking } from '@/lib/bookings';
import { bookingAlert } from '@/lib/booking-alerts';
import { customer, fail } from '../../auth';

// POST { reason? } → cancel the caller's own pending/assigned booking; paid bookings are refunded to the wallet.
export async function POST(request: NextRequest, { params }: { params: Promise<{ id: string }> }) {
  const user = await customer(request);
  if (!user) return fail(401, 'UNAUTHORIZED', 'Customer authentication required');
  const body = await request.json().catch(() => ({}));
  const r = await customerCancelBooking((await params).id, { user_id: String(user.user_id), full_name: String(user.full_name || '') },
    typeof body?.reason === 'string' ? body.reason : undefined);
  if (!r.ok) return fail(409, 'NOT_CANCELLABLE', r.message);
  bookingAlert('cancelled_by_customer', r.booking, { refunded: r.refunded });
  const { _id, status_history, ...pub } = r.booking; // eslint-disable-line @typescript-eslint/no-unused-vars
  return NextResponse.json({ success: true, data: { ...pub, refunded_amount: r.refunded },
    message: r.refunded ? `Booking cancelled — ₹${r.refunded} refunded to your wallet` : 'Booking cancelled' });
}
