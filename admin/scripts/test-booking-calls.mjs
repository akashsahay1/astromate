// Free in-app booking calls (api/bookings/[id]/call + server.mjs socket events) against the local dev server:
// no phone numbers, either side can call, only the two people on a confirmed booking, never charged.
// Run from admin/ with the dev server on :4001: node scripts/test-booking-calls.mjs (creates and removes its own data)
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
import { io } from 'socket.io-client';
dotenv.config({ path: '.env', quiet: true });
const { MongoClient } = mongodb;

const BASE = 'http://127.0.0.1:4001';
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const api = async (method, path, token, body) => {
  const r = await fetch(BASE + '/api' + path, { method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) }, body: body && JSON.stringify(body) });
  let j; try { j = await r.json(); } catch { j = null; }
  return { s: r.status, j };
};
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '')); if (!cond) process.exitCode = 1; };
const connect = (token) => new Promise((resolve) => {
  const s = io(BASE, { transports: ['websocket'], auth: { token }, reconnection: false, forceNew: true });
  s.on('connect', () => resolve(s));
  s.on('connect_error', (e) => resolve({ error: e.message, close() {} }));
});
const waitFor = (s, ev, ms = 2000) => new Promise((r) => { const t = setTimeout(() => r(null), ms); s.once(ev, (d) => { clearTimeout(t); r(d); }); });

