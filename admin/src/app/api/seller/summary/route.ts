import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { sellerAuth, sellerOrderQuery } from '@/lib/seller';

// Seller app home: product counts by review status, orders still to fulfil, revenue from delivered items.
export async function GET(request: NextRequest) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const sellerId = String(auth.seller.user_id);

  const [byStatus, [orders]] = await Promise.all([
    (await DatabaseService.getCollection('products')).aggregate([
      { $match: { seller_id: sellerId } },
      { $group: { _id: { $ifNull: ['$approval_status', 'approved'] }, n: { $sum: 1 }, active: { $sum: { $cond: [{ $ne: ['$is_active', false] }, 1, 0] } } } },
    ]).toArray(),
    (await DatabaseService.getCollection('orders')).aggregate([
      { $match: sellerOrderQuery(sellerId) },
      { $project: { status: 1, items: { $filter: { input: '$items', as: 'i', cond: { $eq: ['$$i.seller_id', sellerId] } } } } },
      { $facet: {
        to_fulfil: [
          { $match: { status: { $nin: ['cancelled', 'refunded'] }, 'items.fulfilment_status': { $in: ['pending', 'packed', null] } } },
          { $count: 'n' },
        ],
        total_orders: [{ $count: 'n' }],
        revenue: [
          { $match: { status: { $nin: ['cancelled', 'refunded'] } } },
          { $unwind: '$items' },
          { $match: { 'items.fulfilment_status': 'delivered' } },
          { $group: { _id: null, total: { $sum: '$items.total_price' }, units: { $sum: '$items.quantity' } } },
        ],
      } },
    ]).toArray(),
  ]);

  const count = (s: string) => byStatus.find(b => b._id === s)?.n || 0;
  return NextResponse.json({
    success: true,
    data: {
      products: {
        total: byStatus.reduce((t, b) => t + b.n, 0),
        live: byStatus.find(b => b._id === 'approved')?.active || 0,
        pending: count('pending'), approved: count('approved'), rejected: count('rejected'),
      },
      orders: { total: orders.total_orders[0]?.n || 0, to_fulfil: orders.to_fulfil[0]?.n || 0 },
      // ponytail: gross item value of delivered items; platform commission / payouts not modelled yet
      revenue: { delivered_total: orders.revenue[0]?.total || 0, delivered_units: orders.revenue[0]?.units || 0 },
    },
  });
}
