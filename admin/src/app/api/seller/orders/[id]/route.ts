import { NextRequest, NextResponse } from 'next/server';
import { ObjectId, type Document } from 'mongodb';
import DatabaseService from '@/lib/database';
import { emailService } from '@/lib/email-service';
import { FULFILMENT_STATUSES, type FulfilmentStatus } from '@/lib/products';
import { sellerAuth, fail, sellerOrder, sellerOrderQuery } from '@/lib/seller';
import { orderStatusAlert } from '@/lib/orders';
import { syncSellerEarnings } from '@/lib/earnings';

// Seller app: GET one order (their items only) / PATCH fulfilment of their items.
type Ctx = { params: Promise<{ id: string }> };
const rank = (s?: string) => Math.max(0, FULFILMENT_STATUSES.indexOf((s || 'pending') as FulfilmentStatus));

async function load(id: string, sellerId: string) {
  if (!ObjectId.isValid(id)) return null;
  return (await DatabaseService.getCollection('orders')).findOne({ _id: new ObjectId(id), ...sellerOrderQuery(sellerId) });
}
const customerOf = async (o: Document) =>
  (await (await DatabaseService.getCollection('users')).findOne({ user_id: o.user_id }, { projection: { full_name: 1, phone_number: 1, email_address: 1 } })) || undefined;

export async function GET(request: NextRequest, { params }: Ctx) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const sellerId = String(auth.seller.user_id);
  const o = await load((await params).id, sellerId);
  if (!o) return fail(404, 'ORDER_NOT_FOUND', 'Order not found');
  return NextResponse.json({ success: true, data: { order: sellerOrder(o, sellerId, await customerOf(o)) } });
}

// Body: { status: 'packed'|'shipped'|'delivered', tracking_number?, courier?, product_ids?: string[] (default: all your items) }
export async function PATCH(request: NextRequest, { params }: Ctx) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const sellerId = String(auth.seller.user_id);
  const o = await load((await params).id, sellerId);
  if (!o) return fail(404, 'ORDER_NOT_FOUND', 'Order not found');
  if (['cancelled', 'refunded'].includes(o.status) || o.payment_status === 'refunded') return fail(409, 'ORDER_CLOSED', `This order is ${o.status} and cannot be fulfilled`);

  const body = await request.json().catch(() => null);
  const status = body?.status as FulfilmentStatus;
  if (!['packed', 'shipped', 'delivered'].includes(status)) return fail(400, 'INVALID_STATUS', 'status must be packed, shipped or delivered');
  const str = (v: unknown, max: number) => (typeof v === 'string' && v.trim() ? v.trim().slice(0, max) : undefined);
  const tracking = str(body.tracking_number, 100);
  const courier = str(body.courier, 100);
  const only: string[] | null = Array.isArray(body.product_ids) && body.product_ids.length ? body.product_ids.map(String) : null;

  const items: Document[] = o.items || [];
  const mine = items.filter(i => i.seller_id === sellerId && (!only || only.includes(String(i.product_id))));
  if (!mine.length || (only && only.some(pid => !mine.some(i => String(i.product_id) === pid)))) {
    return fail(400, 'INVALID_ITEMS', 'product_ids must be products of yours in this order');
  }
  for (const i of mine) {
    if (rank(status) < rank(i.fulfilment_status)) return fail(400, 'INVALID_TRANSITION', `${i.product_name || i.product_id} is already ${i.fulfilment_status}`);
    if (rank(status) >= rank('shipped') && !tracking && !i.tracking_number) return fail(400, 'TRACKING_REQUIRED', 'tracking_number is required to mark items shipped');
  }

  const now = new Date();
  const stamp = { packed: 'packed_at', shipped: 'shipped_at', delivered: 'delivered_at' }[status as 'packed' | 'shipped' | 'delivered'];
  const next = items.map(i => (!mine.includes(i) ? i : {
    ...i, fulfilment_status: status, [stamp]: i.fulfilment_status === status ? i[stamp] || now : now,
    ...(tracking && { tracking_number: tracking }), ...(courier && { courier }),
  }));

  // Whole order ships / delivers by itself only when every item is seller-fulfilled; mixed orders stay with the admin.
  const allSeller = next.every(i => i.seller_id);
  const orderSet: Record<string, unknown> = {};
  if (allSeller && next.every(i => rank(i.fulfilment_status) >= rank('delivered')) && o.status !== 'delivered') {
    Object.assign(orderSet, { status: 'delivered', delivered_at: now, ...(!o.shipped_at && { shipped_at: now }) });
  } else if (allSeller && next.every(i => rank(i.fulfilment_status) >= rank('shipped')) && ['pending', 'confirmed', 'processing'].includes(o.status)) {
    Object.assign(orderSet, { status: 'shipped', shipped_at: now, tracking_number: o.tracking_number || tracking || next.find(i => i.tracking_number)?.tracking_number || null });
  }

  // optimistic guard: two sellers (or seller + admin) updating the same order at once
  const r = await (await DatabaseService.getCollection('orders')).updateOne(
    { _id: o._id, updated_at: o.updated_at },
    { $set: { items: next, ...orderSet, updated_at: now } },
  );
  if (!r.modifiedCount) return fail(409, 'ORDER_CHANGED', 'The order was just updated by someone else. Reload and try again.');

  if (status === 'delivered') await syncSellerEarnings(o._id);
  const customer = await customerOf(o);
  if (orderSet.status) orderStatusAlert(o, String(orderSet.status), tracking);
  if (orderSet.status && customer?.email_address) {
    emailService.sendOrderStatusNotification({
      customerName: customer.full_name || 'Valued Customer', customerEmail: customer.email_address, orderNumber: o.order_number,
      oldStatus: o.status, newStatus: String(orderSet.status), orderDate: new Date(o.created_at).toLocaleDateString('en-IN'),
      totalAmount: o.total_amount, trackingNumber: String(orderSet.tracking_number || o.tracking_number || tracking || ''),
      items: next.map(i => ({ product_name: i.product_name || i.product_id, quantity: i.quantity, price: Number(i.price_at_time ?? i.price ?? 0) })),
    }).catch(e => console.error('order status email failed:', e));
  }

  const updated = { ...o, items: next, ...orderSet, updated_at: now };
  return NextResponse.json({ success: true, message: `Marked ${status}`, data: { order: sellerOrder(updated, sellerId, customer) } });
}