(async () => {
  const c = await MongoClient.connect('mongodb://127.0.0.1:27017');
  const db = c.db('astromateDB');
  const users = db.collection('users'), bookings = db.collection('bookings'), sessions = db.collection('sessions');
  const C = 'test_bc_cust', P = 'test_bc_pandit', X = 'test_bc_other';
  const ids = [C, P, X];
  const cleanup = async () => {
    await users.deleteMany({ user_id: { $in: ids } });
    await bookings.deleteMany({ customer_id: { $in: ids } });
    await sessions.deleteMany({ user_id: { $in: ids } });
  };
  await cleanup();
  await users.insertMany([
    { user_id: C, user_type: 'customer', full_name: 'Bc Cust', phone_number: '+919800000001', account_status: 'active', wallet_balance: 500 },
    { user_id: P, user_type: 'pandit', full_name: 'Bc Pandit Real', username: 'bcpandit', phone_number: '+919800000002', account_status: 'active', verification_status: 'verified' },
    { user_id: X, user_type: 'customer', full_name: 'Bc Other', account_status: 'active' },
  ]);
  const now = new Date();
  const base = { booking_type: 'puja', service_id: 'svc', service_name: 'Test Puja', customer_id: C, customer_name: 'Bc Cust', customer_phone: '+919800000001',
    assigned_to: P, assigned_name: 'bcpandit', amount: 1000, payment_status: 'paid', created_at: now, updated_at: now };
  await bookings.insertMany([
    { ...base, booking_id: 'BKTC1', status: 'confirmed', scheduled_at: new Date(now - 20 * 60000), late_at: now },
    { ...base, booking_id: 'BKTC2', status: 'assigned', scheduled_at: new Date(now.getTime() + 86400000) },
  ]);
  const tC = tok(C, 'customer'), tP = tok(P, 'pandit'), tX = tok(X, 'customer');
  const socks = [];
  try {
    // No phone numbers in what the app gets
    const mine = (await api('GET', '/bookings', tC)).j?.data?.bookings || [];
    const b1 = mine.find(b => b.booking_id === 'BKTC1');
    ok('customer list: no expert phone, is_late set', b1 && !('expert_phone' in b1) && b1.is_late === true && b1.can_report === true, b1);
    const assigned = (await api('GET', '/pandit/bookings?status=confirmed,assigned', tP)).j?.data?.bookings || [];
    ok('pandit list: customer phone blank on every booking', assigned.length === 2 && assigned.every(b => !b.customer_phone), assigned.map(b => b.customer_phone));
    ok("…neither side gets the other's number", !JSON.stringify(mine).includes('9800000002') && !JSON.stringify(assigned).includes('9800000001'));

    // Who may call
    ok('no token → 401', (await api('POST', '/bookings/BKTC1/call')).s === 401);
    ok('someone else → 404', (await api('POST', '/bookings/BKTC1/call', tX)).s === 404);
    ok('not confirmed yet → 409', (await api('POST', '/bookings/BKTC2/call', tP)).s === 409);

    // Pandit calls the customer
    const sc = await connect(tC), sp = await connect(tP);
    socks.push(sc, sp);
    ok('pandit token can connect to the socket', sp.connected === true, sp);
    const r = await api('POST', '/bookings/BKTC1/call', tP);
    ok('pandit starts call → session + customer name, no phone', r.s === 200 && r.j.receiver?.id === C && r.j.receiver?.name === 'Bc Cust' && !JSON.stringify(r.j).includes('98000000'), r);
    const sid = r.j?.session_id;
    const s0 = await sessions.findOne({ session_id: sid });
    ok('session is a free booking_call', s0?.session_type === 'booking_call' && s0.rate_per_minute === 0 && s0.booking_id === 'BKTC1' && s0.caller_id === P, s0);

    const incoming = waitFor(sc, 'incoming_call');
    sp.emit('initiate_call', { session_id: sid, call_type: 'voice', caller_name: 'Bc Pandit Real' });
    const inc = await incoming;
    ok('customer rings: pandit username, booking, rate 0, no billing data', inc?.session_id === sid && inc.caller_name === 'bcpandit' && inc.booking_id === 'BKTC1'
      && inc.booking_service === 'Test Puja' && inc.rate_per_minute === 0 && !inc.astrologer, inc);

    const answered = waitFor(sp, 'call_answered');
    sc.emit('answer_call', { session_id: sid });
    ok('answer reaches the pandit (the caller)', (await answered)?.session_id === sid);
    ok('session connected', (await sessions.findOne({ session_id: sid }))?.status === 'connected');

    const offer = waitFor(sc, 'webrtc_offer');
    sp.emit('webrtc_offer', { sessionId: sid, targetUserId: C, offer: { type: 'offer', sdp: 'x' } });
    ok('signalling relayed between the two', (await offer)?.fromUserId === P);

    // A paid-call "end" on a booking call must not charge
    const end = await api('PATCH', `/sessions/${sid}/end`, tC, { durationMinutes: 5, totalAmount: 50 });
    ok('REST end with an amount charges nothing', end.j?.amountDeducted === 0 && (await users.findOne({ user_id: C })).wallet_balance === 500, end);
    await sessions.updateOne({ session_id: sid }, { $set: { status: 'connected' } });

    const endedC = waitFor(sc, 'call_ended'), endedP = waitFor(sp, 'call_ended');
    sp.emit('end_call', { session_id: sid });
    const [eC, eP] = await Promise.all([endedC, endedP]);
    ok('hang up reaches both', eC?.session_id === sid && eP?.session_id === sid);
    const s1 = await sessions.findOne({ session_id: sid });
    ok('completed, nothing billed', s1?.status === 'completed' && !s1.total_amount, s1);
    ok('wallet untouched', (await users.findOne({ user_id: C })).wallet_balance === 500);

    // Customer calls the pandit (late pandit); pandit declines → customer told
    const r2 = await api('POST', '/bookings/BKTC1/call', tC);
    ok('customer starts call → pandit username', r2.s === 200 && r2.j.receiver?.id === P && r2.j.receiver?.name === 'bcpandit', r2);
    const ring2 = waitFor(sp, 'incoming_call');
    sc.emit('initiate_call', { session_id: r2.j.session_id, call_type: 'voice' });
    const inc2 = await ring2;
    ok('pandit rings with customer name', inc2?.caller_name === 'Bc Cust' && inc2.booking_id === 'BKTC1', inc2);
    const rej = waitFor(sc, 'call_rejected');
    sp.emit('reject_call', { session_id: r2.j.session_id, reason: 'declined' });
    ok('decline reaches the customer (the caller)', (await rej)?.session_id === r2.j.session_id);

    // Someone else can't join or ring a booking call
    const sx = await connect(tX); socks.push(sx);
    const r3 = await api('POST', '/bookings/BKTC1/call', tC);
    const err = waitFor(sx, 'call_error');
    sx.emit('initiate_call', { session_id: r3.j.session_id, call_type: 'voice' });
    ok('outsider cannot ring it', (await err)?.error === 'Call session not found');

    // Not in consultation history / reviews
    const hist = (await api('GET', '/calls', tC)).j?.call_sessions || [];
    ok('not in the call history list', !hist.some(h => h.session_type === 'booking_call' || h.id === sid), hist.map(h => h.id));
  } finally {
    for (const s of socks) s.close();
    await cleanup();
    await c.close();
  }
})();
