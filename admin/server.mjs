import dotenv from 'dotenv';
import { createServer } from 'http';
import next from 'next';
import { Server } from 'socket.io';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
import admin from 'firebase-admin';
import http2 from 'http2';
import fs from 'fs';

// Load environment variables from .env file (before anything below reads process.env)
dotenv.config();
const { MongoClient, ObjectId } = mongodb;

const dev = process.env.NODE_ENV !== 'production';
const hostname = '0.0.0.0'; // Accept connections from all network interfaces
const port = process.env.PORT || 4001;
const MONGODB_URL = process.env.MONGODB_URL || 'mongodb://localhost:27017';
const DB_NAME = process.env.DB_NAME || 'astromateDB';

// One shared pool for all socket handlers (was a new MongoClient per event)
let dbPromise;
const getDb = () => (dbPromise ??= new MongoClient(MONGODB_URL).connect().then(c => c.db(DB_NAME)));
const roomOf = (id) => `user_${id?.startsWith('user_') ? id.substring(5) : id}`;
const isParticipant = (session, userId) => !!session && !!userId && (session.user_id === userId || session.astrologer_id === userId);
const findSession = async (db, id, extra = {}) => (ObjectId.isValid(id) ? db.collection('sessions').findOne({ _id: new ObjectId(id), ...extra }) : null);

