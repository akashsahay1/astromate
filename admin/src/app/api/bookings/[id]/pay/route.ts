import { NextRequest, NextResponse } from 'next/server';
import { payBooking } from '@/lib/bookings';
import { customer, fail } from '../../auth';

// POST → pay the caller's own unpaid booking from the wallet. 402 INSUFFICIENT_BALANCE { required, available }.
export async function POST(request: NextRequest, { params }: { params: Promise<{ id: string }> }) {
  const user = await customer(request);
  if (!user) return fail(401, 'UNAUTHORIZED', 'Customer authentication required');
  const r = await payBooking((await params).id, String(user.user_id));
  if (r.ok) {
    const { _id, status_history, ...pub } = r.booking; // eslint-disable-line @typescript-eslint/no-unused-vars
    return NextResponse.json({ success: true, data: pub, message: 'Payment successful' });
  }
  if (r.error === 'INSUFFICIENT_BALANCE')
    return NextResponse.json({ success: false, ...r, message: `Wallet balance ₹${r.available} is less than ₹${r.required}` }, { status: 402 });
  return fail(409, r.error, r.message);
}
