import { NextResponse } from 'next/server';
import type { Document } from 'mongodb';
import DatabaseService from '@/lib/database';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest } from '@/lib/api-security';
import { EARNER_ROLES, moneyRules, platformPct, r2 } from '@/lib/earnings';

// Money → Payouts: one row per astrologer / pandit / seller with what they earned, were paid and still have,
// plus their open payout request. Totals for the stat cards are this calendar month.
// ponytail: worked out in memory over all earners (dozens today); move to a paged aggregation past a few thousand.
async function handleGET(req: AuthenticatedNextRequest) {
  const sp = req.nextUrl.searchParams;
  const role = sp.get('role') || '';
  const view = sp.get('view') || ''; // requested | hold
  const search = (sp.get('search') || '').trim().slice(0, 60).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const users = await DatabaseService.getCollection('users');
  const txns = await DatabaseService.getCollection('transactions');

  const people = await users.find({
    user_type: (EARNER_ROLES as readonly string[]).includes(role) ? role : { $in: [...EARNER_ROLES] },
    ...(search && { $or: ['full_name', 'business_name', 'display_id', 'email_address', 'phone_number'].map(k => ({ [k]: { $regex: search, $options: 'i' } })) }),
  }, { projection: { user_id: 1, display_id: 1, full_name: 1, business_name: 1, user_type: 1, profile_image: 1, wallet_balance: 1, reserved_balance: 1,
    commission_percentage: 1, platform_fee_pct: 1, upi_id: 1, bank_details: 1, account_status: 1 } }).toArray();
  const ids = people.map(p => String(p.user_id));

  const [moves, pending, sessionFees] = await Promise.all([
    txns.aggregate([
      { $match: { user_id: { $in: ids }, transaction_type: { $in: ['credit', 'debit', 'withdrawal'] }, status: 'completed' } },
      { $group: { _id: { u: '$user_id', t: '$transaction_type' }, sum: { $sum: '$amount' }, fee: { $sum: { $ifNull: ['$platform_fee', 0] } }, n: { $sum: 1 },
        sessions: { $addToSet: '$session_id' } } },
    ]).toArray(),
    txns.find({ user_id: { $in: ids }, transaction_type: 'withdrawal', status: 'pending' }).sort({ created_at: 1 }).toArray(),
    // per-minute sessions keep their platform share on a separate commission row (session-billing.ts)
    txns.aggregate([
      { $match: { transaction_type: 'commission', status: 'completed', session_id: { $exists: true, $ne: null } } },
      { $group: { _id: '$session_id', fee: { $sum: '$amount' } } },
    ]).toArray(),
  ]);
  const feeOfSession = new Map(sessionFees.map(s => [String(s._id), Number(s.fee) || 0]));
  const sum = (u: string, t: string) => moves.find(m => m._id.u === u && m._id.t === t);
  const rules = await moneyRules();

  const rows = people.map((p: Document) => {
    const id = String(p.user_id);
    const credit = sum(id, 'credit'), debit = sum(id, 'debit'), paidOut = sum(id, 'withdrawal');
    const net = r2((credit?.sum || 0) - (debit?.sum || 0));
    const sessionFee = (credit?.sessions || []).filter(Boolean).reduce((a: number, s: unknown) => a + (feeOfSession.get(String(s)) || 0), 0);
    const fee = r2((credit?.fee || 0) - (debit?.fee || 0) + sessionFee);
    const req = pending.find(t => t.user_id === id);
    const bank = p.bank_details || {};
    return {
      user_id: id, display_id: p.display_id, name: p.user_type === 'merch' && p.business_name ? p.business_name : p.full_name, owner: p.full_name,
      role: p.user_type, photo: p.profile_image || null, status: p.account_status,
      jobs: credit?.n || 0, gross: r2(net + fee), fee, net, paid: r2(paidOut?.sum || 0),
      balance: r2(Number(p.wallet_balance) || 0), available: r2((Number(p.wallet_balance) || 0) - (Number(p.reserved_balance) || 0)),
      rate: platformPct(p, rules),
      upi_id: p.upi_id || '', bank: bank.account_number ? { holder: bank.account_holder_name || '', number: bank.account_number, bank: bank.bank_name || '', ifsc: bank.ifsc_code || '' } : null,
      request: req ? { _id: String(req._id), reference_id: req.reference_id, amount: req.amount, method: req.payment_method, account: req.account_details || {},
        note: req.notes || '', created_at: req.created_at, on_hold: !!req.on_hold, hold_note: req.hold_note || '' } : null,
    };
  }).filter(r => r.jobs || r.paid || r.balance || r.request)
    .filter(r => view === 'requested' ? r.request && !r.request.on_hold : view === 'hold' ? r.request?.on_hold : true)
    .sort((a, b) => Number(!!b.request) - Number(!!a.request) || b.available - a.available);

  const monthStart = new Date(); monthStart.setDate(1); monthStart.setHours(0, 0, 0, 0);
  const [month] = await txns.aggregate([
    { $match: { created_at: { $gte: monthStart }, status: 'completed', $or: [{ transaction_type: 'withdrawal', user_type: { $in: [...EARNER_ROLES] } }, { transaction_type: 'commission' }] } },
    { $group: { _id: null,
      paid: { $sum: { $cond: [{ $eq: ['$transaction_type', 'withdrawal'] }, '$amount', 0] } },
      paidTo: { $addToSet: { $cond: [{ $eq: ['$transaction_type', 'withdrawal'] }, '$user_id', null] } },
      commission: { $sum: { $cond: [{ $eq: ['$transaction_type', 'commission'] }, '$amount', 0] } } } },
  ]).toArray();
  const open = pending.filter(t => people.some(p => p.user_id === t.user_id));
  return NextResponse.json({ success: true, data: { rows, summary: {
    paidThisMonth: r2(month?.paid || 0), paidPeople: (month?.paidTo || []).filter(Boolean).length,
    requested: r2(open.reduce((a, t) => a + Number(t.amount || 0), 0)), requests: open.length, onHold: open.filter(t => t.on_hold).length,
    dues: r2(rows.reduce((a, r) => a + Math.max(0, r.available), 0)),
    commissionThisMonth: r2(month?.commission || 0),
    rates: rules,
  } } });
}

export const GET = withSecurity(handleGET, SecurityPresets.manager);
