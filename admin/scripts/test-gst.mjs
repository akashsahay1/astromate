// GST "Option A" (lib/gst.ts): GST is added on top when money comes in through Razorpay (wallet recharge, shop order by
// card/UPI) and never again on what the wallet pays for (calls, chats, video, bookings, wallet shop orders).
// Creates and removes its own data; hits Razorpay test mode for one recharge order.
// Run from admin/ with the local server on :4001 started with RAZORPAY_WEBHOOK_SECRET=whtest_secret: node scripts/test-gst.mjs
import crypto from 'crypto';
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });
if (!/127\.0\.0\.1|localhost/.test(process.env.MONGODB_URL)) { console.error('Local database only.'); process.exit(1); }

const API = 'http://127.0.0.1:4001/api', C = 'test_gst_cust', A = 'test_gst_astro', S = 'test_gst_seller', PID = 'product_test_gst', SV = 'test_gst_puja';
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const call = async (method, path, token, body, headers = {}) => {
  const r = await fetch(API + path, { method, headers: { 'Content-Type': 'application/json', ...headers, ...(token && { Authorization: `Bearer ${token}` }) }, body: typeof body === 'string' ? body : body && JSON.stringify(body) });
  return { s: r.status, j: await r.json().catch(() => null) };
};
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '').slice(0, 500)); if (!cond) process.exitCode = 1; };
const c = await mongodb.MongoClient.connect(process.env.MONGODB_URL), db = c.db(process.env.DB_NAME);
const col = n => db.collection(n), ids = { $in: [C, A, S] }, now = new Date();
const clean = () => Promise.all([
  col('users').deleteMany({ user_id: ids }), col('transactions').deleteMany({ $or: [{ user_id: ids }, { earner_user_id: ids }, { description: /test gst/i }] }),
  col('orders').deleteMany({ user_id: C }), col('bookings').deleteMany({ customer_id: C }), col('products').deleteMany({ product_id: PID }),
  col('site_pooja_services').deleteMany({ id: SV }), col('notifications').deleteMany({ user_id: ids }),
]);
const sessionIds = [];
const bal = async id => (await col('users').findOne({ user_id: id })).wallet_balance;
const r2 = n => Math.round(n * 100) / 100;
const hook = (orderId, paise) => {
  const ev = JSON.stringify({ event: 'payment.captured', payload: { payment: { entity: { id: `pay_${orderId}`, order_id: orderId, amount: paise } } } });
  return call('POST', '/payments/razorpay/webhook', null, ev, { 'x-razorpay-signature': crypto.createHmac('sha256', 'whtest_secret').update(ev).digest('hex') });
};
await clean();
try {
  const rate = (await call('GET', '/public/gst')).j?.rate;
  ok('public GST rate', typeof rate === 'number', rate);
  const on = n => r2(n * rate / 100);
  await col('users').insertMany([
    { user_id: C, user_type: 'customer', full_name: 'Gst Cust', account_status: 'active', wallet_balance: 0, created_at: now },
    { user_id: A, user_type: 'astrologer', full_name: 'Gst Astro', account_status: 'active', wallet_balance: 0, commission_percentage: { chat: 25, call: 25, video: 25 }, created_at: now },
    { user_id: S, user_type: 'merch', full_name: 'Gst Seller', business_name: 'Gst Shop', account_status: 'active', verification_status: 'verified', wallet_balance: 0, platform_fee_pct: 10, created_at: now },
  ]);
  await col('products').insertOne({ product_id: PID, name: 'Test gst product', price: 200, stock_quantity: 50, is_active: true, approval_status: 'approved', seller_id: S, created_at: now });
  await col('site_pooja_services').insertOne({ id: SV, name_en: 'Test gst puja', price: 500, status: 'active', created_at: now });
  const tC = tok(C, 'customer'), tS = tok(S, 'merch');

  // 1. Recharge: ₹1000 to the wallet, Razorpay charges ₹1000 + GST
  // These need working Razorpay test keys in Settings → General; without them they are skipped, not passed
  const ro = await call('POST', '/payments/razorpay/create-order', tC, { amount: 1000, purpose: 'wallet_recharge' });
  const noKeys = ro.j?.error === 'PAYMENT_ORDER_FAILED' || ro.j?.error === 'PAYMENT_SERVICE_UNAVAILABLE';
  if (noKeys) console.log('SKIP  Razorpay order checks: the Razorpay test keys here are missing or refused');
  else {
    ok(`recharge ₹1000: Razorpay order is ₹${1000 + on(1000)}`, ro.s === 200 && ro.j.data.amount === Math.round((1000 + on(1000)) * 100), ro);
    ok('recharge answer carries base / GST / total', ro.j?.data?.gst?.base_amount === 1000 && ro.j.data.gst.gst_amount === on(1000) && ro.j.data.gst.total_amount === 1000 + on(1000), ro.j?.data);
    const pend = await col('transactions').findOne({ razorpay_order_id: ro.j.data.id });
    ok('pending recharge saved with GST on top', pend?.amount === 1000 && pend.gst_mode === 'exclusive' && pend.gst_amount === on(1000) && pend.total_amount === 1000 + on(1000), pend);
  }
  // the same checks against a recharge the webhook settles (the real order above can't be paid in a script)
  await col('transactions').insertOne({ user_id: C, user_type: 'customer', transaction_type: 'credit', amount: 1000, base_amount: 1000, gst_rate: rate, gst_amount: on(1000), total_amount: 1000 + on(1000), gst_mode: 'exclusive', status: 'pending', payment_method: 'razorpay', razorpay_order_id: 'order_testgst1', purpose: 'wallet_recharge', created_at: now });
  await hook('order_testgst1', 100000);
  ok('paying only ₹1000 (no GST) is refused, wallet untouched', (await bal(C)) === 0 && (await col('transactions').findOne({ razorpay_order_id: 'order_testgst1' })).status === 'failed');
  await col('transactions').updateOne({ razorpay_order_id: 'order_testgst1' }, { $set: { status: 'pending' } });
  await hook('order_testgst1', Math.round((1000 + on(1000)) * 100));
  ok('paying ₹1000 + GST puts exactly ₹1000 in the wallet', (await bal(C)) === 1000, await bal(C));
  await col('users').updateOne({ user_id: C }, { $set: { wallet_balance: 10000 } });

  // 2. Spending the wallet adds no GST
  let spent = 0;
  for (const type of ['chat', 'voice_call', 'video_call']) {
    const { insertedId } = await col('sessions').insertOne({ user_id: C, astrologer_id: A, session_type: type, status: 'completed', rate_per_minute: 30, total_amount: 0, duration_minutes: 0, created_at: now });
    sessionIds.push(insertedId);
    const bill = (m, t) => call('PATCH', '/sessions', tC, { sessionId: String(insertedId), sessionType: type, durationMinutes: m, totalAmount: t });
    await bill(1, 30); const r = await bill(2, 60);
    spent += 60;
    const debit = await col('transactions').find({ session_id: String(insertedId), transaction_type: 'debit' }).toArray();
    ok(`${type}: 2 min at ₹30 = ₹60, no GST added (paid at recharge)`, r.s === 200 && debit.length === 1 && debit[0].amount === 60 && debit[0].gst_mode === 'wallet' && !debit[0].gst_amount, [r, debit]);
  }
  ok('astrologer earns 75% of ₹180 (GST is not theirs)', Math.abs((await bal(A)) - 135) < 0.011, await bal(A));
  const book = await call('POST', '/bookings', tC, { booking_type: 'puja', service_id: SV, scheduled_at: new Date(Date.now() + 864e5).toISOString(), pay_now: true });
  spent += 500;
  ok('₹500 puja from wallet: ₹500 charged, no GST added', book.s === 201 && book.j.data.amount === 500 && book.j.data.gst_mode === 'wallet' && !book.j.data.gst_amount, book);

  // 3. Shop
  const address = { full_name: 'G', phone_number: '9000000000', address_line_1: 'x', city: 'c', state: 's', pincode: '110001' };
  const order = (quantity, payment_method) => call('POST', '/orders', tC, { items: [{ product_id: PID, quantity }], shipping_address: address, payment_method });
  const w = await order(1, 'wallet'), ow = w.j?.order;
  spent += 250;
  ok('wallet order: ₹200 + ₹50 delivery = ₹250, no GST added', w.s === 201 && ow.total_amount === 250 && ow.tax_amount === 0 && ow.gst_mode === 'wallet', w);
  const k = await order(3, 'razorpay'), ok3 = k.j?.order;
  ok(`card/UPI order: ₹600 + ₹${on(600)} GST = ₹${600 + on(600)}`, k.s === 201 && ok3.base_amount === 600 && ok3.tax_amount === on(600) && ok3.total_amount === r2(600 + on(600)) && ok3.gst_mode === 'exclusive', k);
  if (!noKeys) {
    const cr = await call('POST', '/payments/razorpay/create-order', tC, { purpose: 'product_purchase', order_id: k.j.order_id, amount: 1 });
    ok('Razorpay is asked for the order total with GST', cr.s === 200 && cr.j.data.amount === Math.round(ok3.total_amount * 100), cr);
    await col('transactions').updateOne({ razorpay_order_id: cr.j?.data?.id }, { $set: { razorpay_order_id: 'order_testgst2' } });
  } else {
    // as create-order stores it
    await col('transactions').insertOne({ user_id: C, user_type: 'customer', transaction_type: 'debit', amount: ok3.total_amount, status: 'pending', payment_method: 'razorpay', razorpay_order_id: 'order_testgst2', purpose: 'product_purchase', order_id: k.j.order_id, gst_rate: rate, gst_amount: ok3.tax_amount, gst_mode: 'exclusive', base_amount: 600, total_amount: ok3.total_amount, created_at: now });
  }
  await col('orders').updateOne({ _id: new mongodb.ObjectId(k.j.order_id) }, { $set: { razorpay_order_id: 'order_testgst2' } });
  await hook('order_testgst2', 60000);
  ok('card order paid without its GST is refused', (await col('orders').findOne({ razorpay_order_id: 'order_testgst2' }))?.payment_status !== 'paid');
  await col('transactions').updateOne({ razorpay_order_id: 'order_testgst2' }, { $set: { status: 'pending' } });
  await hook('order_testgst2', Math.round(ok3.total_amount * 100));
  ok('card order paid', (await col('orders').findOne({ razorpay_order_id: 'order_testgst2' }))?.payment_status === 'paid');
  for (const status of ['shipped', 'delivered']) await call('PATCH', `/seller/orders/${k.j.order_id}`, tS, { status, tracking_number: 'T1' });
  ok('seller earns 90% of ₹600, the price before GST', Math.abs((await bal(S)) - 540) < 0.011, await bal(S));
  ok('wallet total adds up', (await bal(C)) === 10000 - spent, [await bal(C), spent]);

  // 4. What the app, website and history show
  const app = (await call('GET', '/users/wallet/transactions?limit=50', tC)).j?.data?.transactions ?? [];
  const recharge = app.find(t => t.gst_mode === 'exclusive');
  ok('app wallet: recharge line shows ₹1000 + GST = total', recharge && /₹1000\.00 \+ ₹[\d.]+ GST \(\d+%\) = ₹[\d.]+ paid$/.test(recharge.description), recharge);
  ok('app wallet: wallet payments say GST paid at recharge', app.filter(t => t.gst_mode === 'wallet').length === 5 && app.filter(t => t.gst_mode === 'wallet').every(t => /GST paid at recharge$/.test(t.description)), app);
  const web = (await call('GET', '/customers/wallet/transactions?limit=50', tC)).j?.data?.transactions ?? [];
  ok('website wallet: recharge has base, GST and total', web.some(t => t.gst_mode === 'exclusive' && t.base_amount === 1000 && t.total_amount === 1000 + on(1000)), web);
  const hist = (await call('GET', '/customers/consultations/history', tC)).j?.data?.consultations;
  ok('consultation history: GST paid at recharge', hist?.length === 3 && hist.every(h => h.gst_mode === 'wallet'), hist);
} finally {
  await clean();
  await col('sessions').deleteMany({ _id: { $in: sessionIds } });
  await col('transactions').deleteMany({ $or: [{ session_id: { $in: sessionIds.map(String) } }, { razorpay_order_id: /^order_testgst/ }] });
  await c.close();
}
