// Earnings + payouts for pandits, astrologer price plans and sellers. Creates and removes its own data.
// Run from admin/ with the server on :4001: node scripts/test-earnings.mjs
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env' });

const API = 'http://127.0.0.1:4001/api';
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const call = async (method, path, token, body, headers = {}) => {
  const r = await fetch(API + path, { method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }), ...headers }, body: body === undefined ? undefined : JSON.stringify(body) });
  let j; try { j = await r.json(); } catch { j = null; }
  return { s: r.status, j };
};
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra)); if (!cond) process.exitCode = 1; };

const c = await mongodb.MongoClient.connect(process.env.MONGODB_URL || 'mongodb://127.0.0.1:27017');
const db = c.db(process.env.DB_NAME || 'astromateDB');
const users = db.collection('users'), txns = db.collection('transactions'), bookings = db.collection('bookings'), orders = db.collection('orders');
const P = 'test_earn_pandit', A = 'test_earn_astro', S = 'test_earn_seller', C = 'test_earn_cust', ADM = 'test_earn_admin', Q = 'test_earn_pending';
const IDS = [P, A, S, C, ADM, Q];
const cleanup = async () => {
  await users.deleteMany({ user_id: { $in: IDS } });
  await txns.deleteMany({ $or: [{ user_id: { $in: IDS } }, { earner_user_id: { $in: IDS } }] });
  await bookings.deleteMany({ customer_id: C });
  await orders.deleteMany({ user_id: C });
};
const bal = async id => (await users.findOne({ user_id: id })).wallet_balance;
const rules = (await db.collection('app_settings').findOne({ type: 'general' }))?.commission ?? {};
const panditPct = Number(rules.panditRate ?? 10), sellerPct = Number(rules.sellerRate ?? 15), minPayout = Number(rules.minimumPayout ?? 1000);
const bank = { account_holder_name: 'Test', account_number: '123456789012', bank_name: 'SBI', ifsc_code: 'SBIN0001234' };

await cleanup();
const now = new Date();
await users.insertMany([
  { user_id: P, user_type: 'pandit', full_name: 'Earn Pandit', account_status: 'active', verification_status: 'verified', wallet_balance: 0, bank_details: bank, created_at: now },
  { user_id: Q, user_type: 'pandit', full_name: 'Earn Pending', account_status: 'pending_verification', verification_status: 'pending', wallet_balance: 5000, bank_details: bank, created_at: now },
  { user_id: A, user_type: 'astrologer', full_name: 'Earn Astro', account_status: 'active', verification_status: 'verified', wallet_balance: 0, commission_percentage: { call: 30, chat: 30, video: 30 }, created_at: now },
  { user_id: S, user_type: 'merch', full_name: 'Earn Seller', business_name: 'Earn Shop', account_status: 'active', verification_status: 'verified', wallet_balance: 0, bank_details: bank, created_at: now },
  { user_id: C, user_type: 'customer', full_name: 'Earn Cust', account_status: 'active', wallet_balance: 0, created_at: now },
  { user_id: ADM, user_type: 'administrator', full_name: 'Earn Admin', account_status: 'active', created_at: now },
]);
const tP = tok(P, 'pandit'), tS = tok(S, 'merch'), tQ = tok(Q, 'pandit');
const adm = { Cookie: `auth-token=${tok(ADM, 'administrator')}` };
const r0 = await fetch(API + '/csrf', { headers: adm });
const j0 = await r0.json().catch(() => ({}));
const H = { Cookie: `${adm.Cookie}; ${r0.headers.getSetCookie().map(x => x.split(';')[0]).join('; ')}`, 'x-csrf-token': j0.csrfToken || j0.token || j0.data?.csrfToken || '' };
const past = new Date(Date.now() - 3600_000);
const booking = async (id, extra) => (await bookings.insertOne({
  booking_id: id, booking_type: 'puja', service_id: 'x', service_name: 'Test Puja', customer_id: C, customer_name: 'Earn Cust', customer_phone: '',
  scheduled_at: past, amount: 1000, payment_status: 'paid', status: 'confirmed', assigned_to: P, assigned_type: 'pandit', status_history: [], created_at: now, updated_at: now, ...extra,
})).insertedId;

