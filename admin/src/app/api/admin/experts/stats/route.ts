import { NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest } from '@/lib/api-security';
import { periodRange, growth } from '@/lib/periods';
import { r2 } from '@/lib/earnings';
import { denyAccountAccess } from '@/lib/staff-access';

// Astrologers / Pandits pages: the period banner (Total Revenue, Active Sessions, New Registrations,
// Pending Payouts) and, for the user_ids on screen, Jobs / Earnings / Rating / Pending payout per row.
// Revenue = what customers paid for work in the period: consultation sessions (astrologers) plus
// puja, mantra and plan bookings by booking date, paid and not cancelled.
async function handleGET(req: AuthenticatedNextRequest) {
  const sp = req.nextUrl.searchParams;
  const role = sp.get('role') === 'pandit' ? 'pandit' : 'astrologer';
  const denied = await denyAccountAccess(req, [role]); // managers: only roles they were given
  if (denied) return denied;
  const r = periodRange(sp.get('period') || 'Today');
  const ids = (sp.get('ids') || '').split(',').map(s => s.trim()).filter(Boolean).slice(0, 200);
  const [users, bookings, sessions, txns] = await Promise.all(['users', 'bookings', 'sessions', 'transactions'].map(c => DatabaseService.getCollection(c)));

  const paidBookings = (from: Date, to: Date) => bookings.aggregate<{ n: number; sum: number }>([
    { $match: { assigned_type: role, payment_status: 'paid', status: { $ne: 'cancelled' }, created_at: { $gte: from, $lt: to } } },
    { $group: { _id: null, n: { $sum: 1 }, sum: { $sum: '$amount' } } },
  ]).next();
  const sessionTotals = (from: Date, to: Date) => role !== 'astrologer' ? Promise.resolve(null) : sessions.aggregate<{ n: number; sum: number }>([
    { $match: { created_at: { $gte: from, $lt: to } } },
    { $group: { _id: null, n: { $sum: 1 }, sum: { $sum: { $ifNull: ['$total_amount', 0] } } } },
  ]).next();
  const joined = (from: Date, to: Date) => users.countDocuments({ user_type: role, created_at: { $gte: from, $lt: to } });

  const [b, bPrev, s, sPrev, reg, regPrev, pending] = await Promise.all([
    paidBookings(r.from, r.to), paidBookings(r.prevFrom, r.prevTo), sessionTotals(r.from, r.to), sessionTotals(r.prevFrom, r.prevTo),
    joined(r.from, r.to), joined(r.prevFrom, r.prevTo),
    txns.aggregate<{ _id: string; sum: number; n: number }>([
      { $match: { transaction_type: 'withdrawal', status: 'pending', user_type: role } },
      { $group: { _id: '$user_id', sum: { $sum: '$amount' }, n: { $sum: 1 } } },
    ]).toArray(),
  ]);
  const revenue = (b?.sum || 0) + (s?.sum || 0), revenuePrev = (bPrev?.sum || 0) + (sPrev?.sum || 0);
  const jobs = (b?.n || 0) + (s?.n || 0), jobsPrev = (bPrev?.n || 0) + (sPrev?.n || 0);
  const pendingSum = pending.reduce((a, p) => a + p.sum, 0), pendingN = pending.reduce((a, p) => a + p.n, 0);

  // Per row: completed jobs and what they earned (net of platform fee), all time
  const rows: Record<string, { jobs: number; earned: number; rating: number | null; reviews: number; pending: number }> = {};
  if (ids.length) {
    const [people, done, credits] = await Promise.all([
      users.find({ user_id: { $in: ids }, user_type: role }, { projection: { user_id: 1, rating: 1, total_reviews: 1 } }).toArray(),
      bookings.aggregate<{ _id: string; n: number }>([
        { $match: { assigned_to: { $in: ids }, status: 'completed' } }, { $group: { _id: '$assigned_to', n: { $sum: 1 } } },
      ]).toArray(),
      role === 'astrologer' ? sessions.aggregate<{ _id: string; n: number }>([
        { $match: { astrologer_id: { $in: ids }, status: 'completed' } }, { $group: { _id: '$astrologer_id', n: { $sum: 1 } } },
      ]).toArray() : Promise.resolve([]),
    ]);
    const earned = await txns.aggregate<{ _id: string; sum: number }>([
      { $match: { user_id: { $in: ids }, transaction_type: { $in: ['credit', 'debit'] }, status: 'completed', $or: [{ earning_key: { $exists: true } }, { session_id: { $exists: true } }] } },
      { $group: { _id: '$user_id', sum: { $sum: { $cond: [{ $eq: ['$transaction_type', 'debit'] }, { $multiply: ['$amount', -1] }, '$amount'] } } } },
    ]).toArray();
    const by = <T extends { _id: string }>(a: T[]) => new Map(a.map(x => [x._id, x]));
    const d = by(done), c = by(credits), e = by(earned), p = by(pending);
    for (const u of people) {
      const id = String(u.user_id);
      rows[id] = { jobs: (d.get(id)?.n || 0) + (c.get(id)?.n || 0), earned: r2(e.get(id)?.sum || 0),
        rating: Number(u.rating) > 0 ? Number(u.rating) : null, reviews: Number(u.total_reviews) || 0, pending: r2(p.get(id)?.sum || 0) };
    }
  }

  // All-time cards under the header
  const [doneAll, earnedAll, rated] = await Promise.all([
    bookings.countDocuments({ assigned_type: role, status: 'completed' }).then(async n => n + (role === 'astrologer' ? await sessions.countDocuments({ status: 'completed' }) : 0)),
    txns.aggregate<{ sum: number }>([
      { $match: { user_type: role, transaction_type: { $in: ['credit', 'debit'] }, status: 'completed', $or: [{ earning_key: { $exists: true } }, { session_id: { $exists: true } }] } },
      { $group: { _id: null, sum: { $sum: { $cond: [{ $eq: ['$transaction_type', 'debit'] }, { $multiply: ['$amount', -1] }, '$amount'] } } } },
    ]).next(),
    users.aggregate<{ avg: number; n: number }>([
      { $match: { user_type: role, rating: { $gt: 0 } } }, { $group: { _id: null, avg: { $avg: '$rating' }, n: { $sum: 1 } } },
    ]).next(),
  ]);

  return NextResponse.json({
    success: true,
    totals: { jobs: doneAll, earned: r2(earnedAll?.sum || 0), avgRating: rated ? Math.round(rated.avg * 10) / 10 : null },
    banner: [
      { label: 'Total Revenue', value: r2(revenue), money: true, note: growth(revenue, revenuePrev), icon: '💰' },
      { label: 'Active Sessions', value: jobs, note: growth(jobs, jobsPrev), icon: role === 'pandit' ? '📿' : '💬' },
      { label: 'New Registrations', value: reg, note: growth(reg, regPrev), icon: '🌟' },
      { label: 'Pending Payouts', value: r2(pendingSum), money: true, note: `${pendingN} request${pendingN === 1 ? '' : 's'}`, icon: '⏳' },
    ],
    rows,
  });
}

export const GET = withSecurity(handleGET, SecurityPresets.manager);
