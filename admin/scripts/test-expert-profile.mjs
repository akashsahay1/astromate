// Astrologers / Pandits pages: period banner + row stats (api/admin/experts/stats), the full-screen
// profile (api/admin/experts/[id]/profile) and login recording. Creates and removes its own data.
// Run from admin/ with the server on :4001: node scripts/test-expert-profile.mjs
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
import bcrypt from 'bcryptjs';
dotenv.config({ path: '.env' });

const API = 'http://127.0.0.1:4001/api';
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const call = async (method, path, token, body) => {
  const r = await fetch(API + path, { method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) }, body: body === undefined ? undefined : JSON.stringify(body) });
  let j; try { j = await r.json(); } catch { j = null; }
  return { s: r.status, j };
};
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra)); if (!cond) process.exitCode = 1; };

const c = await mongodb.MongoClient.connect(process.env.MONGODB_URL || 'mongodb://127.0.0.1:27017');
const db = c.db(process.env.DB_NAME || 'astromateDB');
const [users, txns, bookings, logins] = ['users', 'transactions', 'bookings', 'login_history'].map(n => db.collection(n));
const P = 'test_prof_pandit', C = 'test_prof_cust', ADM = 'test_prof_admin', CUST = 'test_prof_c2', MU = 'test_prof_mgr_users', MP = 'test_prof_mgr_pandits';
const IDS = [P, C, ADM, CUST, MU, MP];
const EMAIL = 'test.prof.cust@example.com', PW = 'Test@12345';
const cleanup = async () => {
  await users.deleteMany({ user_id: { $in: IDS } });
  await txns.deleteMany({ user_id: { $in: IDS } });
  await bookings.deleteMany({ booking_id: { $in: ['BK99921', 'BK99922'] } });
  await logins.deleteMany({ user_id: { $in: IDS } });
};

await cleanup();
const now = new Date();
const { insertedIds } = await users.insertMany([
  { user_id: P, display_id: 'PAN9921', user_type: 'pandit', full_name: 'Prof Pandit', account_status: 'active', verification_status: 'verified', rating: 4.5, total_reviews: 2, wallet_balance: 900, created_at: now },
  { user_id: ADM, user_type: 'administrator', full_name: 'Prof Admin', account_status: 'active', created_at: now },
  { user_id: MU, user_type: 'manager', full_name: 'Prof Mgr Users', account_status: 'active', manager_access: ['Users'], created_at: now },
  { user_id: MP, user_type: 'manager', full_name: 'Prof Mgr Pandits', account_status: 'active', manager_access: ['Pandits'], created_at: now },
  { user_id: CUST, user_type: 'customer', full_name: 'Prof Login', email_address: EMAIL, password: await bcrypt.hash(PW, 10), account_status: 'active', email_verified: true, created_at: now },
]);
await bookings.insertMany([
  { booking_id: 'BK99921', booking_type: 'puja', service_name: 'Test Puja', customer_id: C, customer_name: 'Prof Cust', scheduled_at: now, amount: 1000, payment_status: 'paid', status: 'completed', assigned_to: P, assigned_type: 'pandit', earning: { gross: 1000, fee: 100, net: 900, at: now }, created_at: now, updated_at: now, status_history: [] },
  { booking_id: 'BK99922', booking_type: 'mantra', service_name: 'Test Jaap', customer_id: C, customer_name: 'Prof Cust', scheduled_at: now, amount: 2000, payment_status: 'paid', status: 'assigned', assigned_to: P, assigned_type: 'pandit', created_at: now, updated_at: now, status_history: [] },
]);
await txns.insertMany([
  { transaction_id: 'txn_prof_1', user_id: P, user_type: 'pandit', transaction_type: 'credit', amount: 900, earning_key: 'booking:BK99921', status: 'completed', created_at: now },
  { transaction_id: 'txn_prof_2', user_id: P, user_type: 'pandit', transaction_type: 'withdrawal', amount: 500, status: 'pending', payment_method: 'upi', created_at: now },
]);
const admin = tok(ADM, 'administrator');

try {
  // Banner + rows
  const st = await call('GET', `/admin/experts/stats?role=pandit&period=Today&ids=${P}`, admin);
  const b = Object.fromEntries((st.j?.banner || []).map(x => [x.label, x]));
  ok('stats: 200', st.s === 200, st);
  ok('banner revenue counts both paid bookings today', b['Total Revenue']?.value >= 3000, b);
  ok('banner sessions >= 2', b['Active Sessions']?.value >= 2, b);
  ok('banner pending payouts include the request', b['Pending Payouts']?.value >= 500, b);
  const r = st.j?.rows?.[P];
  ok('row: 1 completed puja, ₹900 earned, ₹500 pending, rating 4.5', r?.jobs === 1 && r?.earned === 900 && r?.pending === 500 && r?.rating === 4.5, r);
  ok('stats: customers get 401/403', [401, 403].includes((await call('GET', '/admin/experts/stats?role=pandit', tok(CUST, 'customer'))).s));

  // Profile
  const pr = await call('GET', `/admin/experts/${insertedIds[0]}/profile`, admin);
  ok('profile: 200', pr.s === 200, pr);
  ok('profile kpis', pr.j?.kpis?.jobs === 1 && pr.j?.kpis?.earned === 900 && pr.j?.kpis?.balance === 900 && pr.j?.kpis?.requested === 500, pr.j?.kpis);
  ok('profile work lists both bookings', pr.j?.work?.length === 2, pr.j?.work);
  ok('profile payouts list the request', pr.j?.payouts?.[0]?.amount === 500 && pr.j.payouts[0].status === 'pending', pr.j?.payouts);
  ok('profile: customer id gives 404', (await call('GET', `/admin/experts/${insertedIds[2]}/profile`, admin)).s === 404);

  // Managers see only the roles they were given
  ok('manager with Users only: pandit stats refused', (await call('GET', `/admin/experts/stats?role=pandit`, tok(MU, 'manager'))).s === 403);
  ok('manager with Users only: pandit profile refused', (await call('GET', `/admin/experts/${insertedIds[0]}/profile`, tok(MU, 'manager'))).s === 403);
  ok('manager with Pandits: stats + profile allowed', (await call('GET', `/admin/experts/stats?role=pandit`, tok(MP, 'manager'))).s === 200
    && (await call('GET', `/admin/experts/${insertedIds[0]}/profile`, tok(MP, 'manager'))).s === 200);
  ok('manager with Pandits: astrologer stats refused', (await call('GET', `/admin/experts/stats?role=astrologer`, tok(MP, 'manager'))).s === 403);

  // Managers page banner: admins only
  const ms = await call('GET', '/admin/managers/stats?period=This%20Month', admin);
  ok('managers banner: 4 stats incl. both test managers', ms.s === 200 && ms.j.banner.length === 4 && ms.j.banner[0].value >= 2, ms);
  ok('managers banner: refused to managers', (await call('GET', '/admin/managers/stats', tok(MP, 'manager'))).s === 403);

  // Login recording
  const bad = await call('POST', '/auth/login', null, { identifier: EMAIL, password: 'wrong-pass-1' });
  const good = await call('POST', '/auth/login', null, { identifier: EMAIL, password: PW });
  ok('login works', good.s === 200 && good.j?.success, { bad: bad.s, good: good.s, j: good.j?.message });
  const rows = await logins.find({ user_id: CUST }).sort({ at: 1 }).toArray();
  ok('wrong password and sign-in both recorded', rows.length === 2 && rows[0].ok === false && rows[1].ok === true && rows[1].method === 'email', rows);
} finally {
  await cleanup(); await c.close();
}
