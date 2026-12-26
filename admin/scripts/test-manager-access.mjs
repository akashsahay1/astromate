// Managers see and reach only the pages assigned to them. Runs against the local server (127.0.0.1:PORT) and its
// database with throwaway test_mgr_* accounts, removed afterwards. Run from admin/: node scripts/test-manager-access.mjs
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });

const HOST = `http://127.0.0.1:${process.env.PORT || 4001}`;
const tok = (userId, user_type) => jwt.sign({ userId, user_type, full_name: 'Test Admin' }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const { csrfToken } = await (await fetch(HOST + '/api/csrf')).json();
const req = async (method, path, token, body, bearer) => {
  const r = await fetch(HOST + path, {
    method, redirect: 'manual',
    headers: { 'Content-Type': 'application/json', 'x-csrf-token': csrfToken, Cookie: `auth-token=${token}; csrf-token=${encodeURIComponent(csrfToken)}`, ...(bearer && { Authorization: `Bearer ${bearer}` }) },
    body: body && JSON.stringify(body),
  });
  return { s: r.status, to: r.headers.get('location') || '', j: await r.json().catch(() => null) };
};
let fails = 0;
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '').slice(0, 300)); if (!cond) { fails++; process.exitCode = 1; } };

const c = await mongodb.MongoClient.connect(process.env.MONGODB_URL || 'mongodb://127.0.0.1:27017');
const db = c.db(process.env.DB_NAME || 'astromateDB'), users = db.collection('users');
const base = { account_status: 'active', created_at: new Date() };
const ids = { admin: 'test_mgr_admin', all: 'test_mgr_all', shop: 'test_mgr_shop', none: 'test_mgr_none', astro: 'test_mgr_astro', cust: 'test_mgr_cust' };
const counter = await db.collection('counters').findOne({ _id: 'display_id_MGR' });
const cleanup = () => users.deleteMany({ user_id: { $in: Object.values(ids) } });
const ALL = ['Astrologers', 'Pandits', 'Bookings', 'Users', 'Subscription', 'Merchandise', 'Blog', 'PujaServices', 'VedMantra', 'Messages', 'Money', 'Homepage', 'Notifications', 'Reports', 'HelpCenter'];
await cleanup();
try {
  await users.insertMany([
    { ...base, user_id: ids.admin, user_type: 'administrator', full_name: 'Test Admin', email_address: 'test_mgr_admin@astromate.invalid' },
    { ...base, user_id: ids.all, user_type: 'manager', full_name: 'Test All', email_address: 'test_mgr_all@astromate.invalid', manager_access: ALL },
    { ...base, user_id: ids.shop, user_type: 'manager', full_name: 'Test Shop', email_address: 'test_mgr_shop@astromate.invalid', manager_access: ['Merchandise', 'Blog'] },
    { ...base, user_id: ids.none, user_type: 'manager', full_name: 'Test None', email_address: 'test_mgr_none@astromate.invalid' },
    { ...base, user_id: ids.astro, user_type: 'astrologer', full_name: 'Test Astro', email_address: 'test_mgr_astro@astromate.invalid', is_online: false },
    { ...base, user_id: ids.cust, user_type: 'customer', full_name: 'Test Cust', email_address: 'test_mgr_cust@astromate.invalid' },
  ]);
  const oid = Object.fromEntries((await users.find({ user_id: { $in: Object.values(ids) } }).toArray()).map(u => [u.user_id, String(u._id)]));
  const T = { admin: tok(ids.admin, 'administrator'), all: tok(ids.all, 'manager'), shop: tok(ids.shop, 'manager'), none: tok(ids.none, 'manager'), cust: tok(ids.cust, 'customer') };
  let r;

  // Every assigned page opens AND its data loads
  const PAGES = [
    ['/accounts/astrologers', '/api/users?type=astrologer&limit=1'], ['/accounts/rate-requests', '/api/admin/rate-requests'], ['/pandits', '/api/users?type=pandit&limit=1'],
    ['/bookings', '/api/admin/bookings'], ['/accounts/customers', '/api/users?type=customer&limit=1'], ['/content/mool-yojana', '/api/admin/site/mool_yojana'],
    ['/products', '/api/admin/products'], ['/products/categories', '/api/admin/products/categories'], ['/sellers', '/api/users?type=merch&limit=1'], ['/orders/pending', '/api/admin/orders'],
    ['/content/blog', '/api/admin/site/blog_posts'], ['/content/puja-services', '/api/admin/site/pooja_services'], ['/content/ved-mantra', '/api/admin/site/mantra_services'],
    ['/sessions/chat', '/api/sessions?limit=1'], ['/finance/transactions', '/api/finance/transactions'], ['/finance/wallets', '/api/finance/wallets'], ['/finance/commissions', '/api/finance/commissions'],
    ['/content/home-banners', '/api/admin/home-banners'], ['/content/home-steps', '/api/admin/site/homepage_steps'], ['/notifications/history', '/api/notifications/admin/history'],
    ['/reports', '/api/reports/summary'], ['/help', '/api/admin/support-tickets'],
  ];
  const SHOP = ['/products', '/sellers', '/orders', '/content/blog'];
  for (const [page, apiPath] of PAGES) {
    const p = await req('GET', page, T.all), a = await req('GET', apiPath, T.all);
    ok(`full manager opens ${page} with data`, p.s === 200 && a.s === 200, [p.s, p.to, a.s, a.j]);
    const mine = SHOP.some(x => page.startsWith(x));
    const p2 = await req('GET', page, T.shop), a2 = await req('GET', apiPath, T.shop);
    ok(`shop manager ${mine ? 'opens' : 'is refused'} ${page}`, mine ? p2.s === 200 && a2.s === 200 : p2.to.endsWith('/dashboard') && a2.s === 403, [p2.s, p2.to, a2.s]);
  }
  // Never for managers, whatever is ticked
  for (const page of ['/accounts/managers', '/accounts/admins', '/settings/general', '/maintenance/file-cleanup']) ok(`full manager is refused ${page}`, (await req('GET', page, T.all)).to.endsWith('/dashboard'));
  for (const a of ['/api/users?type=manager&limit=1', '/api/users?type=administrator&limit=1', '/api/users?limit=1', '/api/admin/settings/general', '/api/admin/users', '/api/dashboard/stats', '/api/admin/cleanup/orphaned-files'])
    ok(`full manager is refused ${a}`, (await req('GET', a, T.all)).s === 403);

  // Accounts are checked by type
  ok('shop manager cannot read an astrologer', (await req('GET', `/api/users/${oid[ids.astro]}`, T.shop)).s === 403);
  ok('full manager reads an astrologer', (await req('GET', `/api/users/${oid[ids.astro]}`, T.all)).s === 200);
  ok('full manager cannot read an administrator', (await req('GET', `/api/users/${oid[ids.admin]}`, T.all)).s === 403);
  r = await req('PUT', `/api/users/${oid[ids.admin]}`, T.all, { full_name: 'x', email_address: 'test_mgr_admin@astromate.invalid', user_type: 'customer', phone_number: '1', gender: 'male', password: 'hacked123' });
  ok("full manager cannot change an administrator's password", r.s === 403, r);
  r = await req('PUT', `/api/users/${oid[ids.cust]}`, T.all, { full_name: 'x', email_address: 'test_mgr_cust@astromate.invalid', user_type: 'administrator', phone_number: '1', gender: 'male' });
  ok('full manager cannot make someone an administrator', r.s === 403, r);
  r = await req('PUT', `/api/users/${oid[ids.all]}`, T.all, { full_name: 'x', email_address: 'test_mgr_all@astromate.invalid', user_type: 'manager', manager_access: ALL });
  ok('manager cannot change own access', r.s === 403, r);
  r = await req('PATCH', '/api/users/bulk-update', T.shop, { userIds: [oid[ids.astro]], updates: { account_status: 'banned' } });
  ok('shop manager cannot bulk-ban an astrologer', r.s === 403 && (await users.findOne({ user_id: ids.astro })).account_status === 'active', r);
  ok('shop manager cannot delete a customer', (await req('DELETE', `/api/users/${oid[ids.cust]}`, T.shop, { reason: 'test reason' })).s === 403);
  ok("another account's token does not get a manager past the check", (await req('GET', '/api/finance/wallets', T.shop, null, T.cust)).s === 403);

  // Nothing assigned
  r = await req('GET', '/api/auth/check', T.none);
  ok('manager without access gets an empty list', r.s === 200 && r.j.access?.length === 0, r);
  ok('...the dashboard still opens, nothing else', (await req('GET', '/dashboard', T.none)).s === 200 && (await req('GET', '/products', T.none)).to.endsWith('/dashboard'));

  // Administrator adds and removes pages
  const edit = access => req('PUT', `/api/users/${oid[ids.shop]}`, T.admin, { full_name: 'Test Shop', email_address: 'test_mgr_shop@astromate.invalid', user_type: 'manager', department: 'Sales', manager_access: access });
  ok('administrator must leave at least one page', (await edit([])).s === 400);
  r = await edit(['Bookings', 'NotAPage']);
  ok('administrator changes pages; unknown ones dropped', r.s === 200 && JSON.stringify(r.j.user.manager_access) === '["Bookings"]' && r.j.user.department === 'Sales', r);
  await new Promise(done => setTimeout(done, 16_000)); // middleware remembers an account for 15 s
  ok('the new page works', (await req('GET', '/api/admin/bookings', T.shop)).s === 200);
  ok('the removed page is closed', (await req('GET', '/api/admin/products', T.shop)).s === 403 && (await req('GET', '/products', T.shop)).to.endsWith('/dashboard'));

  // Suspend
  ok('administrator suspends', (await req('PATCH', '/api/users/bulk-update', T.admin, { userIds: [oid[ids.shop]], updates: { account_status: 'inactive' } })).s === 200);
  await new Promise(done => setTimeout(done, 16_000));
  ok('a suspended manager is signed out', (await req('GET', '/dashboard', T.shop)).to.includes('/login'));

  // Creating (only the refusals: a successful create sends real emails)
  const make = b => req('POST', '/api/users/create', T.admin, { user_type: 'manager', full_name: 'X', email_address: 'test_mgr_new@astromate.invalid', ...b });
  ok('create needs a page', (await make({ password: 'longenough1' })).s === 400);
  ok('create needs an 8-character password', (await make({ password: 'short', manager_access: ['Blog'] })).s === 400);
  ok('manager cannot create a manager', (await req('POST', '/api/users/create', T.all, { user_type: 'manager', full_name: 'X', email_address: 'test_mgr_new@astromate.invalid', password: 'longenough1', manager_access: ALL })).s === 403);
} finally {
  await cleanup();
  if (counter) await db.collection('counters').replaceOne({ _id: 'display_id_MGR' }, counter); else await db.collection('counters').deleteOne({ _id: 'display_id_MGR' });
  await c.close();
}
console.log(fails ? `${fails} FAILED` : 'all passed');
