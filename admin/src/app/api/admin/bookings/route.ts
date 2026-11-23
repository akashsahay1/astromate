import { NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest } from '@/lib/api-security';
import { BOOKING_STATUSES, BOOKING_TYPES } from '@/lib/bookings';

const escRe = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// GET /api/admin/bookings?status=&booking_type=&search=&from_date=&to_date=&page=&limit=
// counts: per status over all bookings (hero + quick filters), unaffected by the filters.
async function handleGET(request: AuthenticatedNextRequest) {
  const sp = request.nextUrl.searchParams;
  const page = Math.max(1, parseInt(sp.get('page') || '1') || 1);
  const limit = Math.min(100, Math.max(1, parseInt(sp.get('limit') || '20') || 20));
  const status = sp.get('status') || '';
  const type = sp.get('booking_type') || '';
  const search = (sp.get('search') || '').trim().slice(0, 100);
  const from = sp.get('from_date');
  const to = sp.get('to_date');

  const query: Record<string, unknown> = {};
  if ((BOOKING_STATUSES as readonly string[]).includes(status)) query.status = status;
  if ((BOOKING_TYPES as readonly string[]).includes(type)) query.booking_type = type;
  if (search) {
    const re = { $regex: escRe(search), $options: 'i' };
    query.$or = [{ booking_id: re }, { customer_name: re }, { customer_phone: re }, { service_name: re }];
  }
  if (from || to) {
    const range: Record<string, Date> = {};
    if (from && !isNaN(Date.parse(from))) range.$gte = new Date(from);
    if (to && !isNaN(Date.parse(to))) range.$lte = new Date(`${to.slice(0, 10)}T23:59:59.999`);
    if (Object.keys(range).length) query.scheduled_at = range;
  }

  const col = await DatabaseService.getCollection('bookings');
  const [bookings, total, grouped] = await Promise.all([
    col.find(query).sort({ created_at: -1 }).skip((page - 1) * limit).limit(limit).toArray(),
    col.countDocuments(query),
    col.aggregate<{ _id: string; n: number }>([{ $group: { _id: '$status', n: { $sum: 1 } } }]).toArray(),
  ]);
  const counts: Record<string, number> = { all: 0, ...Object.fromEntries(BOOKING_STATUSES.map(s => [s, 0])) };
  for (const g of grouped) { counts[g._id] = g.n; counts.all += g.n; }

  return NextResponse.json({
    success: true,
    data: { bookings, counts, pagination: { page, limit, total, totalPages: Math.max(1, Math.ceil(total / limit)) } },
  });
}

export const GET = withSecurity(handleGET, SecurityPresets.manager);
