// Live socket security/flow checks against the local dev server. Creates and removes its own test data.
// Needs socket.io-client resolvable: NODE_PATH=<dir with socket.io-client>:./node_modules node scripts/test-socket.mjs (run from admin/, dev server up).
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import { io } from 'socket.io-client';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });
const { MongoClient, ObjectId } = mongodb;


const URL = 'http://127.0.0.1:4001';
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '')); if (!cond) process.exitCode = 1; };
const connect = (token) => new Promise((resolve) => {
  const s = io(URL, { transports: ['websocket'], auth: { token }, reconnection: false, forceNew: true });
  s.on('connect', () => resolve(s));
  s.on('connect_error', (e) => resolve({ error: e.message, close() {} }));
});
const waitFor = (s, ev, ms = 1500) => new Promise((r) => { const t = setTimeout(() => r(null), ms); s.once(ev, (d) => { clearTimeout(t); r(d); }); });

(async () => {
  const c = await MongoClient.connect('mongodb://127.0.0.1:27017');
  const db = c.db('astromateDB');
  const C = 'test_sock_cust', A = 'test_sock_astro', X = 'test_sock_attacker', A2 = 'test_sock_astro2';
  const G = 'test_sock_gone', A3 = 'test_sock_astro3';
  const ids = [C, A, X, A2, G, A3];
  const sessions = db.collection('sessions');
  const cleanup = async () => {
    await db.collection('users').deleteMany({ user_id: { $in: ids } });
    await sessions.deleteMany({ user_id: { $in: ids } });
    await db.collection('chat_messages').deleteMany({ sender_id: { $in: ids } });
  };
  await cleanup();
  await db.collection('users').insertMany([
    { user_id: C, user_type: 'customer', full_name: 'Sock Cust', account_status: 'active' },
    { user_id: X, user_type: 'customer', full_name: 'Attacker', account_status: 'active' },
    { user_id: G, user_type: 'customer', full_name: 'Gone Cust', account_status: 'active' },
    { user_id: A3, user_type: 'astrologer', full_name: 'Sock Astro 3', account_status: 'active', verification_status: 'verified', is_online: true, fcm_token: 'test-token', call_rate: 10, chat_rate: 10 },
    { user_id: A, user_type: 'astrologer', full_name: 'Sock Astro', account_status: 'active', verification_status: 'verified', is_online: true, call_rate: 10 },
    { user_id: A2, user_type: 'astrologer', full_name: 'Sock Astro 2', account_status: 'active', verification_status: 'verified', is_online: true, call_rate: 10 },
  ]);
  const chat = (await sessions.insertOne({ session_type: 'chat', user_id: C, astrologer_id: A, status: 'active', rate_per_minute: 10, created_at: new Date() })).insertedId.toString();
  const call = (await sessions.insertOne({ session_type: 'voice_call', user_id: C, astrologer_id: A, status: 'initiated', rate_per_minute: 10, created_at: new Date() })).insertedId.toString();
  const socks = [];
  try {
    const noTok = await connect(undefined);
    ok('no token → connection refused', !!noTok.error, noTok);
    const forged = await connect(jwt.sign({ userId: A, user_type: 'astrologer' }, 'wrong-secret'));
    ok('forged token → connection refused', !!forged.error, forged);

    const sc = await connect(tok(C, 'customer')); const sa = await connect(tok(A, 'astrologer')); const sx = await connect(tok(X, 'customer'));
    socks.push(sc, sa, sx);
    ok('valid tokens connect', sc.connected && sa.connected && sx.connected);

    // attacker claims to be the astrologer — must not get the astrologer's events
    sx.emit('authenticate', { userId: A, userType: 'astrologer' });
    sx.emit('join_user', { userId: A, userType: 'astrologer' });
    const auth = await waitFor(sx, 'authenticated');
    ok('authenticate ignores claimed userId', auth?.userId === X, auth);

    // attacker can't join or post into someone else's chat
    sx.emit('join_chat_session', { sessionId: chat });
    ok("attacker can't join others' chat room", (await waitFor(sx, 'chat_error'))?.error?.includes('not found'));
    const leakToAttacker = waitFor(sx, 'new_message', 1200);
    sc.emit('join_chat_session', { sessionId: chat }); sa.emit('join_chat_session', { sessionId: chat });
    await Promise.all([waitFor(sc, 'joined_chat_session'), waitFor(sa, 'joined_chat_session')]);
    const gotByAstro = waitFor(sa, 'new_message');
    sc.emit('send_message', { sessionId: chat, content: 'hello', senderId: A });
    const m = await gotByAstro;
    ok('participant message delivered, sender from token', m?.sender_id === C && m?.content === 'hello', m);
    ok('attacker never sees the message', (await leakToAttacker) === null);
    sx.emit('send_message', { sessionId: chat, content: 'spoof', senderId: C });
    ok("attacker can't post into others' chat", (await waitFor(sx, 'chat_error'))?.error?.includes('not found'));
    await new Promise((r) => setTimeout(r, 200));
    const hist = await (await fetch(`${URL}/api/chat/messages?sessionId=${chat}`, { headers: { Authorization: `Bearer ${tok(A, 'astrologer')}` } })).json();
    ok('history includes the socket message with the same id', hist.messages?.some((x) => x.id === m.id && x.content === 'hello'), hist);
    const spy = await fetch(`${URL}/api/chat/messages?sessionId=${chat}&userId=${C}&userType=customer`, { headers: { Authorization: `Bearer ${tok(X, 'customer')}` } });
    ok("attacker can't read others' chat history via query params", spy.status === 403, spy.status);
    const s1 = await sessions.findOne({ _id: new ObjectId(chat) });
    ok('customer message bumps astrologer unread (not customer)', s1.astrologer_unread_count === 1 && !s1.user_unread_count, s1);

    // profile-screen flow: REST creates a 'pending' chat, then initiate_chat must ring the astrologer
    await sessions.insertOne({ session_type: 'chat', user_id: C, astrologer_id: A2, status: 'pending', rate_per_minute: 10, created_at: new Date() });
    const sa2 = await connect(tok(A2, 'astrologer')); socks.push(sa2);
    const incChat = waitFor(sa2, 'incoming_chat');
    sc.emit('initiate_chat', { astrologerId: A2 });
    ok('pending chat (profile flow) notifies the astrologer', (await incChat)?.userId === C);
    // that request now rings on A2, which makes A2 busy; clear it so the call tests below get a free astrologer
    await sessions.updateMany({ user_id: C, astrologer_id: A2, session_type: 'chat' }, { $set: { status: 'missed' } });

    // calls: attacker can't ring, answer, end or relay into someone else's call
    const leakCall = waitFor(sx, 'incoming_call', 1200);
    sx.emit('initiate_call', { session_id: call, caller_id: C, caller_type: 'customer', call_type: 'voice' });
    ok("attacker can't initiate others' call", (await waitFor(sx, 'call_error'))?.error === 'Call session not found');
    const ring = waitFor(sa, 'incoming_call');
    sc.emit('initiate_call', { session_id: call, call_type: 'voice', caller_type: 'astrologer' });
    const inc = await ring;
    ok('real call rings astrologer, caller from token', inc?.caller_id === C && inc?.caller_type === 'customer', inc);
    ok('attacker gets no incoming_call', (await leakCall) === null);
    sx.emit('answer_call', { session_id: call }); sx.emit('end_call', { session_id: call });
    await new Promise((r) => setTimeout(r, 300));
    ok("attacker can't answer/end others' call", (await sessions.findOne({ _id: new ObjectId(call) })).status === 'ringing');
    const offerToAstro = waitFor(sa, 'webrtc_offer', 1200);
    sx.emit('webrtc_offer', { sessionId: call, targetUserId: A, offer: { sdp: 'evil' } });
    ok("attacker can't inject WebRTC offers", (await offerToAstro) === null);
    const answered = waitFor(sc, 'call_answered');
    sa.emit('answer_call', { session_id: call });
    ok('astrologer answers → customer notified', !!(await answered));
    const realOffer = waitFor(sa, 'webrtc_offer');
    sc.emit('webrtc_offer', { sessionId: call, targetUserId: A, offer: { sdp: 'ok' } });
    ok('participant WebRTC offer relayed', (await realOffer)?.fromUserId === C);

    // a second caller can't hijack the astrologer's live call
    const call2 = (await sessions.insertOne({ session_type: 'voice_call', user_id: X, astrologer_id: A, status: 'initiated', rate_per_minute: 10, created_at: new Date() })).insertedId.toString();
    const ring2 = waitFor(sa, 'incoming_call', 1200);
    sx.emit('initiate_call', { session_id: call2, call_type: 'voice' });
    ok('second call while busy → rejected busy', (await waitFor(sx, 'call_rejected'))?.reason === 'busy');
    ok('busy astrologer not rung again', (await ring2) === null);

    // timing checks need a server started with short timers: CALL_RING_MS=6000 CALL_DROP_GRACE_MS=1000
    const shortTimers = Number(process.env.CALL_RING_MS) && Number(process.env.CALL_DROP_GRACE_MS);
    if (!shortTimers) console.log('SKIP  ring timeout / dropped call (needs CALL_RING_MS + CALL_DROP_GRACE_MS on server and test)');
    else {
      const wait = Number(process.env.CALL_RING_MS) + 2000;
      const missed = (await sessions.insertOne({ session_type: 'voice_call', user_id: X, astrologer_id: A2, status: 'pending', rate_per_minute: 10, created_at: new Date() })).insertedId;
      const toCaller = waitFor(sx, 'call_rejected', wait), toAstro = waitFor(sa2, 'call_ended', wait);
      sx.emit('initiate_call', { session_id: String(missed), call_type: 'voice' });
      ok('unanswered call → caller told "missed"', (await toCaller)?.reason === 'missed');
      ok('unanswered call → astrologer stops ringing', !!(await toAstro));
      ok('unanswered call stored as missed', (await sessions.findOne({ _id: missed })).status === 'missed');
      // caller's app dies while ringing → astrologer stops ringing within CALLER_GONE_MS (no ghost call to answer)
      const sg = await connect(tok(G, 'customer'));
      const gone = (await sessions.insertOne({ session_type: 'voice_call', user_id: G, astrologer_id: A2, status: 'pending', rate_per_minute: 10, created_at: new Date() })).insertedId;
      const rang = waitFor(sa2, 'incoming_call');
      sg.emit('initiate_call', { session_id: String(gone), call_type: 'voice' });
      await rang;
      const stop = waitFor(sa2, 'call_ended', (Number(process.env.CALLER_GONE_MS) || 8000) + 3000);
      sg.close();
      ok('caller app gone while ringing → astrologer stops ringing', (await stop)?.ended_by === 'missed');
      ok('…stored as missed', (await sessions.findOne({ _id: gone })).status === 'missed');
      const ended = waitFor(sa, 'call_ended', 4000);
      sc.close();
      ok('customer app dies mid-call → astrologer freed', (await ended)?.session_id === call);
      ok('dropped call closed in DB', (await sessions.findOne({ _id: new ObjectId(call) })).status === 'completed');
    }
    // a call left "connected" by a crash (customer offline) must not keep the astrologer busy
    const ghost = (await sessions.insertOne({ session_type: 'voice_call', user_id: 'test_sock_ghost', astrologer_id: A2, status: 'connected', created_at: new Date() })).insertedId;
    const call3 = (await sessions.insertOne({ session_type: 'voice_call', user_id: X, astrologer_id: A2, status: 'pending', rate_per_minute: 10, created_at: new Date() })).insertedId.toString();
    const ring3 = waitFor(sa2, 'incoming_call');
    sx.emit('initiate_call', { session_id: call3, call_type: 'video' });
    ok('stale connected call does not block a new call', (await ring3)?.session_id === call3);
    ok('stale call closed', (await sessions.findOne({ _id: ghost })).status === 'completed');
    await sessions.deleteOne({ _id: ghost });
    await sessions.updateOne({ _id: new ObjectId(call3) }, { $set: { status: 'completed' } }); // A2 free again

    // a live call (billed a minute ago) whose customer's app lost its connection (locked phone) is still busy
    const live = (await sessions.insertOne({ session_type: 'voice_call', user_id: 'test_sock_ghost', astrologer_id: A2, status: 'connected', billing_updated_at: new Date(Date.now() - 60000), created_at: new Date() })).insertedId;
    const call4 = (await sessions.insertOne({ session_type: 'voice_call', user_id: X, astrologer_id: A2, status: 'pending', rate_per_minute: 10, created_at: new Date() })).insertedId.toString();
    const ring4 = waitFor(sa2, 'incoming_call', 1200);
    sx.emit('initiate_call', { session_id: call4, call_type: 'voice' });
    ok('live call with a dropped connection → new caller told busy', (await waitFor(sx, 'call_rejected'))?.reason === 'busy');
    ok('…astrologer not rung', (await ring4) === null);
    ok('…and the live call is not ended', (await sessions.findOne({ _id: live })).status === 'connected');
    await sessions.deleteOne({ _id: live });

    // astrologer's phone already ringing for someone else → a third caller gets busy, no second ring
    const ringing = (await sessions.insertOne({ session_type: 'voice_call', user_id: 'test_sock_ghost', astrologer_id: A2, status: 'ringing', updated_at: new Date(), created_at: new Date() })).insertedId;
    const call5 = (await sessions.insertOne({ session_type: 'voice_call', user_id: X, astrologer_id: A2, status: 'pending', rate_per_minute: 10, created_at: new Date() })).insertedId.toString();
    const ring5 = waitFor(sa2, 'incoming_call', 1200);
    sx.emit('initiate_call', { session_id: call5, call_type: 'voice' });
    ok('phone already ringing → third caller told busy', (await waitFor(sx, 'call_rejected'))?.reason === 'busy');
    ok('…no second ring', (await ring5) === null);
    await sessions.deleteOne({ _id: ringing });

    // live status: G on a call with A3 → everyone is told A3 is busy, other customers can't call or chat
    const statusOf = (s, want, ms = 5000) => new Promise((r) => {
      const t = setTimeout(() => r(false), ms);
      const h = (d) => { if (d.astrologer_id === A3 && d.status === want) { clearTimeout(t); s.off('astrologer_status', h); r(true); } };
      s.on('astrologer_status', h);
    });
    const other = await connect(tok(X, 'customer')); socks.push(other);
    const caller = await connect(tok(G, 'customer')), a3 = await connect(tok(A3, 'astrologer')); socks.push(caller, a3);
    await new Promise((r) => setTimeout(r, 2500)); // first status sweep
    // listen before connecting: the snapshot can arrive in the same packet as the connect
    const late = io(URL, { transports: ['websocket'], auth: { token: tok(X, 'customer') }, reconnection: false, forceNew: true }); socks.push(late);
    const snap = await waitFor(late, 'astrologer_statuses');
    ok('snapshot on connect: free astrologer is online', snap?.[A3] === 'online', snap?.[A3]);
    const busyNow = statusOf(other, 'busy');
    const live3 = (await sessions.insertOne({ session_type: 'voice_call', user_id: G, astrologer_id: A3, status: 'pending', rate_per_minute: 10, created_at: new Date() })).insertedId.toString();
    let w = waitFor(a3, 'incoming_call'); caller.emit('initiate_call', { session_id: live3, call_type: 'voice' }); await w;
    w = waitFor(caller, 'call_answered'); a3.emit('answer_call', { session_id: live3 }); await w;
    ok('astrologer on a call → other customers told "busy" live', await busyNow);
    const api = await (await fetch(`${URL}/api/astrologers/available?limit=50&online_only=true&featured=false`)).json();
    ok('astrologer list API says busy', (api.data?.astrologers || api.astrologers || []).find((x) => x.id === A3)?.status === 'busy');
    const callX = (await sessions.insertOne({ session_type: 'video_call', user_id: X, astrologer_id: A3, status: 'pending', rate_per_minute: 10, created_at: new Date() })).insertedId.toString();
    other.emit('initiate_call', { session_id: callX, call_type: 'video' });
    ok('…their call is refused busy', (await waitFor(other, 'call_rejected'))?.reason === 'busy');
    const chatRing = waitFor(a3, 'incoming_chat', 1500);
    other.emit('initiate_chat', { astrologerId: A3 });
    ok('…their chat is refused busy', (await waitFor(other, 'chat_error'))?.code === 'ASTROLOGER_BUSY');
    ok('…and the astrologer gets no chat request mid-call', (await chatRing) === null);
    const post = (path, body) => fetch(`${URL}${path}`, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${tok(X, 'customer')}` }, body: JSON.stringify(body) });
    ok('…starting a call is refused busy before any screen opens', (await post('/api/calls', { astrologer_id: A3, call_type: 'voice' })).status === 409);
    ok('…starting a chat is refused busy before any screen opens', (await post('/api/chat', { astrologer_id: A3 })).status === 409);
    const freeAgain = statusOf(other, 'online');
    caller.emit('end_call', { session_id: live3 });
    ok('call ends → told "online" again', await freeAgain);
  } finally {
    socks.forEach((s) => s.close());
    await cleanup();
    await c.close();
  }
})();
