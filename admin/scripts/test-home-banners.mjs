// Home banners + expert username checks (run from admin/ against a running server: node scripts/test-home-banners.mjs).
// Admin CRUD/validation, which banner the app gets (scheduled > default, overlap = lowest sort, ended hidden, low balance),
// username availability, and registering an expert with a chosen username. Existing banners/settings are restored after.
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });
const { MongoClient } = mongodb;

const BASE = process.env.API_BASE || 'http://127.0.0.1:4001';
let fails = 0;
const ok = (n, c, x) => { console.log(`${c ? 'PASS' : 'FAIL'}  ${n}`, c ? '' : JSON.stringify(x ?? '').slice(0, 300)); if (!c) fails++; };
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const call = async (method, path, t, body) => { const r = await fetch(BASE + path, { method, headers: { 'Content-Type': 'application/json', ...(t && { Authorization: `Bearer ${t}` }) }, body: body && JSON.stringify(body) }); return { s: r.status, j: await r.json().catch(() => ({})), h: r.headers }; };
const DAY = 864e5, iso = (ms) => new Date(Date.now() + ms).toISOString();

(async () => {
  const c = await MongoClient.connect(process.env.MONGODB_URL || 'mongodb://127.0.0.1:27017');
  const db = c.db(process.env.DB_NAME || 'astromateDB');
  const users = db.collection('users'), banners = db.collection('home_banners'), settings = db.collection('app_settings');
  const ADM = 'test_bnr_admin', CUS = 'test_bnr_customer', AST = 'test_bnr_astro';
  const EMAILS = ['test.bnr.reg1@example.com', 'test.bnr.reg2@example.com'];
  const savedBanners = await banners.find({}).toArray();
  const savedSettings = await settings.findOne({ type: 'home_banner' });
  const cleanup = async () => { await users.deleteMany({ $or: [{ user_id: { $in: [ADM, CUS, AST] } }, { email_address: { $in: EMAILS } }] }); await db.collection('login_history').deleteMany({ user_id: { $nin: await users.distinct('user_id') } }); };
  await cleanup(); await banners.deleteMany({}); await settings.deleteMany({ type: 'home_banner' });
  await users.insertMany([
    { user_id: ADM, user_type: 'administrator', full_name: 'Banner Admin', account_status: 'active', created_at: new Date() },
    { user_id: CUS, user_type: 'customer', full_name: 'Banner Customer', account_status: 'active', wallet_balance: 50, created_at: new Date() },
    { user_id: AST, user_type: 'astrologer', full_name: 'Banner Astro', username: 'TestBnrTaken', username_lc: 'testbnrtaken', account_status: 'active', created_at: new Date() },
  ]);
  const tA = tok(ADM, 'administrator'), tC = tok(CUS, 'customer');
  const img = '/uploads/test/banner.jpg';
  const mk = (b) => call('POST', '/api/admin/home-banners', tA, { image_url: img, target: { type: 'screen', screen: 'free_kundli' }, ...b });
  const app = (t) => call('GET', '/api/app/home-banner', t);
  try {
    // --- auth + validation
    let r = await call('GET', '/api/admin/home-banners', tC);
    ok('customer cannot use the admin API', r.s === 401, r);
    r = await mk({ image_url: '' }); ok('image required', r.s === 400, r);
    r = await mk({ target: { type: 'screen', screen: 'nope' } }); ok('unknown screen refused', r.s === 400, r);
    r = await mk({ target: { type: 'screen', screen: 'product' } }); ok('product without id refused', r.s === 400, r);
    r = await mk({ target: { type: 'url', url: 'http://example.com' } }); ok('non-https link refused', r.s === 400, r);
    r = await mk({ target: undefined }); ok('target required', r.s === 400, r);
    r = await mk({ starts_at: iso(DAY), ends_at: iso(-DAY) }); ok('ends before starts refused', r.s === 400, r);

    r = await app(); ok('no banners: null', r.s === 200 && r.j.success && r.j.data.banner === null, r);
    ok('no-store cache header', /no-store/.test(r.h.get('cache-control') || ''), r.h.get('cache-control'));

    // --- CRUD + selection
    const D = (await mk({ name: 'Default', is_default: true, target: { type: 'screen', screen: 'call_list' } })).j.data;
    ok('create default', D?.id && D.is_default === true && D.sort === 1, D);
    r = await app(); ok('only default: kind default', r.j.data.banner?.id === D.id && r.j.data.banner.kind === 'default', r.j);
    ok('absolute image url', /^https?:\/\/[^/]+\/uploads\/test\/banner\.jpg$/.test(r.j.data.banner?.image_url || ''), r.j.data.banner);

    const A = (await mk({ name: 'Now A', starts_at: iso(-DAY), ends_at: iso(DAY), target: { type: 'screen', screen: 'puja', id: 'p1', label: 'Ganesh' } })).j.data;
    const E = (await mk({ name: 'Ended', starts_at: iso(-5 * DAY), ends_at: iso(-2 * DAY) })).j.data;
    const F = (await mk({ name: 'Future', starts_at: iso(2 * DAY), ends_at: iso(5 * DAY) })).j.data;
    r = await app(); ok('scheduled beats default', r.j.data.banner?.id === A.id && r.j.data.banner.kind === 'scheduled' && r.j.data.banner.target.id === 'p1', r.j);
    ok('ended and future not shown', ![E.id, F.id].includes(r.j.data.banner?.id));

    const B = (await mk({ name: 'Now B', starts_at: iso(-DAY), ends_at: null, target: { type: 'url', url: 'https://astromate.online/offer' } })).j.data;
    r = await app(); ok('overlap: lower sort (A) wins', r.j.data.banner?.id === A.id, r.j);
    r = await call('PATCH', '/api/admin/home-banners', tA, { ids: [B.id, A.id, D.id, E.id, F.id] });
    ok('reorder ok', r.s === 200, r);
    r = await app(); ok('after reorder B wins', r.j.data.banner?.id === B.id && r.j.data.banner.target.url === 'https://astromate.online/offer', r.j);
    r = await call('GET', '/api/admin/home-banners', tA);
    ok('list sorted by sort', r.j.data.map(x => x.id).join() === [B.id, A.id, D.id, E.id, F.id].join(), r.j.data.map(x => x.name));

    r = await call('PUT', `/api/admin/home-banners/${B.id}`, tA, { active: false }); ok('partial update (turn off)', r.s === 200 && r.j.data.active === false && r.j.data.name === 'Now B', r);
    r = await call('PUT', `/api/admin/home-banners/${A.id}`, tA, { ends_at: iso(-3 * DAY) }); ok('update validates merged dates', r.s === 400, r);
    r = await call('PUT', `/api/admin/home-banners/${A.id}`, tA, { starts_at: iso(-3 * DAY), ends_at: iso(-DAY) });
    r = await app(); ok('nothing current → default', r.j.data.banner?.id === D.id && r.j.data.banner.kind === 'default', r.j);

    await banners.updateOne({ id: D.id }, { $set: { is_default: false, active: false } });
    r = await app(); ok('no current, no default → most recently ended (A, not E)', r.j.data.banner?.id === A.id && r.j.data.banner.kind === 'last_ended', r.j);
    await banners.updateOne({ id: D.id }, { $set: { is_default: true, active: true } });

    const D2 = (await mk({ name: 'Default 2', is_default: true })).j.data;
    ok('new default clears the old one', (await banners.findOne({ id: D.id })).is_default === false && D2.is_default === true);
    r = await call('PUT', `/api/admin/home-banners/${D.id}`, tA, { is_default: true });
    ok('default via update clears the other', r.j.data.is_default === true && (await banners.findOne({ id: D2.id })).is_default === false, r);

    // --- low balance
    r = await call('GET', '/api/admin/home-banners/settings', tA);
    ok('settings defaults', r.j.data.low_balance_threshold === 100 && r.j.data.low_balance_target.screen === 'wallet_add_money', r.j);
    r = await app(tC); ok('no low-balance image: customer gets the normal banner', r.j.data.banner && r.j.data.banner.kind !== 'low_balance', r.j);
    r = await call('PUT', '/api/admin/home-banners/settings', tA, { low_balance_threshold: -1, low_balance_image_url: img }); ok('negative threshold refused', r.s === 400, r);
    r = await call('PUT', '/api/admin/home-banners/settings', tA, { low_balance_threshold: 100, low_balance_image_url: '/uploads/test/low.jpg', low_balance_target: { type: 'screen', screen: 'wallet_add_money' } });
    ok('save settings', r.s === 200, r);
    await banners.updateOne({ id: A.id }, { $set: { starts_at: new Date(Date.now() - DAY), ends_at: new Date(Date.now() + DAY) } });
    r = await app(tC); ok('customer under threshold → low_balance', r.j.data.banner?.kind === 'low_balance' && /\/uploads\/test\/low\.jpg$/.test(r.j.data.banner.image_url) && r.j.data.banner.target.screen === 'wallet_add_money', r.j);
    r = await app(); ok('anonymous never gets low_balance', r.j.data.banner?.id === A.id, r.j);
    await users.updateOne({ user_id: CUS }, { $set: { wallet_balance: 500 } });
    r = await app(tC); ok('after top-up → scheduled banner', r.j.data.banner?.id === A.id && r.j.data.banner.kind === 'scheduled', r.j);

    r = await call('DELETE', `/api/admin/home-banners/${F.id}`, tA); ok('delete', r.s === 200, r);
    r = await call('DELETE', `/api/admin/home-banners/${F.id}`, tA); ok('delete again → 404', r.s === 404, r);
    r = await call('GET', '/api/admin/home-banners/targets?type=puja', tA); ok('targets picker answers', r.s === 200 && Array.isArray(r.j.data), r);

    // --- usernames
    r = await call('GET', '/api/public/username-available?username=ab'); ok('too short → unavailable with reason', r.s === 200 && r.j.available === false && !!r.j.reason, r.j);
    r = await call('GET', '/api/public/username-available?username=testbnrTAKEN'); ok('taken (case-insensitive)', r.j.available === false && /taken/i.test(r.j.reason), r.j);
    r = await call('GET', '/api/public/username-available?username=TestBnrFree9'); ok('free → available', r.j.available === true, r.j);

    const reg = (email, username) => call('POST', '/api/auth/register', null, { full_name: 'Bnr Reg Astro', email_address: email, password: 'Test@12345xY', user_type: 'astrologer', auth_type: 'email', username });
    r = await reg(EMAILS[0], 'TestBnrPick');
    const u1 = await users.findOne({ email_address: EMAILS[0] });
    ok('register with chosen username', (r.s === 201 || r.s === 200) && r.j.data?.user?.username === 'TestBnrPick' && u1?.username_lc === 'testbnrpick', r);
    r = await reg(EMAILS[1], 'testbnrpick');
    ok('clash → 409', r.s === 409 && r.j.error === 'USERNAME_TAKEN' && !(await users.findOne({ email_address: EMAILS[1] })), r);
    r = await reg(EMAILS[1], 'x');
    ok('invalid chosen username → 400', r.s === 400 && r.j.error === 'INVALID_USERNAME', r);
    r = await reg(EMAILS[1], undefined);
    ok('no username → auto-generated', (r.s === 201 || r.s === 200) && !!r.j.data?.user?.username, r);
  } catch (e) { ok(`no crash (${e.message})`, false, e.stack); }
  finally {
    await cleanup();
    await banners.deleteMany({}); if (savedBanners.length) await banners.insertMany(savedBanners);
    await settings.deleteMany({ type: 'home_banner' }); if (savedSettings) await settings.insertOne(savedSettings);
    await c.close(); console.log(fails ? `${fails} FAILED` : 'ALL PASSED'); process.exit(fails ? 1 : 0);
  }
})();
