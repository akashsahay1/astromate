// Live booking payment / cancel / pandit tests against the local dev server. Creates and removes its own data.
// Run from admin/ with the dev server on :4001: node scripts/test-bookings.mjs
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env' });
const { MongoClient } = mongodb;

const API = 'http://127.0.0.1:4001/api';
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const call = async (method, path, token, body) => {
  const r = await fetch(API + path, { method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) }, body: body && JSON.stringify(body) });
  let j; try { j = await r.json(); } catch { j = null; }
  return { s: r.status, j };
};
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra)); if (!cond) process.exitCode = 1; };

(async () => {
  const c = await MongoClient.connect('mongodb://127.0.0.1:27017');
  const db = c.db('astromateDB');
  const users = db.collection('users'), txns = db.collection('transactions'), bookings = db.collection('bookings');
  const C = 'test_bk_cust', P = 'test_bk_pandit', Q = 'test_bk_pandit_pending', A = 'test_bk_astro';
  const svc = { id: 'test_bk_svc', name_en: 'Test Puja', price: 1000, platform_fee: 200, status: 'active', created_at: new Date() };
  const plan = { id: 'test_bk_plan', name_en: 'Test Plan', price: 300, status: 'active', created_at: new Date() };
  const cleanup = async () => {
    await users.deleteMany({ user_id: { $in: [C, P, Q, A] } });
    await txns.deleteMany({ user_id: C });
    await bookings.deleteMany({ customer_id: C });
    await db.collection('site_pooja_services').deleteMany({ id: svc.id });
    await db.collection('site_mool_yojana').deleteMany({ id: plan.id });
  };
  await cleanup();
  await db.collection('site_pooja_services').insertOne(svc);
  await db.collection('site_mool_yojana').insertOne(plan);
  await users.insertMany([
    { user_id: C, user_type: 'customer', full_name: 'Bk Cust', account_status: 'active', wallet_balance: 500 },
    { user_id: P, user_type: 'pandit', full_name: 'Bk Pandit', account_status: 'active', verification_status: 'verified' },
    { user_id: Q, user_type: 'pandit', full_name: 'Bk Pending', account_status: 'active', verification_status: 'pending' },
    { user_id: A, user_type: 'astrologer', full_name: 'Bk Astro', account_status: 'active', verification_status: 'verified' },
  ]);
  const tC = tok(C, 'customer'), tP = tok(P, 'pandit'), tQ = tok(Q, 'pandit'), tA = tok(A, 'astrologer');
  const bal = async () => (await users.findOne({ user_id: C })).wallet_balance;
  const future = new Date(Date.now() + 86400000).toISOString();
  const book = (extra) => call('POST', '/bookings', tC, { booking_type: 'puja', service_id: svc.id, scheduled_at: future, ...extra });

  try {
    ok('pay without token → 401', (await call('POST', '/bookings/BK1/pay')).s === 401);
    ok('pandit API with customer token → 401', (await call('GET', '/pandit/bookings', tC)).s === 401);
    ok('unapproved pandit → 401', (await call('GET', '/pandit/summary', tQ)).s === 401);

    const short = await book({ pay_now: true });
    ok('pay_now short → 402 with amounts', short.s === 402 && short.j.required === 1000 && short.j.available === 500, short);
    ok('…and nothing created', (await bookings.countDocuments({ customer_id: C })) === 0);

    const b1 = (await book()).j.data;
    const p1 = await call('POST', `/bookings/${b1.booking_id}/pay`, tC);
    ok('pay short → 402', p1.s === 402 && p1.j.error === 'INSUFFICIENT_BALANCE', p1);
    await users.updateOne({ user_id: C }, { $set: { wallet_balance: 2500 } });
    const [x, y] = await Promise.all([call('POST', `/bookings/${b1.booking_id}/pay`, tC), call('POST', `/bookings/${b1.booking_id}/pay`, tC)]);
    ok('double pay → exactly one succeeds', [x.s, y.s].sort().join() === '200,409', [x, y]);
    ok('wallet debited once', (await bal()) === 1500, await bal());
    ok('debit txn recorded', (await txns.countDocuments({ user_id: C, transaction_type: 'debit', purpose: 'booking', booking_id: b1.booking_id })) === 1);

    const c1 = await call('POST', `/bookings/${b1.booking_id}/cancel`, tC);
    ok('cancel paid → refunded', c1.s === 200 && c1.j.data.payment_status === 'refunded' && c1.j.data.refunded_amount === 1000, c1);
    ok('wallet refunded', (await bal()) === 2500, await bal());
    ok('cancel twice → 409', (await call('POST', `/bookings/${b1.booking_id}/cancel`, tC)).s === 409);

    const b2 = (await book({ pay_now: true })).j.data;
    ok('pay_now → paid with platform_fee snapshot', b2.payment_status === 'paid' && b2.platform_fee === 200, b2);
    await bookings.updateOne({ booking_id: b2.booking_id }, { $set: { status: 'assigned', assigned_to: P, assigned_name: 'Bk Pandit' } });
    ok('pandit sees assigned', (await call('GET', '/pandit/bookings?status=assigned', tP)).j.data.bookings.some(b => b.booking_id === b2.booking_id));
    ok('decline needs reason', (await call('PATCH', `/pandit/bookings/${b2.booking_id}`, tP, { action: 'decline' })).s === 400);
    const d = await call('PATCH', `/pandit/bookings/${b2.booking_id}`, tP, { action: 'decline', reason: 'Travelling' });
    ok('decline → pending, unassigned', d.s === 200 && d.j.data.status === 'pending' && !d.j.data.assigned_to, d);
    ok('declined booking no longer visible', (await call('PATCH', `/pandit/bookings/${b2.booking_id}`, tP, { action: 'accept' })).s === 404);

    await bookings.updateOne({ booking_id: b2.booking_id }, { $set: { status: 'assigned', assigned_to: P } });
    ok('accept → confirmed', (await call('PATCH', `/pandit/bookings/${b2.booking_id}`, tP, { action: 'accept' })).j.data.status === 'confirmed');
    ok('complete before time → 400', (await call('PATCH', `/pandit/bookings/${b2.booking_id}`, tP, { action: 'complete' })).s === 400);
    ok('customer cannot cancel confirmed', (await call('POST', `/bookings/${b2.booking_id}/cancel`, tC)).s === 409);
    await bookings.updateOne({ booking_id: b2.booking_id }, { $set: { scheduled_at: new Date(Date.now() - 60000) } });
    ok('complete after time → completed', (await call('PATCH', `/pandit/bookings/${b2.booking_id}`, tP, { action: 'complete' })).j.data.status === 'completed');
    const s = (await call('GET', '/pandit/summary', tP)).j.data;
    ok('summary earnings = amount − platform_fee', s.earnings === 800 && s.counts.completed === 1, s);

    // Consultation (Mool Yojana plan): no address, priced from the plan, handled by an astrologer
    const k = await call('POST', '/bookings', tC, { booking_type: 'consultation', service_id: plan.id, scheduled_at: future, amount: 1, pay_now: true });
    ok('consultation booked + paid at plan price', k.s === 201 && k.j.data.booking_type === 'consultation' && k.j.data.amount === 300 && k.j.data.payment_status === 'paid', k);
    ok('unknown booking_type → 400', (await call('POST', '/bookings', tC, { booking_type: 'constructor', service_id: plan.id, scheduled_at: future })).s === 400);
    ok('astrologer API with pandit token → 401', (await call('GET', '/astrologer/bookings', tP)).s === 401);
    await bookings.updateOne({ booking_id: k.j.data.booking_id }, { $set: { status: 'assigned', assigned_to: A, assigned_name: 'Bk Astro', assigned_type: 'astrologer' } });
    ok('astrologer sees assigned consultation', (await call('GET', '/astrologer/bookings?status=assigned', tA)).j.data.bookings.some(b => b.booking_id === k.j.data.booking_id));
    ok('pandit cannot act on it', (await call('PATCH', `/pandit/bookings/${k.j.data.booking_id}`, tP, { action: 'accept' })).s === 404);
    ok('astrologer accept → confirmed', (await call('PATCH', `/astrologer/bookings/${k.j.data.booking_id}`, tA, { action: 'accept' })).j.data.status === 'confirmed');
    ok('astrologer summary counts it', (await call('GET', '/astrologer/summary', tA)).j.data.counts.confirmed === 1);
  } finally {
    await cleanup();
    await c.close();
  }
})();