// Initialize Firebase Admin SDK from environment variables
try {
  if (!process.env.FIREBASE_PROJECT_ID || !process.env.FIREBASE_CLIENT_EMAIL || !process.env.FIREBASE_PRIVATE_KEY) {
    throw new Error('Missing Firebase environment variables: FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY');
  }

  // Parse private key - handle both escaped (\n as literal) and actual newlines
  let privateKey = process.env.FIREBASE_PRIVATE_KEY;
  if (privateKey.includes('\\n')) {
    privateKey = privateKey.replace(/\\n/g, '\n');
  }
  // Remove any wrapping quotes
  privateKey = privateKey.replace(/^["']|["']$/g, '');

  const serviceAccount = {
    type: 'service_account',
    project_id: process.env.FIREBASE_PROJECT_ID,
    private_key_id: process.env.FIREBASE_PRIVATE_KEY_ID,
    private_key: privateKey,
    client_email: process.env.FIREBASE_CLIENT_EMAIL,
    client_id: process.env.FIREBASE_CLIENT_ID,
    auth_uri: process.env.FIREBASE_AUTH_URI || 'https://accounts.google.com/o/oauth2/auth',
    token_uri: process.env.FIREBASE_TOKEN_URI || 'https://oauth2.googleapis.com/token',
    auth_provider_x509_cert_url: process.env.FIREBASE_AUTH_PROVIDER_CERT_URL || 'https://www.googleapis.com/oauth2/v1/certs',
    client_x509_cert_url: process.env.FIREBASE_CLIENT_CERT_URL,
    universe_domain: 'googleapis.com'
  };

  admin.initializeApp({
    credential: admin.credential.cert(serviceAccount)
  });

  console.log('🔥 Firebase Admin SDK initialized for project:', process.env.FIREBASE_PROJECT_ID);
} catch (error) {
  console.error('❌ Firebase Admin SDK initialization failed:', error.message);
}

// Connected users storage
const connectedUsers = new Map();

// Create Next.js app
const app = next({ dev, hostname, port });
const handler = app.getRequestHandler();

app.prepare().then(() => {
  // Create HTTP server
  const httpServer = createServer(handler);
  
  // Create Socket.IO server
  const io = new Server(httpServer, {
    cors: {
      origin: "*", // Allow all origins for development - restrict in production
      methods: ["GET", "POST"],
      credentials: true
    }
  });

  globalThis.__astromateIo = io; // lets the admin "delete user" API disconnect that user's sockets

  // Every socket must present a valid access token; identity comes ONLY from it, never from event payloads.
  io.use(async (socket, next) => {
    try {
      const token = socket.handshake.auth?.token || socket.handshake.query?.token;
      const p = jwt.verify(token, process.env.JWT_SECRET, { algorithms: ['HS256'], issuer: 'astromate-api', audience: 'astromate-app' });
      if (!p.userId || !['customer', 'astrologer', 'pandit'].includes(p.user_type)) throw new Error('not an app user');
      const acct = await (await getDb()).collection('users').findOne({ user_id: p.userId }, { projection: { account_status: 1 } });
      if (!acct || ['deleted', 'banned'].includes(acct.account_status)) throw new Error('account gone');
      socket.data.user = { userId: p.userId, userType: p.user_type };
      next();
    } catch {
      next(new Error('authentication_error: invalid or expired token'));
    }
  });

  const online = (userId) => (io.sockets.adapter.rooms.get(roomOf(userId))?.size || 0) > 0;
  // booking_call: free in-app call between a booking's customer and its pandit/astrologer (api/bookings/[id]/call)
  const CALL_TYPES = { $in: ['voice_call', 'video_call', 'booking_call'] };
  const DROP_GRACE_MS = Number(process.env.CALL_DROP_GRACE_MS) || 45000;
  const RING_MS = Number(process.env.CALL_RING_MS) || 50000; // app's own missed timer is 45s
  const CHAT_RING_MS = 60000; // the apps' chat request countdown
  const CALLER_GONE_MS = Number(process.env.CALLER_GONE_MS) || 8000; // caller's app gone while ringing → stop the ring

  // Close a live call and tell both sides (used when someone's app died and never sent end_call).
  const finishCall = async (session, reason) => {
    const { modifiedCount } = await (await getDb()).collection('sessions').updateOne(
      { _id: session._id, status: 'connected' },
      { $set: { status: 'completed', end_reason: reason, end_time: new Date(), updated_at: new Date() } });
    if (!modifiedCount) return;
    for (const id of [session.user_id, session.astrologer_id]) io.to(roomOf(id)).emit('call_ended', { session_id: String(session._id), ended_by: reason });
    sessionSummary(session._id);
  };

  // Summary email to customer, expert and admins (sent once, only if money was charged): the
  // mailer lives in the Next app, so ask it over localhost with a short-lived signed token.
  const sessionSummary = (sessionId) =>
    fetch(`http://127.0.0.1:${port}/api/internal/session-summary`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${jwt.sign({ purpose: 'session-summary' }, process.env.JWT_SECRET, { expiresIn: 60 })}` },
      body: JSON.stringify({ sessionId: String(sessionId) }),
    }).catch(e => console.error('❌ [SUMMARY] trigger failed:', e.message));

  const nameOf = async (userId) =>
    (await (await getDb()).collection('users').findOne({ user_id: userId }, { projection: { full_name: 1 } }))?.full_name || 'Someone';

  // Best-effort push for when the other person's app is in the background or closed. The OS shows
  // title/body; the app reads data.type (call_missed also stops a ringing call screen, see main.dart).
  const push = async (userId, title, body, data, channelId = 'alerts') => {
    try {
      if (!admin.apps.length) return;
      const u = await (await getDb()).collection('users').findOne({ user_id: userId }, { projection: { fcm_token: 1 } });
      if (!u?.fcm_token) return;
      await admin.messaging().send({
        token: u.fcm_token,
        notification: { title, body },
        data: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, String(v ?? '')])),
        android: { priority: 'high', notification: { channelId, defaultSound: true } },
        apns: { headers: { 'apns-priority': '10', 'apns-push-type': 'alert' }, payload: { aps: { sound: 'default', 'content-available': 1 } } },
      });
    } catch (e) { console.error(`❌ [PUSH] ${data.type} to ${userId}:`, e.message); }
  };
  // ── iPhone VoIP push (PushKit): rings with the native call screen even when the app is closed.
  // FCM can't send these, so they go straight to Apple with the APNs .p8 key (APNS_* in .env).
  let apnsJwt = { token: '', at: 0 };
  const apnsAuth = () => {
    if (Date.now() - apnsJwt.at > 45 * 60 * 1000) { // Apple wants the token refreshed within 20–60 min
      apnsJwt = { at: Date.now(), token: jwt.sign({ iss: process.env.APNS_TEAM_ID }, fs.readFileSync(process.env.APNS_KEY_PATH), { algorithm: 'ES256', keyid: process.env.APNS_KEY_ID }) };
    }
    return apnsJwt.token;
  };
  const apnsSend = (host, deviceToken, payload) => new Promise((resolve) => {
    // family 4: this VPS has no IPv6 route; Node sometimes picks Apple's IPv6 address and times out
    const client = http2.connect(`https://${host}`, { family: 4 });
    client.on('error', (e) => resolve({ status: 0, reason: e.message }));
    const req = client.request({
      ':method': 'POST', ':path': `/3/device/${deviceToken}`, authorization: `bearer ${apnsAuth()}`,
      'apns-push-type': 'voip', 'apns-topic': `${process.env.APNS_BUNDLE_ID}.voip`, 'apns-priority': '10',
      'apns-expiration': String(Math.floor(Date.now() / 1000) + 45),
    });
    let status = 0, body = '';
    req.on('response', (h) => { status = h[':status']; });
    req.setEncoding('utf8');
    req.on('data', (d) => { body += d; });
    req.on('end', () => { client.close(); resolve({ status, reason: body ? JSON.parse(body).reason : '' }); });
    req.on('error', (e) => { client.close(); resolve({ status: 0, reason: e.message }); });
    req.end(JSON.stringify(payload));
  });
  // Xcode/dev builds get sandbox tokens, TestFlight/App Store builds production ones: try production first.
  const voipPush = async (deviceToken, payload) => {
    if (!deviceToken || !process.env.APNS_KEY_PATH) return false;
    try {
      let r = await apnsSend('api.push.apple.com', deviceToken, payload);
      if (r.status === 400 && r.reason === 'BadDeviceToken') r = await apnsSend('api.sandbox.push.apple.com', deviceToken, payload);
      if (r.status !== 200) console.error(`❌ [VOIP] ${payload.type}: ${r.status} ${r.reason}`);
      return r.status === 200;
    } catch (e) { console.error('❌ [VOIP]', e.message); return false; }
  };
  // CallKit needs a UUID; derive it from the session id so app, push and server all agree (see call_uuid.dart)
  const callUuid = (sid) => { const h = String(sid).padStart(32, '0').slice(-32); return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`; };

  const missedCall = async (session, callerId) => {
    const receiverId = session.user_id === callerId ? session.astrologer_id : session.user_id;
    const callerName = await nameOf(callerId);
    const sid = String(session._id);
    // Stops the native ringing on an iPhone whose app is closed (the regular push below can't run code there)
    const receiver = await (await getDb()).collection('users').findOne({ user_id: receiverId }, { projection: { voip_token: 1 } });
    if (receiver?.voip_token) voipPush(receiver.voip_token, { type: 'call_missed', uuid: callUuid(sid), session_id: sid, caller_name: callerName });
    await push(receiverId, 'Missed call', `${callerName} tried to call you`,
      { type: 'call_missed', session_id: sid, caller_name: callerName });
  };

  // Sessions that make an astrologer "busy": a live call or chat, or one still ringing. Ones left behind by a
  // dead app (nothing billed for 3 minutes) don't count, so nobody is stuck on Busy.
  const LIVE_MS = 3 * 60 * 1000;
  const BUSY_MSG = 'The astrologer is busy with another consultation. Please try again in a few minutes.';
  const liveSessions = () => {
    const now = Date.now(), fresh = { $gte: new Date(now - LIVE_MS) };
    return { $or: [
      { session_type: CALL_TYPES, status: 'connected', $or: [{ billing_updated_at: fresh }, { start_time: fresh }] },
      { session_type: 'chat', status: 'active', $or: [{ billing_updated_at: fresh }, { start_time: fresh }, { updated_at: fresh }] },
      { session_type: CALL_TYPES, status: 'ringing', updated_at: { $gte: new Date(now - RING_MS) } },
      { session_type: 'chat', status: 'ringing', updated_at: { $gte: new Date(now - CHAT_RING_MS) } },
    ] };
  };

  // Live astrologer status ('online' | 'busy' | 'offline') for every open app: a snapshot on connect, then
  // only the changes. The astrologer list API reads the same map (globalThis: same process as Next).
  // ponytail: a 2s DB poll sees every change (socket, REST, admin panel) in one place; hook events if 2s ever feels slow
  const statuses = new Map();
  globalThis.__astromateStatus = statuses;
  const refreshStatuses = async () => {
    const db = await getDb();
    const [astros, busyIds] = await Promise.all([
      db.collection('users').find({ user_type: 'astrologer', account_status: 'active', verification_status: 'verified' },
        { projection: { user_id: 1, is_online: 1, fcm_token: 1, voip_token: 1 } }).toArray(),
      db.collection('sessions').distinct('astrologer_id', liveSessions()),
    ]);
    const busy = new Set(busyIds), seen = new Set();
    const set = (id, status) => {
      if (statuses.get(id) === status) return;
      statuses.set(id, status);
      io.emit('astrologer_status', { astrologer_id: id, status });
    };
    for (const a of astros) {
      seen.add(a.user_id);
      // same "can ring" rule as the list API: online and has a phone to ring
      set(a.user_id, !(a.is_online && (a.fcm_token || a.voip_token)) ? 'offline' : busy.has(a.user_id) ? 'busy' : 'online');
    }
    for (const id of [...statuses.keys()]) if (!seen.has(id)) { set(id, 'offline'); statuses.delete(id); }
  };
  setInterval(() => refreshStatuses().catch((e) => console.error('❌ [STATUS] refresh error:', e)), 2000);

  // Booking reminders: ~1 hour before a confirmed puja / mantra jaap / consultation, the customer and
  // the assigned pandit or astrologer get an app alert (also saved to their in-app Notifications list).
  // reminder_sent_at is claimed first so two sweeps (or a restart) never send it twice.
  const LABEL = { puja: 'Puja', mantra: 'Mantra jaap', consultation: 'Consultation' };
  const remindBookings = async () => {
    const db = await getDb();
    const now = new Date();
    const due = await db.collection('bookings').find({
      status: 'confirmed', reminder_sent_at: { $exists: false }, scheduled_at: { $gt: now, $lte: new Date(now.getTime() + 60 * 60 * 1000) },
    }).limit(100).toArray();
    for (const b of due) {
      const claimed = await db.collection('bookings').updateOne({ _id: b._id, reminder_sent_at: { $exists: false } }, { $set: { reminder_sent_at: now } });
      if (!claimed.modifiedCount) continue;
      const at = new Date(b.scheduled_at).toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Kolkata' });
      const kind = LABEL[b.booking_type] || 'Booking';
      const sendTo = async (userId, forWho, body) => {
        if (!userId) return;
        const title = `${kind} starts at ${at}`;
        const data = { type: 'booking_update', booking_id: b.booking_id, booking_type: b.booking_type, for: forWho };
        await db.collection('notifications').insertOne({ user_id: userId, type: 'booking_update', title, body, data, is_read: false, created_at: now, updated_at: now });
        await push(userId, title, body, data);
      };
      await sendTo(b.customer_id, 'customer', `Reminder: your ${b.service_name || kind.toLowerCase()} starts at ${at}.`);
      await sendTo(b.assigned_to, 'expert', `Reminder: ${b.service_name || kind.toLowerCase()} for ${b.customer_name || 'your customer'} starts at ${at}.`);
    }
  };
  setInterval(() => remindBookings().catch((e) => console.error('❌ [REMINDER] error:', e)), 5 * 60 * 1000);
  // 5-minute accept/start reminders and 15-minute escalation live in the Next app (src/lib/booking-sweep.ts)
  setInterval(() => fetch(`http://127.0.0.1:${port}/api/internal/booking-sweep`, {
    method: 'POST', headers: { authorization: `Bearer ${jwt.sign({ purpose: 'booking-sweep' }, process.env.JWT_SECRET, { expiresIn: 60 })}` },
  }).catch((e) => console.error('❌ [SWEEP] failed:', e.message)), 60 * 1000);

  // End a call that is still ringing: stored as missed, the receiver's phone stops ringing, the caller is told
  const stopRinging = async (session, callerId) => {
    const r = await (await getDb()).collection('sessions').updateOne({ _id: session._id, status: 'ringing' },
      { $set: { status: 'missed', end_reason: 'missed', end_time: new Date(), updated_at: new Date() } });
    if (!r.modifiedCount) return;
    const sid = String(session._id);
    missedCall(session, callerId);
    io.to(roomOf(callerId)).emit('call_rejected', { session_id: sid, reason: 'missed' });
    io.to(roomOf(session.user_id === callerId ? session.astrologer_id : session.user_id)).emit('call_ended', { session_id: sid, ended_by: 'missed' });
  };

  // Socket.IO connection handling
  io.on('connection', (socket) => {
    const me = socket.data.user;
    socket.emit('astrologer_statuses', Object.fromEntries(statuses));
    console.log('🔌 Client connected:', socket.id, me.userId);
    connectedUsers.set(socket.id, { socketId: socket.id, userId: me.userId, userType: me.userType, isOnline: true });
    socket.join(roomOf(me.userId));
    if (me.userType === 'astrologer') socket.join('astrologers');

    // Kept for app compatibility: rooms are already joined from the verified token at connect.
    socket.on('authenticate', () => socket.emit('authenticated', { success: true, userId: me.userId, userType: me.userType }));

    // Handle call initiation
    socket.on('initiate_call', async (data) => {
      try {
        // Support both snake_case and camelCase field names
        const sessionId = data.session_id || data.sessionId;
        const callerId = me.userId;
        let callerName = data.caller_name || data.callerName;
        const callerType = me.userType;
        const callType = data.call_type || data.callType;

        console.log('📞 [CALL] initiate_call received:', JSON.stringify(data, null, 2));

        const db = await getDb();

        // Get call session from unified sessions collection
        const session = await findSession(db, sessionId, { session_type: CALL_TYPES, status: { $in: ['pending', 'initiated', 'ringing'] } });

        if (!isParticipant(session, me.userId)) {
          console.log('❌ [CALL] Session not found:', sessionId);
          socket.emit('call_error', { session_id: sessionId, error: 'Call session not found' });
          return;
        }

        // Receiver already on a call, or their phone is already ringing for someone else → busy,
        // instead of a second call breaking in on the first
        const receiverIdForBusy = callerType === 'customer' ? session.astrologer_id : session.user_id;
        const busy = await db.collection('sessions').findOne({
          _id: { $ne: session._id }, session_type: CALL_TYPES,
          $or: [
            { status: 'connected' },
            { status: 'ringing', updated_at: { $gte: new Date(Date.now() - RING_MS) } },
          ],
          $and: [{ $or: [{ user_id: receiverIdForBusy }, { astrologer_id: receiverIdForBusy }] }],
        });
        // A "connected" call nobody has billed for 3 minutes was left behind by a crash or restart: end it
        // so it can't block the astrologer forever. (Live calls are billed every minute by the customer's app,
        // so a locked screen or a dropped socket on a live call no longer ends it.)
        const lastSign = busy && new Date(busy.billing_updated_at || busy.start_time || busy.updated_at || 0).getTime();
        // ponytail: booking calls are never billed, so they only count as left behind after 2 hours
        const stale = busy && busy.status === 'connected' && Date.now() - lastSign > (busy.session_type === 'booking_call' ? 2 * 60 : 3) * 60 * 1000;
        if (stale) await finishCall(busy, 'disconnected');
        // ...or chatting with another customer
        const inChat = callerType === 'customer' && await db.collection('sessions').findOne(
          { astrologer_id: receiverIdForBusy, user_id: { $ne: callerId }, session_type: 'chat', ...liveSessions() });
        if ((busy && !stale) || inChat) {
          await db.collection('sessions').updateOne({ _id: session._id }, { $set: { status: 'rejected', end_reason: 'busy', end_time: new Date(), updated_at: new Date() } });
          socket.emit('call_rejected', { session_id: sessionId, reason: 'busy' });
          return;
        }

        // Update call status to ringing
        await db.collection('sessions').updateOne(
          { _id: new ObjectId(sessionId) },
          { $set: { status: 'ringing', caller_id: callerId, updated_at: new Date() } }
        );

        // Nobody answered: end the ringing on both sides (the receiver's app may be closed, so it can't time out itself)
        setTimeout(() => stopRinging(session, callerId).catch((e) => console.error('❌ [CALL] ring timeout error:', e)), RING_MS);

        // Determine receiver
        const receiverId = callerType === 'customer' ? session.astrologer_id : session.user_id;
        console.log(`📞 [CALL] Receiver ID: ${receiverId}`);

        // Strip 'user_' prefix for socket room name to avoid double prefix (user_user_...)
        const receiverRoomId = receiverId && receiverId.startsWith('user_')
          ? receiverId.substring(5)
          : receiverId;

        // Get receiver info for push notification (use original ID with prefix)
        const receiver = await db.collection('users').findOne({ user_id: receiverId });

        // Get caller info (customer) for the astrologer to see
        const caller = await db.collection('users').findOne({ user_id: callerId });

        // Get astrologer info for billing and display
        const astrologer = await db.collection('users').findOne({
          user_id: session.astrologer_id,
          user_type: 'astrologer'
        });

        // Free booking call: names as on the booking cards (the customer sees the expert's username), no rate
        const booking = session.session_type === 'booking_call' && await db.collection('bookings').findOne(
          { booking_id: session.booking_id }, { projection: { customer_name: 1, assigned_name: 1, service_name: 1 } });
        if (booking) callerName = (callerId === session.user_id ? booking.customer_name : booking.assigned_name) || callerName;
        const bookingInfo = { booking_id: String(session.booking_id || ''), booking_service: String(booking?.service_name || '') };

        console.log(`📞 [CALL] Receiver FCM token: ${receiver?.fcm_token ? 'EXISTS (' + receiver.fcm_token.substring(0, 20) + '...)' : 'NOT SET'}`);

        // Build astrologer object for billing (needed by ActiveCallScreen)
        const astrologerData = astrologer && !booking ? {
          id: astrologer.user_id,
          user_id: astrologer.user_id,
          full_name: astrologer.full_name || 'Astrologer',
          profile_image: astrologer.profile_image || '',
          call_rate: astrologer.call_rate || 0,
          video_rate: astrologer.video_rate || 0,
          chat_rate: astrologer.chat_rate || 0,
          rating: astrologer.rating || 0,
          skills: astrologer.skills || [],
          is_online: astrologer.is_online || false
        } : null;

        // Build caller object for the receiver to see
        const callerData = caller ? {
          id: caller.user_id,
          user_id: caller.user_id,
          full_name: caller.full_name || callerName || 'Customer',
          profile_image: caller.profile_image || ''
        } : null;

        // Emit incoming call to receiver via socket with all required data
        console.log(`📞 [CALL] Emitting 'incoming_call' to room: user_${receiverRoomId}`);
        io.to(`user_${receiverRoomId}`).emit('incoming_call', {
          // Use snake_case consistently
          session_id: sessionId,
          caller_id: callerId,
          caller_type: callerType,
          call_type: callType,
          caller_name: callerName || caller?.full_name || 'Unknown',
          caller: callerData,
          astrologer: astrologerData,
          rate_per_minute: booking ? 0 : session.rate_per_minute || astrologer?.call_rate || 0,
          ...(booking && bookingInfo),
          timestamp: new Date()
        });
        console.log(`✅ [CALL] incoming_call event emitted to user_${receiverRoomId}`);

        // iPhone with a VoIP token: ring through PushKit (works with the app closed); FCM is the fallback
        const sentVoip = receiver?.voip_token && await voipPush(receiver.voip_token, {
          type: 'incoming_call', uuid: callUuid(sessionId),
          session_id: String(sessionId || ''), caller_id: String(callerId || ''), caller_type: String(callerType || 'customer'),
          caller_name: String(callerName || caller?.full_name || 'Unknown Caller'), call_type: String(callType || 'voice'),
          rate_per_minute: booking ? '0' : String(session?.rate_per_minute || astrologer?.call_rate || 0),
          astrologer: astrologerData ? JSON.stringify(astrologerData) : '',
          ...(booking && bookingInfo),
        });
        if (sentVoip) {
          console.log(`📱 [CALL] VoIP push sent to ${receiverId}`);
        } else if (receiver?.fcm_token) {
          try {
            const displayName = callerName || caller?.full_name || 'Unknown Caller';
            const message = {
              token: receiver.fcm_token,
              // Use data-only message for CallKit to handle properly
              data: {
                type: 'incoming_call',
                session_id: String(sessionId || ''),
                caller_id: String(callerId || ''),
                caller_name: String(displayName),
                caller_type: String(callerType || 'customer'),
                call_type: String(callType || 'voice'),
                rate_per_minute: booking ? '0' : String(session?.rate_per_minute || astrologer?.call_rate || 0),
                // Include astrologer data as JSON string for billing
                astrologer: astrologerData ? JSON.stringify(astrologerData) : '',
                ...(booking && bookingInfo),
                // Required fields for flutter_callkit_incoming
                nameCaller: String(booking?.service_name ? `${displayName} · ${booking.service_name}` : displayName),
                appName: 'Astromate',
                handle: String(callerId || ''),
                avatar: '',
                duration: '45000',
                textAccept: 'Accept',
                textDecline: 'Decline',
                missedCallNotification: 'true',
                isVideo: String(callType === 'video')
              },
              android: {
                priority: 'high',
                ttl: 45000 // matches ring duration; data-only so the app shows one full-screen call UI
              },
              apns: {
                payload: {
                  aps: {
                    alert: {
                      title: `Incoming ${callType || 'voice'} call`,
                      body: `${displayName} is calling you`
                    },
                    sound: 'default',
                    badge: 1,
                    'content-available': 1,
                    'mutable-content': 1
                  }
                },
                headers: {
                  'apns-priority': '10',
                  'apns-push-type': 'alert',
                  'apns-expiration': String(Math.floor(Date.now() / 1000) + 45) // 45 seconds
                }
              }
            };

            await admin.messaging().send(message);
            console.log(`📱 [CALL] FCM push notification sent to ${receiverId}`);
          } catch (fcmError) {
            console.error('❌ [CALL] FCM notification error:', fcmError.message);
          }
        } else {
          console.log('⚠️ [CALL] No FCM token for receiver, push notification not sent');
        }

      } catch (error) {
        console.error('❌ [CALL] initiate_call error:', error);
        socket.emit('call_error', { session_id: data?.session_id || data?.sessionId, error: 'Failed to initiate call' });
      }
    });

    // Handle call answer
    socket.on('answer_call', async (data) => {
      try {
        // Support both snake_case and camelCase
        const sessionId = data.session_id || data.sessionId;
        console.log('✅ [CALL] answer_call received:', JSON.stringify(data, null, 2));

        const db = await getDb();

        // IDEMPOTENCY: Atomically update only if session is still in 'ringing' or 'initiated' state
        // This prevents duplicate processing when answer_call is sent multiple times
        const startTime = new Date();
        if (!ObjectId.isValid(sessionId)) return;
        const result = await db.collection('sessions').findOneAndUpdate(
          {
            _id: new ObjectId(sessionId),
            $or: [{ user_id: me.userId }, { astrologer_id: me.userId }],
            session_type: CALL_TYPES,
            status: { $in: ['ringing', 'initiated'] }  // Only update if not already connected
          },
          {
            $set: { status: 'connected', start_time: startTime, updated_at: new Date() }
          },
          { returnDocument: 'after' }
        );

        const session = result;

        if (!session) {
          // Check if session exists but is already connected (duplicate answer_call)
          const existingSession = await db.collection('sessions').findOne({
            _id: new ObjectId(sessionId),
            session_type: CALL_TYPES
          });

          if (existingSession && existingSession.status === 'connected') {
            console.log('⚠️ [CALL] answer_call ignored - session already connected (duplicate):', sessionId);
            return; // Silently ignore duplicate
          }

          // Answered too late (missed/ended): tell every connection of this user, since the answering
          // socket is often a fresh one from an app just woken by CallKit, so its screen and CallKit close
          console.log('❌ [CALL] answer_call for a call no longer ringing:', sessionId, existingSession?.status);
          if (isParticipant(existingSession, me.userId)) {
            io.to(roomOf(me.userId)).emit('call_error', { session_id: sessionId, error: 'This call has already ended' });
            io.to(roomOf(me.userId)).emit('call_ended', { session_id: sessionId, ended_by: existingSession.status || 'ended' });
          }
          return;
        }


        // Find the caller (initiator) to notify them: the customer, or on a booking call either side
        const callerId = session.caller_id || session.user_id;
        // Strip 'user_' prefix to avoid double prefix in room name
        const callerRoomId = callerId?.startsWith('user_')
          ? callerId.substring(5)
          : callerId;
        console.log(`✅ [CALL] Notifying caller ${callerId} that call was answered`);

        // Emit call_answered to the caller so they can start WebRTC offer
        io.to(`user_${callerRoomId}`).emit('call_answered', {
          session_id: sessionId,
          start_time: startTime
        });

        console.log(`✅ [CALL] call_answered emitted to user_${callerRoomId}`);

      } catch (error) {
        console.error('❌ [CALL] answer_call error:', error);
        socket.emit('call_error', { session_id: data?.session_id || data?.sessionId, error: 'Failed to answer call' });
      }
    });

    // Handle call rejection
    socket.on('reject_call', async (data) => {
      try {
        // Support both snake_case and camelCase
        const sessionId = data.session_id || data.sessionId;
        const reason = data.reason;
        console.log('❌ [CALL] reject_call received:', JSON.stringify(data, null, 2));

        const db = await getDb();

        // Get call session
        const session = await findSession(db, sessionId, { session_type: CALL_TYPES, status: { $in: ['pending', 'initiated', 'ringing'] } });

        if (isParticipant(session, me.userId)) {
          // Update call status to rejected
          await db.collection('sessions').updateOne(
            { _id: new ObjectId(sessionId) },
            { $set: { status: 'rejected', end_reason: reason || 'rejected', end_time: new Date(), updated_at: new Date() } }
          );

          // Notify the caller using snake_case
          const callerId = session.caller_id || session.user_id;
          // Strip 'user_' prefix to avoid double prefix in room name
          const callerRoomId = callerId?.startsWith('user_')
            ? callerId.substring(5)
            : callerId;
          io.to(`user_${callerRoomId}`).emit('call_rejected', {
            session_id: sessionId,
            reason: reason || 'Call was rejected'
          });
          console.log(`❌ [CALL] call_rejected emitted to user_${callerRoomId}`);
        }


      } catch (error) {
        console.error('❌ [CALL] reject_call error:', error);
      }
    });

    // Handle call end
    socket.on('end_call', async (data) => {
      try {
        // Support both snake_case and camelCase
        const sessionId = data.session_id || data.sessionId;
        const endedBy = me.userId;
        console.log('📴 [CALL] end_call received:', JSON.stringify(data, null, 2));

        const db = await getDb();

        // Get call session
        const session = await findSession(db, sessionId, { session_type: CALL_TYPES });

        if (isParticipant(session, me.userId)) {
          // Hung up before it was answered: the other phone may still be ringing with the app closed
          if (['pending', 'initiated', 'ringing'].includes(session.status)) missedCall(session, me.userId);
          // Update call status to completed
          // A late hang-up must not turn a missed/rejected call into "completed"
          await db.collection('sessions').updateOne(
            { _id: new ObjectId(sessionId), status: { $nin: ['missed', 'rejected', 'cancelled', 'completed'] } },
            { $set: { status: 'completed', end_time: new Date(), updated_at: new Date() } }
          );
          sessionSummary(sessionId);

          // Notify both parties using snake_case
          const userId = session.user_id;
          const astrologerId = session.astrologer_id;

          // Strip 'user_' prefix to avoid double prefix in room names
          const userRoomId = userId?.startsWith('user_')
            ? userId.substring(5)
            : userId;
          const astrologerRoomId = astrologerId?.startsWith('user_')
            ? astrologerId.substring(5)
            : astrologerId;

          io.to(`user_${userRoomId}`).emit('call_ended', { session_id: sessionId, ended_by: endedBy });
          io.to(`user_${astrologerRoomId}`).emit('call_ended', { session_id: sessionId, ended_by: endedBy });
          console.log(`📴 [CALL] call_ended emitted to both parties`);
        }


      } catch (error) {
        console.error('❌ [CALL] end_call error:', error);
      }
    });

    // WebRTC signalling relay — only between the two participants of a live call session
    const relay = (event, payloadKey) => socket.on(event, async (data) => {
      try {
        const { sessionId, targetUserId } = data || {};
        const session = await findSession(await getDb(), sessionId, { session_type: CALL_TYPES });
        if (!isParticipant(session, me.userId) || !isParticipant(session, targetUserId) || targetUserId === me.userId) return;
        io.to(roomOf(targetUserId)).emit(event, { sessionId, [payloadKey]: data[payloadKey], fromUserId: me.userId });
      } catch (error) {
        console.error(`❌ [WEBRTC] ${event} relay error:`, error);
      }
    });
    relay('webrtc_offer', 'offer');
    relay('webrtc_answer', 'answer');
    relay('webrtc_ice_candidate', 'candidate');

    // Handle chat initiation (customer requesting chat with astrologer)
    socket.on('initiate_chat', async (data) => {
      try {
        const { astrologerId } = data;
        const userInfo = connectedUsers.get(socket.id);
        const userId = userInfo?.userId;
        const userType = userInfo?.userType;

        console.log(`💬 [CHAT] initiate_chat received: userId=${userId}, astrologerId=${astrologerId}, userType=${userType}`);

        // Only customers can initiate chat
        if (!userId || userType !== 'customer') {
          console.log('❌ [CHAT] Only customers can initiate chat');
          socket.emit('chat_error', { error: 'Only customers can initiate chat sessions' });
          return;
        }

        const db = await getDb();

        // Get user details
        const user = await db.collection('users').findOne({ user_id: userId });
        if (!user) {
          console.log(`❌ [CHAT] User not found: ${userId}`);
          socket.emit('chat_error', { error: 'User not found' });
          return;
        }

        // Get astrologer details
        const astrologer = await db.collection('users').findOne({
          user_id: astrologerId,
          user_type: 'astrologer',
          account_status: 'active',
          verification_status: 'verified'
        });

        if (!astrologer) {
          console.log(`❌ [CHAT] Astrologer not found: ${astrologerId}`);
          socket.emit('chat_error', { error: 'Astrologer not found' });
          return;
        }

        if (!astrologer.is_online || !(astrologer.fcm_token || astrologer.voip_token || online(astrologerId))) {
          socket.emit('chat_error', { error: 'Astrologer is currently offline' });
          return;
        }

        // On a call, or chatting with another customer → busy (this customer's own open chat is resumed below)
        if (await db.collection('sessions').findOne({ astrologer_id: astrologerId, user_id: { $ne: userId }, ...liveSessions() })) {
          socket.emit('chat_error', { error: BUSY_MSG, code: 'ASTROLOGER_BUSY' });
          return;
        }

        // Check for existing active/pending session
        const existingSession = await db.collection('sessions').findOne({
          session_type: 'chat',
          user_id: userId,
          astrologer_id: astrologerId,
          status: { $in: ['pending', 'active', 'ringing'] }
        });

        if (existingSession) {
          console.log(`💬 [CHAT] Existing session found: ${existingSession._id}, status: ${existingSession.status}`);

          socket.emit('chat_initiated', {
            sessionId: existingSession._id.toString(),
            status: existingSession.status,
            message: 'Session already exists',
            astrologerName: astrologer?.full_name || 'Astrologer',
            astrologerAvatar: astrologer?.profile_picture
          });

          // Strip 'user_' prefix to avoid double prefix in room name
          const astrologerRoomId = astrologerId?.startsWith('user_') ? astrologerId.substring(5) : astrologerId;

          // Not yet accepted: notify the astrologer. 'pending' is what POST /api/chat creates (profile screen
          // flow) — that request used to be silently dropped because only 'ringing' sessions re-notified.
          if (existingSession.status === 'ringing' || existingSession.status === 'pending') {
            if (existingSession.status === 'pending') {
              await db.collection('sessions').updateOne({ _id: existingSession._id, status: 'pending' }, { $set: { status: 'ringing', updated_at: new Date() } });
            }
            // Re-send incoming_chat via socket
            const incomingChatData = {
              sessionId: existingSession._id.toString(),
              userId: userId,
              userName: user.full_name || 'Customer',
              userAvatar: user.profile_picture,
              chatRate: astrologer.chat_rate || 30,
              timestamp: new Date()
            };
            console.log(`💬 [CHAT] Re-emitting incoming_chat to user_${astrologerRoomId}`);
            io.to(`user_${astrologerRoomId}`).emit('incoming_chat', incomingChatData);

            // Re-send FCM push notification
            if (astrologer?.fcm_token) {
              try {
                const displayName = user.full_name || 'Customer';
                const message = {
                  token: astrologer.fcm_token,
                  data: {
                    type: 'incoming_chat',
                    session_id: String(existingSession._id),
                    user_id: String(userId),
                    user_name: String(displayName),
                    user_avatar: String(user.profile_picture || ''),
                    chat_rate: String(astrologer.chat_rate || 30),
                    timestamp: new Date().toISOString()
                  },
                  android: {
                    priority: 'high',
                    ttl: 60000,
                    notification: {
                      channelId: 'chat_requests',
                      priority: 'high',
                      defaultSound: true,
                      defaultVibrateTimings: true,
                      visibility: 'public',
                      title: 'New Chat Request',
                      body: `${displayName} wants to chat with you`
                    }
                  },
                  apns: {
                    payload: {
                      aps: {
                        alert: {
                          title: 'New Chat Request',
                          body: `${displayName} wants to chat with you`
                        },
                        sound: 'default',
                        badge: 1,
                        'content-available': 1,
                        'mutable-content': 1
                      }
                    },
                    headers: {
                      'apns-priority': '10',
                      'apns-push-type': 'alert'
                    }
                  }
                };

                await admin.messaging().send(message);
                console.log(`📱 [CHAT] FCM re-notification sent to astrologer ${astrologerId}`);
              } catch (fcmError) {
                console.error('❌ [CHAT] FCM re-notification error:', fcmError.message);
              }
            }
          }

          // If session is active, notify astrologer to open chat
          if (existingSession.status === 'active') {
            io.to(`user_${astrologerRoomId}`).emit('chat_resumed', {
              sessionId: existingSession._id.toString(),
              userId: userId,
              userName: user.full_name || 'Customer'
            });
            console.log(`💬 [CHAT] Notified astrologer to resume chat (room: user_${astrologerRoomId})`);
          }

          return;
        }

        // Create new chat session with 'ringing' status
        const sessionId = new ObjectId();
        const chatSession = {
          _id: sessionId,
          session_type: 'chat',
          user_id: userId,
          astrologer_id: astrologerId,
          status: 'ringing',
          rate_per_minute: astrologer.chat_rate || 30,
          start_time: null,
          end_time: null,
          duration_minutes: 0,
          total_amount: 0,
          last_message: null,
          last_message_time: null,
          user_unread_count: 0,
          astrologer_unread_count: 0,
          billing_updated_at: null,
          created_at: new Date(),
          updated_at: new Date()
        };

        await db.collection('sessions').insertOne(chatSession);
        console.log(`💬 [CHAT] Session created: ${sessionId}`);


        // Prepare incoming chat data for astrologer
        const incomingChatData = {
          sessionId: sessionId.toString(),
          userId: userId,
          userName: user.full_name || 'Customer',
          userAvatar: user.profile_picture,
          chatRate: astrologer.chat_rate || 30,
          timestamp: new Date()
        };

        // Notify astrologer via socket
        // Strip 'user_' prefix to avoid double prefix in room name
        const astrologerRoomId = astrologerId?.startsWith('user_') ? astrologerId.substring(5) : astrologerId;
        console.log(`💬 [CHAT] Emitting incoming_chat to user_${astrologerRoomId}`);
        io.to(`user_${astrologerRoomId}`).emit('incoming_chat', incomingChatData);

        // Unanswered request expires (same 60s the apps count down). Without this it stayed open and a
        // late accept pulled the customer into a chat they had given up on, and started billing.
        setTimeout(async () => {
          try {
            const r = await db.collection('sessions').updateOne(
              { _id: sessionId, status: { $in: ['ringing', 'pending'] } },
              { $set: { status: 'missed', end_reason: 'missed', end_time: new Date(), updated_at: new Date() } });
            if (!r.modifiedCount) return;
            io.to(roomOf(userId)).emit('chat_rejected', { sessionId: sessionId.toString(), reason: 'missed' });
          } catch (e) { console.error('❌ [CHAT] request timeout error:', e); }
        }, CHAT_RING_MS);

        // Send FCM push notification to astrologer for incoming chat
        // This ensures they receive notification even if app is in background
        if (astrologer?.fcm_token) {
          try {
            const displayName = user.full_name || 'Customer';
            const message = {
              token: astrologer.fcm_token,
              data: {
                type: 'incoming_chat',
                session_id: String(sessionId),
                user_id: String(userId),
                user_name: String(displayName),
                user_avatar: String(user.profile_picture || ''),
                chat_rate: String(astrologer.chat_rate || 30),
                timestamp: new Date().toISOString()
              },
              android: {
                priority: 'high',
                ttl: 60000, // 60 seconds TTL
                notification: {
                  channelId: 'chat_requests',
                  priority: 'high',
                  defaultSound: true,
                  defaultVibrateTimings: true,
                  visibility: 'public',
                  title: 'New Chat Request',
                  body: `${displayName} wants to chat with you`
                }
              },
              apns: {
                payload: {
                  aps: {
                    alert: {
                      title: 'New Chat Request',
                      body: `${displayName} wants to chat with you`
                    },
                    sound: 'default',
                    badge: 1,
                    'content-available': 1,
                    'mutable-content': 1
                  }
                },
                headers: {
                  'apns-priority': '10',
                  'apns-push-type': 'alert'
                }
              }
            };

            await admin.messaging().send(message);
            console.log(`📱 [CHAT] FCM push notification sent to astrologer ${astrologerId}`);
          } catch (fcmError) {
            console.error('❌ [CHAT] FCM notification error:', fcmError.message);
          }
        } else {
          console.log('⚠️ [CHAT] No FCM token for astrologer, push notification not sent');
        }

        // Confirm to customer
        socket.emit('chat_initiated', {
          sessionId: sessionId.toString(),
          status: 'ringing',
          astrologerName: astrologer.full_name,
          astrologerAvatar: astrologer.profile_picture,
          chatRate: astrologer.chat_rate || 30
        });

        console.log(`✅ [CHAT] Chat request sent from ${user.full_name} to ${astrologer.full_name}`);

      } catch (error) {
        console.error('❌ [CHAT] initiate_chat error:', error);
        socket.emit('chat_error', { error: 'Failed to initiate chat' });
      }
    });

    // Handle chat acceptance (astrologer accepting chat request)
    socket.on('accept_chat', async (data) => {
      try {
        const { sessionId } = data;
        const userInfo = connectedUsers.get(socket.id);
        const astrologerId = userInfo?.userId;

        console.log(`✅ [CHAT] accept_chat received: sessionId=${sessionId}, astrologerId=${astrologerId}`);

        if (!sessionId) {
          socket.emit('chat_error', { error: 'Session ID required' });
          return;
        }

        const db = await getDb();

        // Get session - accept both 'ringing' and 'pending' status
        const session = await db.collection('sessions').findOne({
          _id: new ObjectId(sessionId),
          session_type: 'chat',
          status: { $in: ['ringing', 'pending'] }
        });

        if (!session) {
          console.log(`❌ [CHAT] Session not found or already processed: ${sessionId}`);
          // Log more details for debugging
          const anySession = await db.collection('sessions').findOne({ _id: new ObjectId(sessionId) });
          if (anySession) {
            console.log(`❌ [CHAT] Session exists but has status: ${anySession.status}, type: ${anySession.session_type}`);
          }
          socket.emit('chat_error', { error: 'Chat session not found or already processed' });
          return;
        }

        console.log(`💬 [CHAT] Found session: status=${session.status}, astrologer_id=${session.astrologer_id}`);

        // Verify astrologer is the one receiving this chat
        if (session.astrologer_id !== astrologerId) {
          console.log(`❌ [CHAT] Unauthorized: session.astrologer_id=${session.astrologer_id}, astrologerId=${astrologerId}`);
          socket.emit('chat_error', { error: 'Unauthorized to accept this chat' });
          return;
        }

        // Update session to active
        await db.collection('sessions').updateOne(
          { _id: new ObjectId(sessionId) },
          {
            $set: {
              status: 'active',
              start_time: new Date(),
              updated_at: new Date()
            }
          }
        );

        // Get astrologer name for notification
        const astrologer = await db.collection('users').findOne({ user_id: astrologerId });

        console.log(`✅ [CHAT] Chat accepted: ${sessionId} by ${astrologer?.full_name}`);

        // Notify customer that chat was accepted
        const chatAcceptedData = {
          sessionId,
          astrologerId,
          astrologerName: astrologer?.full_name || 'Astrologer'
        };

        // Strip 'user_' prefix to avoid double prefix in room name
        const userRoomId = session.user_id?.startsWith('user_') ? session.user_id.substring(5) : session.user_id;
        io.to(`user_${userRoomId}`).emit('chat_accepted', chatAcceptedData);
        socket.emit('chat_accepted', { sessionId, userId: session.user_id });
        // Customer may have switched apps while waiting
        if (!online(session.user_id)) {
          push(session.user_id, `${chatAcceptedData.astrologerName} accepted your chat`, 'Tap to start chatting',
            { type: 'chat_accepted', session_id: sessionId });
        }

        console.log(`✅ [CHAT] chat_accepted emitted to user_${userRoomId}`);

      } catch (error) {
        console.error('❌ [CHAT] accept_chat error:', error);
        socket.emit('chat_error', { error: 'Failed to accept chat' });
      }
    });

    // Handle chat rejection (astrologer rejecting chat request)
    socket.on('reject_chat', async (data) => {
      try {
        const { sessionId, reason = 'busy' } = data;
        const userInfo = connectedUsers.get(socket.id);
        const astrologerId = userInfo?.userId;

        console.log(`❌ [CHAT] reject_chat received: sessionId=${sessionId}, astrologerId=${astrologerId}`);

        if (!sessionId) {
          socket.emit('chat_error', { error: 'Session ID required' });
          return;
        }

        const db = await getDb();

        // Get session - accept both 'ringing' and 'pending' status
        const session = await db.collection('sessions').findOne({
          _id: new ObjectId(sessionId),
          session_type: 'chat',
          status: { $in: ['ringing', 'pending'] }
        });

        if (!session) {
          console.log(`❌ [CHAT] Session not found or already processed: ${sessionId}`);
          socket.emit('chat_error', { error: 'Chat session not found or already processed' });
          return;
        }

        // Verify astrologer is the one receiving this chat
        if (session.astrologer_id !== astrologerId) {
          socket.emit('chat_error', { error: 'Unauthorized to reject this chat' });
          return;
        }

        // Update session to rejected
        await db.collection('sessions').updateOne(
          { _id: new ObjectId(sessionId) },
          {
            $set: {
              status: 'rejected',
              rejection_reason: reason,
              updated_at: new Date()
            }
          }
        );

        // Get astrologer name for notification
        const astrologer = await db.collection('users').findOne({ user_id: astrologerId });

        console.log(`❌ [CHAT] Chat rejected: ${sessionId} by ${astrologer?.full_name}, reason: ${reason}`);

        // Notify customer that chat was rejected
        const chatRejectedData = {
          sessionId,
          reason,
          astrologerName: astrologer?.full_name || 'Astrologer'
        };

        // Strip 'user_' prefix to avoid double prefix in room name
        const userRoomId = session.user_id?.startsWith('user_') ? session.user_id.substring(5) : session.user_id;
        io.to(`user_${userRoomId}`).emit('chat_rejected', chatRejectedData);

        // Send confirmation to astrologer (different event name to avoid showing rejection message)
        socket.emit('chat_reject_success', { sessionId, success: true });

        console.log(`❌ [CHAT] chat_rejected emitted to user_${userRoomId}`);

      } catch (error) {
        console.error('❌ [CHAT] reject_chat error:', error);
        socket.emit('chat_error', { error: 'Failed to reject chat' });
      }
    });

    // Handle joining a chat session room
    socket.on('join_chat_session', async (data) => {
      try {
        const { sessionId } = data;
        const userInfo = connectedUsers.get(socket.id);

        if (!sessionId) {
          socket.emit('chat_error', { error: 'Session ID required' });
          return;
        }

        console.log(`🏠 [CHAT] User ${userInfo?.userId} joining chat session: ${sessionId}`);

        const session = await findSession(await getDb(), sessionId, { session_type: 'chat' });
        if (!isParticipant(session, me.userId)) {
          socket.emit('chat_error', { error: 'Chat session not found' });
          return;
        }

        // Join the socket room for this chat session
        socket.join(`chat_${sessionId}`);

        // Store current chat session in socket data
        socket.chatSessionId = sessionId;

        socket.emit('joined_chat_session', { sessionId, success: true });
        console.log(`✅ [CHAT] User ${userInfo?.userId} joined chat room: chat_${sessionId}`);

      } catch (error) {
        console.error('❌ [CHAT] join_chat_session error:', error);
        socket.emit('chat_error', { error: 'Failed to join chat session' });
      }
    });

    // Handle leaving a chat session room
    socket.on('leave_chat_session', async (data) => {
      try {
        const { sessionId } = data;
        const userInfo = connectedUsers.get(socket.id);

        if (!sessionId) {
          return;
        }

        console.log(`🚪 [CHAT] User ${userInfo?.userId} leaving chat session: ${sessionId}`);

        // Leave the socket room
        socket.leave(`chat_${sessionId}`);
        socket.chatSessionId = null;

        socket.emit('left_chat_session', { sessionId, success: true });

      } catch (error) {
        console.error('❌ [CHAT] leave_chat_session error:', error);
      }
    });

    // Handle ending a chat session
    socket.on('end_chat_session', async (data) => {
      try {
        const { chatSessionId } = data;
        const userInfo = connectedUsers.get(socket.id);

        if (!chatSessionId) {
          socket.emit('chat_error', { error: 'Chat session ID required' });
          return;
        }

        console.log(`🔚 [CHAT] Ending chat session: ${chatSessionId} by ${userInfo?.userId}`);

        const db = await getDb();

        // Get session from database
        const session = await findSession(db, chatSessionId, { session_type: 'chat' });

        if (!isParticipant(session, me.userId)) {
          socket.emit('chat_error', { error: 'Chat session not found' });
          return;
        }

        // Calculate final duration and amount
        const endTime = new Date();
        const startTime = new Date(session.start_time);
        const durationMs = endTime - startTime;
        const durationMinutes = Math.ceil(durationMs / 60000);
        const totalAmount = durationMinutes * (session.rate_per_minute || 0);

        // Only mark the session ended. Billing totals belong to the customer's billing
        // calls (PATCH /api/sessions, /api/sessions/[id]/end) — writing total_amount here
        // made the customer's final end call charge the difference a second time.
        await db.collection('sessions').updateOne(
          { _id: new ObjectId(chatSessionId), status: { $ne: 'completed' } },
          { $set: { status: 'completed', end_time: endTime, updated_at: endTime } }
        );
        sessionSummary(chatSessionId);


        // Notify both users that chat has ended
        const chatEndedData = {
          sessionId: chatSessionId,
          status: 'completed',
          endTime: endTime.toISOString(),
          durationMinutes,
          totalAmount,
          endedBy: userInfo?.userId
        };

        // Emit to chat room
        io.to(`chat_${chatSessionId}`).emit('chat_ended', chatEndedData);

        // Also emit to individual users
        // Strip 'user_' prefix to avoid double prefix in room name
        const userRoomId = session.user_id?.startsWith('user_') ? session.user_id.substring(5) : session.user_id;
        const astrologerRoomId = session.astrologer_id?.startsWith('user_') ? session.astrologer_id.substring(5) : session.astrologer_id;
        io.to(`user_${userRoomId}`).emit('chat_ended', chatEndedData);
        io.to(`user_${astrologerRoomId}`).emit('chat_ended', chatEndedData);

        console.log(`✅ [CHAT] Chat session ${chatSessionId} ended. Duration: ${durationMinutes} min, Amount: ₹${totalAmount}`);

      } catch (error) {
        console.error('❌ [CHAT] end_chat_session error:', error);
        socket.emit('chat_error', { error: 'Failed to end chat session' });
      }
    });

    // Handle chat messages (supports both old and new format)
    socket.on('send_message', async (data) => {
      try {
        const userInfo = connectedUsers.get(socket.id);

        // Support both formats: new (sessionId, content) and old (consultationId, message)
        const sessionId = data.sessionId || data.consultationId;
        const content = data.content || data.message || '';
        const messageType = data.messageType || data.type || 'text';
        const imageUrl = data.imageUrl || data.image_url || null;
        const senderId = me.userId;

        // For text messages, content is required. For image messages, imageUrl is required.
        if (!sessionId) {
          socket.emit('chat_error', { error: 'Session ID is required' });
          return;
        }

        if (messageType === 'text' && !content) {
          socket.emit('chat_error', { error: 'Content is required for text messages' });
          return;
        }

        if (messageType === 'image' && !imageUrl) {
          socket.emit('chat_error', { error: 'Image URL is required for image messages' });
          return;
        }

        const logContent = messageType === 'image' ? `[Image: ${imageUrl}]` : content.substring(0, 50);
        console.log(`💬 [CHAT] Message in session ${sessionId} from ${senderId}: ${logContent}...`);

        const db = await getDb();

        // Get session to find the other participant
        const session = await findSession(db, sessionId, { session_type: 'chat', status: 'active' });

        if (!isParticipant(session, senderId)) {
          socket.emit('chat_error', { error: 'Chat session not found or not active' });
          return;
        }

        // Determine receiver based on sender
        const senderType = senderId === session.user_id ? 'user' : 'astrologer';

        // Create message object
        const messageId = `msg_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
        const timestamp = new Date();

        const messageData = {
          id: messageId,
          chat_session_id: sessionId,
          sender_id: senderId,
          sender_name: userInfo?.userType === 'astrologer' ? 'Astrologer' : 'Customer',
          sender_type: senderType,
          type: messageType,
          content: content,
          image_url: imageUrl,
          is_read: false,
          timestamp: timestamp.toISOString()
        };

        // Save message to database
        await db.collection('chat_messages').insertOne({
          ...messageData,
          _id: new ObjectId(),
          created_at: timestamp
        });

        // Update session's last message
        const lastMessagePreview = messageType === 'image' ? '📷 Image' : content;
        await db.collection('sessions').updateOne(
          { _id: new ObjectId(sessionId) },
          {
            $set: {
              last_message: lastMessagePreview,
              last_message_time: timestamp,
              updated_at: timestamp
            },
            $inc: {
              [senderType === 'user' ? 'astrologer_unread_count' : 'user_unread_count']: 1
            }
          }
        );


        // Emit 'new_message' to chat room (excluding sender to prevent duplicate)
        // Using socket.to() instead of io.to() excludes the sender
        socket.to(`chat_${sessionId}`).emit('new_message', messageData);

        // Receiver not looking at this chat (app in background/closed): push it
        const receiverId = senderId === session.user_id ? session.astrologer_id : session.user_id;
        const chatRoom = io.sockets.adapter.rooms.get(`chat_${sessionId}`);
        const receiverSockets = io.sockets.adapter.rooms.get(roomOf(receiverId)) || new Set();
        if (![...receiverSockets].some((sid) => chatRoom?.has(sid))) {
          const senderName = await nameOf(senderId);
          push(receiverId, senderName, messageType === 'image' ? '📷 Photo' : content.slice(0, 120),
            { type: 'new_message', session_id: sessionId, sender_id: senderId, sender_name: senderName }, 'chat_messages');
        }

        // Send confirmation back to sender with the message data
        // This allows sender to add the message to their UI
        socket.emit('message_sent', {
          sessionId,
          messageId,
          message: messageData,
          timestamp: timestamp.toISOString()
        });

        console.log(`✅ [CHAT] Message sent to chat_${sessionId} (receiver only)`);

      } catch (error) {
        console.error('❌ [CHAT] send_message error:', error);
        socket.emit('chat_error', { error: 'Failed to send message' });
      }
    });

    // Handle typing indicators (supports both old and new format)
    socket.on('typing_start', async (data) => {
      try {
        const userInfo = connectedUsers.get(socket.id);
        const sessionId = data.sessionId || data.consultationId;
        const senderId = me.userId;

        if (!sessionId) return;

        const db = await getDb();

        // Get session to find the other participant
        const session = await db.collection('sessions').findOne({
          _id: new ObjectId(sessionId)
        });


        if (session) {
          const receiverId = senderId === session.user_id ? session.astrologer_id : session.user_id;

          // Emit to chat room and receiver - use 'customer' as default
          io.to(`chat_${sessionId}`).emit('typing_start', {
            chatSessionId: sessionId,
            userId: senderId,
            userType: userInfo?.userType || 'customer'
          });
          // Strip 'user_' prefix to avoid double prefix in room name
          const receiverRoomId = receiverId?.startsWith('user_') ? receiverId.substring(5) : receiverId;
          io.to(`user_${receiverRoomId}`).emit('typing_start', {
            chatSessionId: sessionId,
            userId: senderId,
            userType: userInfo?.userType || 'customer'
          });
        }
      } catch (error) {
        console.error('❌ [CHAT] typing_start error:', error);
      }
    });

    socket.on('typing_stop', async (data) => {
      try {
        const userInfo = connectedUsers.get(socket.id);
        const sessionId = data.sessionId || data.consultationId;
        const senderId = me.userId;

        if (!sessionId) return;

        const db = await getDb();

        // Get session to find the other participant
        const session = await db.collection('sessions').findOne({
          _id: new ObjectId(sessionId)
        });


        if (session) {
          const receiverId = senderId === session.user_id ? session.astrologer_id : session.user_id;

          // Emit to chat room and receiver - use 'customer' as default
          io.to(`chat_${sessionId}`).emit('typing_stop', {
            chatSessionId: sessionId,
            userId: senderId,
            userType: userInfo?.userType || 'customer'
          });
          // Strip 'user_' prefix to avoid double prefix in room name
          const receiverRoomId = receiverId?.startsWith('user_') ? receiverId.substring(5) : receiverId;
          io.to(`user_${receiverRoomId}`).emit('typing_stop', {
            chatSessionId: sessionId,
            userId: senderId,
            userType: userInfo?.userType || 'customer'
          });
        }
      } catch (error) {
        console.error('❌ [CHAT] typing_stop error:', error);
      }
    });

    // Handle disconnection
    socket.on('disconnect', (reason) => {
      console.log('🔌 Client disconnected:', socket.id, 'Reason:', reason);
      // Clean up user from connected users map to prevent memory leak
      connectedUsers.delete(socket.id);
      // Caller's app closed or lost its connection while ringing → stop the other phone ringing (no ghost call)
      setTimeout(async () => {
        try {
          if (online(me.userId)) return;
          const ringing = await (await getDb()).collection('sessions').find({ session_type: CALL_TYPES, status: 'ringing', caller_id: me.userId }).toArray();
          for (const s of ringing) await stopRinging(s, me.userId);
        } catch (e) { console.error('❌ [CALL] caller-gone cleanup error:', e); }
      }, CALLER_GONE_MS);
      // Dropped mid-call and not back within the grace period → end the call for the other side
      setTimeout(async () => {
        try {
          if (online(me.userId)) return;
          const live = await (await getDb()).collection('sessions').find({ session_type: CALL_TYPES, status: 'connected', $or: [{ user_id: me.userId }, { astrologer_id: me.userId }] }).toArray();
          for (const s of live) await finishCall(s, 'disconnected');
        } catch (e) { console.error('❌ [CALL] drop cleanup error:', e); }
      }, DROP_GRACE_MS);
    });

    // Error handling
    socket.on('error', (error) => {
      console.error('🚨 Socket error:', error);
    });
  });

  // Start the server
  // BIND_HOST=127.0.0.1 in production: only Apache (same machine) can reach it
  const bindHost = process.env.BIND_HOST || hostname;
  httpServer.listen(port, bindHost, (err) => {
    if (err) throw err;
    console.log(`🚀 Server ready on http://${bindHost}:${port}`);
    console.log(`📡 Socket.IO ready for real-time connections`);

    // Signal PM2 that app is ready (for graceful reload)
    if (process.send) {
      process.send('ready');
    }
  });

  // Graceful shutdown handler
  const gracefulShutdown = (signal) => {
    console.log(`\n${signal} received. Starting graceful shutdown...`);

    // Stop accepting new connections
    httpServer.close(() => {
      console.log('✅ HTTP server closed');

      // Close all socket connections
      io.close(() => {
        console.log('✅ Socket.IO server closed');

        // Close database connections (already handled by DatabaseService)
        console.log('✅ Graceful shutdown complete');
        process.exit(0);
      });
    });

    // Force shutdown after 10 seconds if graceful shutdown hangs
    setTimeout(() => {
      console.error('⚠️ Forced shutdown after timeout');
      process.exit(1);
    }, 10000);
  };

  // Handle shutdown signals
  process.on('SIGTERM', () => gracefulShutdown('SIGTERM'));
  process.on('SIGINT', () => gracefulShutdown('SIGINT'));

  // PM2 graceful reload
  process.on('message', (msg) => {
    if (msg === 'shutdown') {
      gracefulShutdown('PM2 shutdown');
    }
  });
});