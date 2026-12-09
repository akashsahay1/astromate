// Call benchmark against a running server: how fast calls connect, and whether a long call stays up.
// Creates and removes its own test users/sessions/transactions. Run from admin/ on the server:
//   node scripts/bench-calls.mjs                      (local server, 30 calls, 20 parallel pairs, 10-min call)
//   URL=https://api.astromate.online node scripts/bench-calls.mjs     (through Apache, like real phones)
//   N=30 PAIRS=20 SUSTAIN_MIN=10 DROP_TEST=1 ...       (DROP_TEST: socket drop shorter/longer than the grace)
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import { io } from 'socket.io-client';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });
const { MongoClient } = mongodb;

const URL = process.env.URL || 'http://127.0.0.1:4001';
const N = Number(process.env.N) || 30;
const PAIRS = Number(process.env.PAIRS) || 20;
const SUSTAIN_MIN = Number(process.env.SUSTAIN_MIN ?? 10);
const DROP_TEST = process.env.DROP_TEST === '1';
const GRACE_MS = Number(process.env.CALL_DROP_GRACE_MS) || 45000; // must match the server's
const RATE = 10;
const PREFIX = 'bench_call_';

const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '2h' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const connect = (token) => new Promise((resolve, reject) => {
  const s = io(URL, { transports: ['websocket'], auth: { token }, reconnection: false, forceNew: true });
  const t = setTimeout(() => reject(new Error('connect timeout')), 10000);
  s.on('connect', () => { clearTimeout(t); resolve(s); });
  s.on('connect_error', (e) => { clearTimeout(t); reject(e); });
});
// Resolves with ms elapsed until `ev` (matching `match`) arrives on `s`, or null after `ms`
const timeTo = (s, ev, match = () => true, ms = 5000) => {
  const t0 = performance.now();
  return new Promise((r) => {
    const h = (d) => { if (!match(d)) return; clearTimeout(timer); s.off(ev, h); r(performance.now() - t0); };
    const timer = setTimeout(() => { s.off(ev, h); r(null); }, ms);
    s.on(ev, h);
  });
};
const stats = (xs) => {
  const ok = xs.filter((x) => x != null).sort((a, b) => a - b);
  const q = (p) => ok.length ? ok[Math.min(ok.length - 1, Math.floor(p * ok.length))].toFixed(0) : '-';
  return `p50 ${q(0.5)}ms  p95 ${q(0.95)}ms  max ${ok.length ? ok.at(-1).toFixed(0) : '-'}ms  failed ${xs.length - ok.length}/${xs.length}`;
};

