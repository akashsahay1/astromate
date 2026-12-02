// A deleted or banned account must lose access at once, even with an unexpired token:
// app APIs, the admin panel and the chat/call socket. Run from admin/ against a running server.
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import { io } from 'socket.io-client';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });
const { MongoClient } = mongodb;

const BASE = process.env.API_BASE || 'http://127.0.0.1:4001';
let fails = 0;
const ok = (n, c, x) => { console.log(`${c ? 'PASS' : 'FAIL'}  ${n}`, c ? '' : JSON.stringify(x ?? '')); if (!c) fails++; };
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const sock = (t) => new Promise(r => { const s = io(BASE, { transports: ['websocket'], auth: { token: t }, reconnection: false, forceNew: true });
  s.on('connect', () => r(s)); s.on('connect_error', e => r({ error: e.message, close() {} })); });
const get = async (path, t, cookie) => (await fetch(BASE + path, { redirect: 'manual', headers: { ...(t && { Authorization: `Bearer ${t}` }), ...(cookie && { Cookie: `auth-token=${cookie}` }) } }));
(async () => {
  const c = await MongoClient.connect(process.env.MONGODB_URL || 'mongodb://127.0.0.1:27017');
  const users = c.db(process.env.DB_NAME || 'astromateDB').collection('users');
  const C = 'test_del_cust', B = 'test_del_banned', M = 'test_del_mgr';
  await users.deleteMany({ user_id: { $in: [C, B, M] } });
  await users.insertMany([
    { user_id: C, user_type: 'customer', full_name: 'Del Cust', account_status: 'active', created_at: new Date() },
    { user_id: B, user_type: 'customer', full_name: 'Ban Cust', account_status: 'active', created_at: new Date() },
    { user_id: M, user_type: 'manager', full_name: 'Del Mgr', account_status: 'active', created_at: new Date() },
  ]);
  const tc = tok(C, 'customer'), tb = tok(B, 'customer'), tm = tok(M, 'manager');
  try {
    ok('active customer reaches app API', (await get('/api/wallet/balance', tc)).status !== 401);
    const s1 = await sock(tc); ok('active customer connects to chat/calls', !!s1.connected); s1.close();
    ok('active manager opens admin panel', (await get('/dashboard', null, tm)).status === 200);

    await users.deleteOne({ user_id: C });
    await users.updateOne({ user_id: B }, { $set: { account_status: 'banned' } });
    await users.updateOne({ user_id: M }, { $set: { account_status: 'deleted' } });
    await new Promise(r => setTimeout(r, 15500)); // server caches account checks for 15s
    const r1 = await get('/api/wallet/balance', tc); const j1 = await r1.json().catch(() => ({}));
    ok('deleted customer → 401 USER_NOT_FOUND (app logs out)', r1.status === 401 && j1.error === 'USER_NOT_FOUND', { s: r1.status, j1 });
    ok('deleted customer blocked on another API too', (await get('/api/orders', tc)).status === 401);
    ok('banned customer blocked', (await get('/api/wallet/balance', tb)).status === 401);
    const s2 = await sock(tc); ok('deleted customer cannot connect to chat/calls', !!s2.error, s2); s2.close();
    const p = await get('/dashboard', null, tm);
    ok('deleted manager sent to login', p.status >= 300 && p.status < 400 && (p.headers.get('location') || '').includes('/login'), p.status);
    ok('public pages still open without login', (await get('/api/health')).status === 200);
  } finally {
    await users.deleteMany({ user_id: { $in: [C, B, M] } });
    await c.close();
    console.log(fails ? `${fails} FAILED` : 'ALL PASSED');
    process.exit(fails ? 1 : 0);
  }
})();