try {
  // --- pandit booking with a ₹ fee: both "complete" taps at once → paid once
  await booking('BK99901', { platform_fee: 200 });
  const done = await Promise.all([1, 2].map(() => call('PATCH', '/pandit/bookings/BK99901', tP, { action: 'complete' })));
  ok('complete twice at once → one succeeds', done.filter(r => r.s === 200).length === 1, done.map(d => [d.s, d.j?.message]));
  ok('pandit credited amount − ₹ fee once (800)', (await bal(P)) === 800, await bal(P));
  ok('credit + commission rows written', (await txns.countDocuments({ earning_key: 'booking:BK99901' })) === 2);
  ok('booking remembers the earning', (await bookings.findOne({ booking_id: 'BK99901' })).earning?.net === 800);

  // --- no ₹ fee: the pandit percentage (default, then their own)
  await booking('BK99902', {});
  await call('PATCH', '/pandit/bookings/BK99902', tP, { action: 'complete' });
  ok(`no fee → ${panditPct}% kept`, (await bal(P)) === 800 + 1000 * (100 - panditPct) / 100, await bal(P));
  await users.updateOne({ user_id: P }, { $set: { platform_fee_pct: 5 } });
  await booking('BK99903', {});
  await call('PATCH', '/pandit/bookings/BK99903', tP, { action: 'complete' });
  const afterOwn = 800 + 1000 * (100 - panditPct) / 100 + 950;
  ok("pandit's own 5% wins", (await bal(P)) === afterOwn, await bal(P));
  ok('pandit summary shows credited total', (await call('GET', '/pandit/summary', tP)).j?.data?.earnings === afterOwn);

  // --- unpaid completed booking earns nothing
  await booking('BK99904', { payment_status: 'pending' });
  await call('PATCH', '/pandit/bookings/BK99904', tP, { action: 'complete' });
  ok('unpaid booking → no credit', (await bal(P)) === afterOwn);

  // --- astrologer price plan completed by the admin: astrologer's own 30%
  await booking('BK99905', { booking_type: 'consultation', assigned_to: A, assigned_type: 'astrologer', amount: 600 });
  const adminDone = await call('PATCH', '/admin/bookings/BK99905', null, { action: 'status', status: 'completed' }, H);
  ok('admin completes plan booking', adminDone.s === 200, adminDone);
  ok('astrologer gets 70% of 600 (420)', (await bal(A)) === 420, await bal(A));

  // --- seller: delivered once, refund taken back once
  const oid = (await orders.insertOne({
    order_id: 'test_earn_o1', order_number: 'ORDT901', user_id: C, status: 'confirmed', payment_status: 'paid', payment_method: 'wallet', total_amount: 1230, subtotal: 1000,
    items: [{ product_id: 'p1', product_name: 'Rudraksha', quantity: 2, price_at_time: 500, total_price: 1000, seller_id: S, fulfilment_status: 'pending' },
      { product_id: 'p2', product_name: 'Platform item', quantity: 1, price_at_time: 50, total_price: 50, seller_id: null }],
    created_at: now, updated_at: now,
  })).insertedId;
  const ship = await call('PATCH', `/seller/orders/${oid}`, tS, { status: 'shipped', tracking_number: 'TRK1' });
  ok('seller ships', ship.s === 200, ship);
  ok('shipped is not paid yet', (await bal(S)) === 0);
  const del = await call('PATCH', `/seller/orders/${oid}`, tS, { status: 'delivered' });
  const sellerNet = 1000 * (100 - sellerPct) / 100;
  ok(`delivered → seller gets ${100 - sellerPct}% of item price (${sellerNet})`, del.s === 200 && (await bal(S)) === sellerNet, [del.s, await bal(S)]);
  const bulk = await call('POST', '/admin/orders/bulk-update', null, { order_ids: [String(oid)], status: 'delivered' }, H);
  ok('admin marking delivered again pays nothing more', bulk.s === 200 && (await bal(S)) === sellerNet, [bulk.s, await bal(S)]);
  const ref = await Promise.all([1, 2].map(() => call('PUT', '/admin/orders', null, { order_id: String(oid), status: 'refunded', payment_status: 'refunded' }, H)));
  ok('refund takes the earning back once', ref.every(r => r.s === 200) && (await bal(S)) === 0, [ref.map(r => r.s), await bal(S)]);
  ok('refund leaves one debit row', (await txns.countDocuments({ user_id: S, transaction_type: 'debit' })) === 1);
  ok('commission row cancelled', (await txns.findOne({ earning_key: `order:${oid}:0`, transaction_type: 'commission' }))?.status === 'cancelled');

  // --- payouts for pandits and sellers
  ok('unapproved pandit cannot withdraw', (await call('POST', '/astrologers/payouts', tQ, { amount: minPayout })).s === 403);
  if (minPayout > 1) ok('below minimum refused', (await call('POST', '/astrologers/payouts', tP, { amount: minPayout - 1 })).j?.error === 'INVALID_AMOUNT');
  ok('UPI chosen but not saved → refused', (await call('POST', '/astrologers/payouts', tP, { amount: minPayout, method: 'upi' })).j?.error === 'NO_PAYMENT_METHOD');
  await users.updateOne({ user_id: S }, { $set: { wallet_balance: 200000 } });
  await txns.insertOne({ user_id: S, user_type: 'merch', transaction_type: 'withdrawal', amount: 99500, status: 'completed', created_at: new Date() });
  ok('seller daily limit ₹1,00,000', (await call('POST', '/astrologers/payouts', tS, { amount: 1000 })).j?.error === 'AMOUNT_TOO_HIGH');
  await users.updateOne({ user_id: P }, { $set: { upi_id: 'earn@okaxis', wallet_balance: Math.max(minPayout, 1000) * 2 } });
  const pr = await call('POST', '/astrologers/payouts', tP, { amount: minPayout, method: 'bank_transfer', note: 'Diwali' });
  const wd = await txns.findOne({ user_id: P, transaction_type: 'withdrawal', status: 'pending' });
  ok('pandit payout to the chosen bank, with note', pr.s === 200 && wd?.payment_method === 'bank_transfer' && wd.notes === 'Diwali' && wd.user_type === 'pandit', pr);

  const list = await call('GET', '/finance/payouts?view=requested', null, undefined, H);
  ok('Payouts page lists the request', list.s === 200 && list.j.data.rows.some(r => r.user_id === P && r.request?.amount === minPayout), list.j?.data?.rows?.length);

  const hold = await call('PATCH', `/finance/transactions/${wd._id}`, null, { status: 'pending', admin_action: 'hold', admin_notes: 'Checking bank' }, H);
  ok('hold keeps it pending', hold.s === 200 && (await txns.findOne({ _id: wd._id })).on_hold === true && (await txns.findOne({ _id: wd._id })).status === 'pending', hold);
  await users.updateOne({ user_id: P }, { $set: { wallet_balance: minPayout - 1 } });
  const low = await call('PATCH', `/finance/transactions/${wd._id}`, null, { status: 'completed', admin_action: 'approve', admin_notes: 'x' }, H);
  ok('approve refused when balance dropped below payout', low.s === 400 && (await txns.findOne({ _id: wd._id })).status === 'pending', low);
  const rj = await call('PATCH', `/finance/transactions/${wd._id}`, null, { status: 'failed', admin_action: 'reject', admin_notes: 'Bank details mismatch' }, H);
  const pAfter = await users.findOne({ user_id: P });
  ok('reject with reason releases the money', rj.s === 200 && pAfter.reserved_balance === 0 && (await txns.findOne({ _id: wd._id })).on_hold === undefined, [rj, pAfter.reserved_balance]);

  // --- admin edits: UPI and own rate are checked
  const bad = await call('PUT', `/users/${pAfter._id}`, null, { full_name: 'Earn Pandit', user_type: 'pandit', upi_id: 'not-a-upi' }, H);
  ok('bad UPI ID refused', bad.s === 400, bad);
} finally {
  await cleanup();
  await c.close();
}
