// Live end-to-end check of the pandit, astrologer-plan, seller and customer flows against the running server
// (127.0.0.1:4001). Creates its own test_ users/data and removes them, restoring ID counters afterwards.
// Run from admin/: node scripts/test-e2e-roles.mjs
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });
const { MongoClient } = mongodb;

const API = 'http://127.0.0.1:4001/api';
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
// Admin writes need the CSRF double-submit pair (header + cookie), like the admin panel sends.
let csrf = null;
const getCsrf = async () => {
  if (csrf) return csrf;
  const r = await fetch(API + '/csrf');
  const token = (await r.json()).csrfToken;
  csrf = { token, cookie: `csrf-token=${encodeURIComponent(token)}` };
  return csrf;
};
const call = async (method, path, token, body) => {
  const x = method !== 'GET' ? await getCsrf() : null;
  const r = await fetch(API + path, { method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }), ...(x && { 'x-csrf-token': x.token, Cookie: x.cookie }) }, body: body && JSON.stringify(body) });
  let j; try { j = await r.json(); } catch { j = null; }
  return { s: r.status, j };
};
let fails = 0;
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '').slice(0, 400)); if (!cond) { fails++; process.exitCode = 1; } };

(async () => {
  const c = await MongoClient.connect(process.env.MONGODB_URL || 'mongodb://127.0.0.1:27017');
  const db = c.db(process.env.DB_NAME || 'astromateDB');
  const users = db.collection('users'), bookings = db.collection('bookings'), products = db.collection('products'), orders = db.collection('orders');
  const ADM = 'test_e2e_admin', CUST = 'test_e2e_cust', PAN = 'test_e2e_pandit', AST = 'test_e2e_astro', MER = 'test_e2e_seller';
  const IDS = [ADM, CUST, PAN, AST, MER];
  const counterIds = ['display_id_PND', 'display_id_AST', 'display_id_MRC', 'display_id_USR', 'display_id_ADM', 'display_id_ORD', 'booking_id'];
  const savedCounters = await db.collection('counters').find({ _id: { $in: counterIds } }).toArray();
  const cleanup = async () => {
    await bookings.deleteMany({ customer_id: CUST });
    const ps = await products.find({ seller_id: MER }).project({ product_id: 1 }).toArray();
    await products.deleteMany({ seller_id: MER });
    await orders.deleteMany({ user_id: CUST });
    await db.collection('cart_items').deleteMany({ user_id: CUST });
    await db.collection('transactions').deleteMany({ $or: [{ user_id: { $in: IDS } }, { earner_user_id: { $in: IDS } }] }); // commission rows name the earner
    await db.collection('notifications').deleteMany({ $or: [{ user_id: { $in: IDS } }, { userId: { $in: IDS } }] }).catch(() => {});
    await db.collection('audit_logs').deleteMany({ $or: [{ user_id: { $in: IDS } }, { target_user_id: { $in: IDS } }] }).catch(() => {});
    await users.deleteMany({ user_id: { $in: IDS } });
    return ps.length;
  };
  const restoreCounters = async () => {
    const col = db.collection('counters');
    for (const id of counterIds) {
      const prev = savedCounters.find(x => x._id === id);
      if (prev) await col.replaceOne({ _id: id }, prev); else await col.deleteOne({ _id: id });
    }
  };
  await cleanup();

  const now = new Date();
  const bank = { account_holder_name: 'Test', account_number: '000111222', bank_name: 'Test Bank', ifsc_code: 'TEST0000001' };
  const addrFields = { address: '1 Test Road', city: 'Varanasi', state: 'Uttar Pradesh', country: 'India', zip: '221001' };
  await users.insertMany([
    { user_id: ADM, user_type: 'administrator', full_name: 'E2E Admin', email_address: 'e2e.admin@test.local', account_status: 'active', created_at: now },
    { user_id: CUST, user_type: 'customer', full_name: 'E2E Customer', email_address: 'e2e.cust@test.local', phone_number: '9000000101', account_status: 'active', verification_status: 'verified', wallet_balance: 20000, created_at: now },
    { user_id: PAN, user_type: 'pandit', full_name: 'Pandit Test Sharma', email_address: 'e2e.pandit@test.local', phone_number: '9000000102', gender: 'male', account_status: 'pending_verification', verification_status: 'pending', profile_submitted_at: now, bio: 'Test pandit who performs Ganesh puja and Satyanarayan katha at home.', email_verified: true, skills: ['Ganesh Puja'], languages: ['Hindi'], experience_years: 5, bank_details: bank, pan_card_id: 'media_test_pan', ...addrFields, created_at: now },
    { user_id: AST, user_type: 'astrologer', full_name: 'Astro Test Verma', email_address: 'e2e.astro@test.local', phone_number: '9000000103', account_status: 'active', verification_status: 'verified', skills: ['Vedic', 'Tarot'], languages: ['Hindi'], call_rate: 20, chat_rate: 20, video_rate: 20, created_at: now },
    { user_id: MER, user_type: 'merch', full_name: 'Seller Test', business_name: 'Test Rudraksha Store', email_address: 'e2e.seller@test.local', phone_number: '9000000104', account_status: 'active', verification_status: 'verified', bank_details: bank, pan_card_id: 'media_test_pan', ...addrFields, created_at: now },
  ]);
  const tA = tok(ADM, 'administrator'), tC = tok(CUST, 'customer'), tP = tok(PAN, 'pandit'), tS = tok(AST, 'astrologer'), tM = tok(MER, 'merch');
  const bal = async () => (await users.findOne({ user_id: CUST })).wallet_balance;

  try {
    // ---------- Pandit: review → approve → identity ----------
    const pandit = await users.findOne({ user_id: PAN });
    const review = await call('GET', '/users?type=pandit&verificationStatus=review&limit=50', tA);
    ok('pandit appears in admin "awaiting approval"', review.s === 200 && review.j.data.users.some(u => u.user_id === PAN), review);
    ok('unapproved pandit cannot use pandit API', (await call('GET', '/pandit/bookings', tP)).s >= 400);
    const approve = {
      full_name: pandit.full_name, email_address: pandit.email_address, user_type: 'pandit', phone_number: pandit.phone_number, gender: 'male',
      ...addrFields, skills: ['Ganesh Puja'], languages: ['Hindi'], bio: 'Test pandit who performs Ganesh puja and Satyanarayan katha at home.', email_verified: true, experience_years: 5,
      account_status: 'pending_verification', verification_status: 'verified', bank_details: bank,
    };
    const ap = await call('PUT', `/users/${pandit._id}`, tA, approve);
    const pAfter = await users.findOne({ user_id: PAN });
    ok('admin approves pandit → verified + active', ap.s === 200 && pAfter.verification_status === 'verified' && pAfter.account_status === 'active', { s: ap.s, j: ap.j });
    ok('pandit has PND id + username', /^PND\d{3,}$/.test(pAfter.display_id || '') && !!pAfter.username, [pAfter.display_id, pAfter.username]);

    // ---------- Customer books a puja, admin assigns, pandit completes ----------
    const puja = await db.collection('site_pooja_services').findOne({ status: 'active' });
    const when = new Date(Date.now() + 2 * 86400000).toISOString();
    const b0 = await bal();
    const bk = await call('POST', '/bookings', tC, { booking_type: 'puja', service_id: puja.id, scheduled_at: when, address: '1 Test Road, Varanasi', notes: 'e2e', pay_now: true });
    const B = bk.j?.data?.booking_id;
    ok('customer books + pays a puja from wallet', bk.s === 201 && /^BK\d+/.test(B || '') && bk.j.data.payment_status === 'paid', bk);
    ok('wallet debited by the puja price', b0 - (await bal()) === Number(puja.price), [b0, await bal(), puja.price]);
    const assignees = await call('GET', `/admin/bookings/${B}?assignees=1`, tA);
    ok('approved pandit offered for assignment', assignees.s === 200 && JSON.stringify(assignees.j).includes(PAN), assignees);
    const as1 = await call('PATCH', `/admin/bookings/${B}`, tA, { action: 'assign', assignee_id: PAN });
    ok('admin assigns pandit', as1.s === 200, as1);
    const pl = await call('GET', '/pandit/bookings', tP);
    ok('pandit sees the assigned booking', pl.s === 200 && JSON.stringify(pl.j).includes(B), pl);
    const phoneOf = j => j.data.bookings.find(x => x.booking_id === B)?.customer_phone;
    ok('customer phone hidden until the pandit accepts', !phoneOf(pl.j), phoneOf(pl.j));
    await bookings.updateOne({ booking_id: B }, { $set: { assigned_at: new Date(Date.now() - 16 * 60000) } }); // unanswered for 16 min
    await fetch(API + '/internal/booking-sweep', { method: 'POST', headers: { authorization: `Bearer ${jwt.sign({ purpose: 'booking-sweep' }, process.env.JWT_SECRET, { expiresIn: 60 })}` } });
    ok('unanswered booking: reminders sent and team escalated (3 nudges)', (await bookings.findOne({ booking_id: B })).accept_nudges === 3);
    ok('pandit accepts', (await call('PATCH', `/pandit/bookings/${B}`, tP, { action: 'accept' })).s === 200);
    const custPhone = (await users.findOne({ user_id: CUST }))?.phone_number;
    ok('customer phone shown after accepting', !custPhone || phoneOf((await call('GET', '/pandit/bookings', tP)).j) === String(custPhone));
    // ---- late: 16 min past the time and not started → the sweep flags it; customer can call + report
    const sweep = () => fetch(API + '/internal/booking-sweep', { method: 'POST', headers: { authorization: `Bearer ${jwt.sign({ purpose: 'booking-sweep' }, process.env.JWT_SECRET, { expiresIn: 60 })}` } }).then(r => r.status);
    const custView = async (id) => (await call('GET', '/bookings', tC)).j.data.bookings.find(b => b.booking_id === id);
    ok('customer cannot report before it is late', (await call('POST', `/bookings/${B}/report`, tC, { reason: 'late' })).s === 409);
    await bookings.updateOne({ booking_id: B }, { $set: { scheduled_at: new Date(Date.now() - 16 * 60000) } });
    ok('booking sweep runs', await sweep() === 200);
    const late = await bookings.findOne({ booking_id: B });
    ok('sweep flags the booking late after 15 min', !!late.late_at && late.start_nudges === 4, { late_at: late.late_at, n: late.start_nudges });
    const lv = await custView(B);
    ok('customer sees Report + the pandit\'s number once late', lv?.can_report === true && lv?.expert_phone === '9000000102', lv);
    ok('customer reports a late pandit', (await call('POST', `/bookings/${B}/report`, tC, { reason: 'late', message: 'e2e: not here yet' })).s === 200);
    ok('a second report is refused while one is open', (await call('POST', `/bookings/${B}/report`, tC, { reason: 'other' })).s === 409);
    ok('pandit taps Start', (await call('PATCH', `/pandit/bookings/${B}`, tP, { action: 'start' })).s === 200);
    ok('Start twice is refused', (await call('PATCH', `/pandit/bookings/${B}`, tP, { action: 'start' })).s === 409);
    ok('started booking no longer offers Report', (await custView(B))?.can_report === false);
    ok('admin dismisses the report', (await call('PATCH', `/admin/bookings/${B}`, tA, { action: 'dismiss_issue' })).s === 200 && (await bookings.findOne({ booking_id: B })).issue?.status === 'dismissed');
    await bookings.updateOne({ booking_id: B }, { $set: { scheduled_at: new Date(Date.now() - 3600000) } }); // pretend the puja time has passed
    ok('pandit marks completed', (await call('PATCH', `/pandit/bookings/${B}`, tP, { action: 'complete' })).s === 200);
    const mine = await call('GET', '/bookings', tC);
    ok('customer sees it completed', mine.s === 200 && mine.j.data.bookings.find(b => b.booking_id === B)?.status === 'completed', mine);
    const ps = await call('GET', '/pandit/summary', tP);
    ok('pandit summary counts the earning', ps.s === 200 && JSON.stringify(ps.j).includes('earnings'), ps);

    // ---------- Customer books a Mool Yojana plan, astrologer accepts ----------
    const plan = await db.collection('site_mool_yojana').findOne({ status: 'active' });
    const pb = await call('POST', '/bookings', tC, { booking_type: 'consultation', service_id: plan.id, scheduled_at: when, notes: 'career question', pay_now: true });
    const PB = pb.j?.data?.booking_id;
    ok('customer books + pays a price plan', pb.s === 201 && pb.j.data.payment_status === 'paid' && Number(pb.j.data.amount) === Number(plan.price), pb);
    ok('admin assigns astrologer to the plan', (await call('PATCH', `/admin/bookings/${PB}`, tA, { action: 'assign', assignee_id: AST })).s === 200);
    ok('pandit cannot be assigned a consultation', (await call('PATCH', `/admin/bookings/${PB}`, tA, { action: 'assign', assignee_id: PAN })).s >= 400);
    const al = await call('GET', '/astrologer/bookings', tS);
    ok('astrologer sees the plan booking', al.s === 200 && JSON.stringify(al.j).includes(PB), al);
    ok('astrologer accepts', (await call('PATCH', `/astrologer/bookings/${PB}`, tS, { action: 'accept' })).s === 200);
    // ---- no-show: astrologer never starts → customer reports → admin confirms → cancelled + refunded
    await bookings.updateOne({ booking_id: PB }, { $set: { scheduled_at: new Date(Date.now() - 16 * 60000) } });
    await sweep();
    ok('customer reports the astrologer as a no-show', (await call('POST', `/bookings/${PB}/report`, tC, { reason: 'no_show' })).s === 200);
    const b2 = await bal();
    ok('admin confirms the no-show (cancel)', (await call('PATCH', `/admin/bookings/${PB}`, tA, { action: 'cancel', reason: 'No-show confirmed (e2e)' })).s === 200);
    const pbAfter = await bookings.findOne({ booking_id: PB });
    ok('no-show refunded to the wallet and report closed', pbAfter.payment_status === 'refunded' && pbAfter.issue?.status === 'refunded' && (await bal()) - b2 === Number(pbAfter.amount), { pay: pbAfter.payment_status, issue: pbAfter.issue?.status, diff: (await bal()) - b2 });
    // booking alerts land in each person's in-app Notifications list (push goes out alongside)
    await new Promise(r => setTimeout(r, 2000));
    const alerts = async (uid, bid) => (await db.collection('notifications').find({ user_id: uid, type: 'booking_update', 'data.booking_id': bid }).toArray()).map(n => n.title);
    const cB = await alerts(CUST, B), pB = await alerts(PAN, B), cPB = await alerts(CUST, PB), sPB = await alerts(AST, PB);
    ok('customer alerted: puja booked, assigned, confirmed, completed', ['booking received', 'assigned', 'confirmed', 'completed'].every(w => cB.some(t => t.toLowerCase().includes(w))), cB);
    ok('pandit alerted about the new puja booking', pB.some(t => /new puja booking/i.test(t)), pB);
    ok('astrologer alerted about the plan booking', sPB.some(t => /new consultation booking/i.test(t)), sPB);
    ok('customer alerted the plan was confirmed', cPB.some(t => /confirmed/i.test(t)), cPB);

    // ---------- Seller: product approval → customer buys → seller fulfils ----------
    const cat = (await products.findOne({ is_active: true, category: { $exists: true } }))?.category || 'Jewelry';
    const np = await call('POST', '/seller/products', tM, { name: 'E2E Rudraksha Mala', price: 499, category: cat, stock_quantity: 5, description: 'Test product', image_url: 'https://api.astromate.online/uploads/seed/product-68070987.jpg' });
    const PID = np.j?.data?.product?.product_id;
    ok('seller adds product → pending', np.s === 201 && np.j.data.product.approval_status === 'pending', np);
    const shop1 = await call('GET', '/products?limit=200');
    ok('pending product hidden from shop', shop1.s === 200 && !JSON.stringify(shop1.j).includes(PID), shop1.s);
    ok('customer cannot order a pending product', (await call('POST', '/orders', tC, { items: [{ product_id: PID, quantity: 1 }], shipping_address: { full_name: 'E2E Customer', phone_number: '9000000101', address_line_1: '1 Test Road', city: 'Varanasi', state: 'UP', pincode: '221001' }, payment_method: 'wallet' })).s >= 400);
    const PDB = (await products.findOne({ product_id: PID }))?._id;
    const apr = await call('PATCH', `/admin/products/${PDB}`, tA, { action: 'approve' });
    ok('admin approves product', apr.s === 200, apr);
    const shop2 = await call('GET', '/products?limit=200');
    ok('approved product visible in shop', JSON.stringify(shop2.j).includes(PID));
    const b1 = await bal();
    const ord = await call('POST', '/orders', tC, { items: [{ product_id: PID, quantity: 2 }], shipping_address: { full_name: 'E2E Customer', phone_number: '9000000101', address_line_1: '1 Test Road', city: 'Varanasi', state: 'UP', pincode: '221001' }, payment_method: 'wallet' });
    const order = ord.j?.order || ord.j?.data?.order || ord.j?.data;
    ok('customer buys seller product with wallet → ORD number', ord.s < 300 && /^ORD\d+$/.test(order?.order_number || ''), ord);
    ok('wallet debited for the order', Math.abs(b1 - (await bal()) - Number(order?.total_amount)) < 0.01, [b1, await bal(), order?.total_amount]);
    const dbOrder = await orders.findOne({ order_number: order?.order_number });
    ok('order item tagged with seller', dbOrder?.items?.[0]?.seller_id === MER, dbOrder?.items?.[0]);
    await new Promise(r => setTimeout(r, 1500));
    const note = await db.collection('notifications').findOne({ $or: [{ user_id: MER }, { userId: MER }], type: 'seller_new_order' });
    ok('seller got a new-order notification', !!note, note);
    const so = await call('GET', '/seller/orders', tM);
    ok('seller sees the order', so.s === 200 && JSON.stringify(so.j).includes(order?.order_number), so);
    const oid = String(dbOrder?._id);
    ok('seller marks packed', (await call('PATCH', `/seller/orders/${oid}`, tM, { status: 'packed' })).s === 200);
    ok('shipping without tracking refused', (await call('PATCH', `/seller/orders/${oid}`, tM, { status: 'shipped' })).s === 400);
    ok('seller ships with tracking', (await call('PATCH', `/seller/orders/${oid}`, tM, { status: 'shipped', tracking_number: 'TRK123', courier: 'India Post' })).s === 200);
    ok('seller marks delivered', (await call('PATCH', `/seller/orders/${oid}`, tM, { status: 'delivered' })).s === 200);
    ok('order delivered for the customer', (await orders.findOne({ _id: dbOrder._id })).status === 'delivered');
    await new Promise(r => setTimeout(r, 2000));
    const oT = (await db.collection('notifications').find({ user_id: CUST, type: 'order_update' }).toArray()).map(n => n.title);
    ok('customer alerted: order confirmed, shipped, delivered', ['confirmed', 'shipped', 'delivered'].every(w => oT.some(t => t.includes(w))), oT);
    ok('seller alerted the product was approved', !!(await db.collection('notifications').findOne({ user_id: MER, type: 'product_reviewed' })));
    const sum = await call('GET', '/seller/summary', tM);
    ok('seller summary shows the delivered sale', sum.s === 200 && Number(sum.j.data.revenue.delivered_total) === 998, sum);
    ok('other roles cannot use seller API', (await call('GET', '/seller/orders', tC)).s === 403);
  } catch (e) {
    ok('script error', false, String(e && e.stack || e));
  } finally {
    const removed = await cleanup();
    await restoreCounters();
    console.log(`cleanup done (removed ${removed} test product), counters restored; ${fails} failure(s)`);
    await c.close();
  }
})();
