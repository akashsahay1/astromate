import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser, unauthorized } from '@/lib/security';

// The user closed Razorpay checkout: mark their still-pending order cancelled right away
// (otherwise it shows as "Pending" until the 30-minute expiry). A late payment still settles:
// settleRazorpayPayment accepts cancelled orders.
export async function POST(request: NextRequest) {
  const auth = await getAuthUser(request);
  if (!auth) return unauthorized();
  const { order_id } = await request.json().catch(() => ({}));
  if (typeof order_id !== 'string' || !order_id.startsWith('order_')) {
    return NextResponse.json({ success: false, error: 'INVALID_ORDER', message: 'order_id is required' }, { status: 400 });
  }
  const txns = await DatabaseService.getCollection('transactions');
  const r = await txns.updateOne(
    { razorpay_order_id: order_id, user_id: auth.userId, payment_method: 'razorpay', status: 'pending' },
    { $set: { status: 'cancelled', failure_reason: 'Checkout closed by user', updated_at: new Date() } },
  );
  return NextResponse.json({ success: true, cancelled: r.modifiedCount === 1 });
}
