import { NextResponse } from 'next/server';
import { ObjectId } from 'mongodb';
import DatabaseService from '@/lib/database';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest } from '@/lib/api-security';
import { r2 } from '@/lib/earnings';
import { denyAccountAccess } from '@/lib/staff-access';

// The full-screen expert profile (Arvind's design): KPIs, recent work, payouts and sign-ins for one
// astrologer or pandit. Personal / bank details come from /api/users/[id] as before.
async function handleGET(req: AuthenticatedNextRequest) {
  const id = req.nextUrl.pathname.split('/').at(-2) || '';
  if (!ObjectId.isValid(id)) return NextResponse.json({ success: false, message: 'Invalid id' }, { status: 400 });
  const [users, bookings, sessions, txns, logins] = await Promise.all(['users', 'bookings', 'sessions', 'transactions', 'login_history'].map(c => DatabaseService.getCollection(c)));
  const u = await users.findOne({ _id: new ObjectId(id), user_type: { $in: ['astrologer', 'pandit'] } },
    { projection: { user_id: 1, user_type: 1, wallet_balance: 1, reserved_balance: 1, last_login: 1 } });
  if (!u) return NextResponse.json({ success: false, message: 'Not found' }, { status: 404 });
  const denied = await denyAccountAccess(req, [u.user_type]);
  if (denied) return denied;
  const uid = String(u.user_id);

  const [jobs, calls, moves, payouts, signins] = await Promise.all([
    bookings.find({ assigned_to: uid }, { projection: { booking_id: 1, booking_type: 1, service_name: 1, customer_name: 1, location: 1, address: 1, scheduled_at: 1, amount: 1, status: 1, earning: 1, started_at: 1, created_at: 1 } })
      .sort({ scheduled_at: -1 }).limit(50).toArray(),
    u.user_type === 'astrologer'
      ? sessions.find({ astrologer_id: uid }, { projection: { session_id: 1, session_type: 1, user_id: 1, status: 1, total_amount: 1, duration_minutes: 1, created_at: 1 } }).sort({ created_at: -1 }).limit(50).toArray()
      : Promise.resolve([]),
    txns.aggregate<{ _id: string; sum: number; n: number }>([
      { $match: { user_id: uid, status: 'completed', transaction_type: { $in: ['credit', 'debit', 'withdrawal'] } } },
      { $group: { _id: '$transaction_type', sum: { $sum: '$amount' }, n: { $sum: 1 } } },
    ]).toArray(),
    txns.find({ user_id: uid, transaction_type: 'withdrawal' }, { projection: { transaction_id: 1, amount: 1, status: 1, payment_method: 1, notes: 1, admin_notes: 1, hold_note: 1, on_hold: 1, created_at: 1, processed_at: 1, updated_at: 1 } })
      .sort({ created_at: -1 }).limit(30).toArray(),
    logins.find({ user_id: uid }, { projection: { _id: 0, at: 1, ok: 1, ip: 1, device: 1, method: 1 } }).sort({ at: -1 }).limit(30).toArray(),
  ]);

  // Customer names for sessions (sessions store ids only)
  const names = new Map((await users.find({ user_id: { $in: [...new Set(calls.map(c => String(c.user_id)))] } }, { projection: { user_id: 1, full_name: 1 } }).toArray())
    .map(x => [String(x.user_id), String(x.full_name || '')]));
  const sum = (t: string) => moves.find(m => m._id === t)?.sum || 0;
  const pendingReq = payouts.filter(p => p.status === 'pending').reduce((a, p) => a + Number(p.amount || 0), 0);

  return NextResponse.json({
    success: true,
    kpis: {
      jobs: jobs.filter(j => j.status === 'completed').length + calls.filter(c => c.status === 'completed').length,
      earned: r2(sum('credit') - sum('debit')),
      paid: r2(sum('withdrawal')),
      balance: r2(Number(u.wallet_balance || 0)),
      requested: r2(pendingReq),
    },
    work: [
      ...jobs.map(j => ({ kind: j.booking_type === 'mantra' ? 'Mantra' : j.booking_type === 'plan' ? 'Plan' : 'Puja', ref: j.booking_id, title: j.service_name, customer: j.customer_name,
        where: j.location || j.address || '', at: j.scheduled_at || j.created_at, amount: Number(j.amount || 0), earned: j.earning?.net ?? null, status: j.status })),
      ...calls.map(c => ({ kind: c.session_type === 'chat' ? 'Chat' : c.session_type === 'video_call' ? 'Video call' : 'Call', ref: c.session_id, title: '',
        customer: names.get(String(c.user_id)) || '—', where: '', at: c.created_at, amount: Number(c.total_amount || 0), minutes: c.duration_minutes ?? null, status: c.status })),
    ].sort((a, b) => +new Date(b.at) - +new Date(a.at)).slice(0, 60),
    payouts: payouts.map(p => ({ id: p.transaction_id, amount: p.amount, status: p.on_hold && p.status === 'pending' ? 'on_hold' : p.status, method: p.payment_method,
      note: p.admin_notes || p.hold_note || p.notes || '', at: p.created_at, done: p.processed_at || (p.status !== 'pending' ? p.updated_at : null) })),
    logins: signins,
    lastLogin: u.last_login || null,
  });
}

export const GET = withSecurity(handleGET, SecurityPresets.manager);
