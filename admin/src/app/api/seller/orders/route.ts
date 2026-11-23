import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { FULFILMENT_STATUSES, type FulfilmentStatus } from '@/lib/products';
import { sellerAuth, sellerOrder, sellerOrderQuery } from '@/lib/seller';

// Seller app: paid orders containing the seller's products — only their items, ship-to address and customer contact.
// ?fulfilment=pending|packed|shipped|delivered (orders with at least one of their items at that step), ?page, ?limit
export async function GET(request: NextRequest) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const sellerId = String(auth.seller.user_id);
  const sp = request.nextUrl.searchParams;
  const page = Math.max(1, parseInt(sp.get('page') || '1') || 1);
  const limit = Math.min(100, Math.max(1, parseInt(sp.get('limit') || '20') || 20));
  const q: Record<string, unknown> = sellerOrderQuery(sellerId);
  const step = sp.get('fulfilment') as FulfilmentStatus | null;
  if (step && FULFILMENT_STATUSES.includes(step)) {
    // older seller items have no fulfilment_status yet = pending
    q.items = { $elemMatch: { seller_id: sellerId, fulfilment_status: step === 'pending' ? { $in: ['pending', null] } : step } };
  }

  const col = await DatabaseService.getCollection('orders');
  const [orders, total] = await Promise.all([
    col.find(q).sort({ created_at: -1 }).skip((page - 1) * limit).limit(limit).toArray(),
    col.countDocuments(q),
  ]);
  const customers = new Map((await (await DatabaseService.getCollection('users'))
    .find({ user_id: { $in: [...new Set(orders.map(o => o.user_id))] } }, { projection: { user_id: 1, full_name: 1, phone_number: 1 } }).toArray())
    .map(u => [u.user_id, u]));

  return NextResponse.json({
    success: true,
    data: {
      orders: orders.map(o => sellerOrder(o, sellerId, customers.get(o.user_id))),
      pagination: { page, limit, total, totalPages: Math.max(1, Math.ceil(total / limit)) },
    },
  });
}