(async () => {
  const c = await MongoClient.connect(process.env.MONGODB_URI || 'mongodb://127.0.0.1:27017');
  const db = c.db(process.env.MONGODB_DB || 'astromateDB');
  const users = db.collection('users'), sessions = db.collection('sessions');
  const ids = Array.from({ length: PAIRS }, (_, i) => [`${PREFIX}cust${i}`, `${PREFIX}astro${i}`]).flat();
  const cleanup = async () => {
    await users.deleteMany({ user_id: { $regex: `^${PREFIX}` } });
    await sessions.deleteMany({ user_id: { $regex: `^${PREFIX}` } });
    await db.collection('transactions').deleteMany({ user_id: { $regex: `^${PREFIX}` } });
  };
  await cleanup();
  await users.insertMany(ids.map((id) => id.includes('cust')
    ? { user_id: id, user_type: 'customer', full_name: 'Bench Cust', account_status: 'active', wallet_balance: 100000 }
    : { user_id: id, user_type: 'astrologer', full_name: 'Bench Astro', account_status: 'active', verification_status: 'verified', is_online: true, call_rate: RATE }));
  const newCall = async (cust, astro) => (await sessions.insertOne({ session_type: 'voice_call', user_id: cust, astrologer_id: astro, status: 'initiated', rate_per_minute: RATE, created_at: new Date() })).insertedId.toString();

  const socks = [];
  const pair = async (i) => {
    const sc = await connect(tok(`${PREFIX}cust${i}`, 'customer')); const sa = await connect(tok(`${PREFIX}astro${i}`, 'astrologer'));
    socks.push(sc, sa);
    return { sc, sa, cust: `${PREFIX}cust${i}`, astro: `${PREFIX}astro${i}` };
  };
  // One full call: ring → answer → SDP offer/answer + ICE relay → hang up. Returns step timings.
  const oneCall = async ({ sc, sa, cust, astro }) => {
    const sid = await newCall(cust, astro);
    const is = (d) => String(d?.session_id ?? d?.sessionId) === sid;
    const r = {};
    let p = timeTo(sa, 'incoming_call', is); sc.emit('initiate_call', { session_id: sid, call_type: 'voice' }); r.ring = await p;
    p = timeTo(sc, 'call_answered', is); sa.emit('answer_call', { session_id: sid }); r.answer = await p;
    p = timeTo(sa, 'webrtc_offer'); sc.emit('webrtc_offer', { sessionId: sid, targetUserId: astro, offer: { type: 'offer', sdp: 'v=0' } }); r.offer = await p;
    p = timeTo(sc, 'webrtc_answer'); sa.emit('webrtc_answer', { sessionId: sid, targetUserId: cust, answer: { type: 'answer', sdp: 'v=0' } }); r.sdpAnswer = await p;
    p = timeTo(sa, 'webrtc_ice_candidate'); sc.emit('webrtc_ice_candidate', { sessionId: sid, targetUserId: astro, candidate: { candidate: 'x' } }); r.ice = await p;
    p = timeTo(sa, 'call_ended', is); sc.emit('end_call', { session_id: sid }); r.end = await p;
    r.total = ['ring', 'answer', 'offer', 'sdpAnswer', 'ice'].every((k) => r[k] != null) ? r.ring + r.answer + r.offer + r.sdpAnswer + r.ice : null;
    return r;
  };
  const report = (title, rs) => {
    console.log(`\n== ${title} (${rs.length} calls) ==`);
    for (const k of ['ring', 'answer', 'offer', 'sdpAnswer', 'ice', 'end', 'total']) console.log(`  ${k.padEnd(10)} ${stats(rs.map((r) => r[k]))}`);
  };

  try {
    console.log(`Target ${URL}`);
    const p0 = await pair(0);

    // 1) Sequential: one call at a time
    const seq = [];
    for (let i = 0; i < N; i++) seq.push(await oneCall(p0));
    report('Sequential call setup (signalling only)', seq);

    // 2) Load: PAIRS calls set up at the same moment
    const ps = [p0, ...(await Promise.all(Array.from({ length: PAIRS - 1 }, (_, i) => pair(i + 1))))];
    report(`Parallel: ${PAIRS} calls at once`, await Promise.all(ps.map(oneCall)));

    // 3) Sustain: one call held open for SUSTAIN_MIN minutes, billed every minute like the app
    if (SUSTAIN_MIN > 0) {
      const { sc, sa, cust, astro } = p0;
      const sid = await newCall(cust, astro);
      const is = (d) => String(d?.session_id ?? d?.sessionId) === sid;
      let ended = null;
      sa.on('call_ended', (d) => { if (is(d)) ended ??= `astrologer told call_ended (${d.ended_by})`; });
      sc.on('call_ended', (d) => { if (is(d)) ended ??= `customer told call_ended (${d.ended_by})`; });
      const drops = []; for (const s of [sc, sa]) s.on('disconnect', (why) => drops.push(why));
      sc.emit('initiate_call', { session_id: sid, call_type: 'voice' }); await timeTo(sa, 'incoming_call', is);
      sa.emit('answer_call', { session_id: sid }); await timeTo(sc, 'call_answered', is);
      const bill = async (m) => {
        const t0 = performance.now();
        const res = await fetch(`${URL}/api/sessions`, { method: 'PATCH', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${tok(cust, 'customer')}` },
          body: JSON.stringify({ sessionId: sid, sessionType: 'voice_call', durationMinutes: m, totalAmount: m * RATE }) });
        return { ms: performance.now() - t0, status: res.status };
      };
      console.log(`\n== Sustain: one call held for ${SUSTAIN_MIN} min (billing each minute, relay ping every 15s) ==`);
      const billing = [], relay = [];
      const start = Date.now();
      let m = 0;
      while (Date.now() - start < SUSTAIN_MIN * 60000 && !ended) {
        if (Math.floor((Date.now() - start) / 60000) + 1 > m) { m++; const b = await bill(m); billing.push(b.ms); if (b.status !== 200) console.log(`  minute ${m}: billing HTTP ${b.status}`); }
        const p = timeTo(sa, 'webrtc_ice_candidate'); sc.emit('webrtc_ice_candidate', { sessionId: sid, targetUserId: astro, candidate: { candidate: 'ping' } }); relay.push(await p);
        await sleep(15000);
      }
      const s = await sessions.findOne({ _id: new (mongodb.ObjectId)(sid) });
      console.log(`  held          ${((Date.now() - start) / 60000).toFixed(1)} min, ${m} minutes billed, ended early: ${ended ?? 'no'}`);
      console.log(`  session       status=${s.status} billed=₹${s.total_amount ?? s.billed_amount ?? '?'} (expected ₹${m * RATE})`);
      console.log(`  socket drops  ${drops.length ? drops.join(', ') : 'none'}`);
      console.log(`  billing call  ${stats(billing)}`);
      console.log(`  relay ping    ${stats(relay)}`);

      // 4) Drop test: customer's connection lost shorter, then longer, than the server's grace period
      if (DROP_TEST && !ended) {
        sc.close();
        await sleep(Math.max(1000, GRACE_MS - 15000));
        const sc2 = await connect(tok(cust, 'customer')); socks.push(sc2);
        await sleep(20000);
        const afterShort = (await sessions.findOne({ _id: new (mongodb.ObjectId)(sid) })).status;
        console.log(`\n== Drop test (grace ${GRACE_MS / 1000}s) ==\n  offline ${((GRACE_MS - 15000) / 1000).toFixed(0)}s then back → status ${afterShort} ${afterShort === 'connected' ? '(call survives)' : '(CALL LOST)'}`);
        const gotEnd = timeTo(sa, 'call_ended', is, GRACE_MS + 20000);
        sc2.close();
        const t = await gotEnd;
        console.log(`  offline for good → astrologer told after ${t == null ? 'never' : (t / 1000).toFixed(0) + 's'} (call ended by the server)`);
      }
      if (!ended) sc.connected && sc.emit('end_call', { session_id: sid });
    }
  } catch (e) {
    console.error('Benchmark error:', e.message);
    process.exitCode = 1;
  } finally {
    socks.forEach((s) => s.close());
    await sleep(500);
    await cleanup();
    await c.close();
  }
})();
