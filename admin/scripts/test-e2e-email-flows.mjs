// End-to-end check of the account + astrologer-approval flows WITH the real emails, against a running server.
// StackMail has no plus-addresses, so the test customer IS contact@astromate.online and the test astrologer IS
// support@astromate.online; the script reads those and admin@ over IMAP to prove each email really arrived.
// Refuses to run if a real account already uses either address. Cleans up users and test mails.
//
// Run on the server, from admin/, piping the mailbox passwords in so they never land on disk there:
//   (local) grep astromate.online _context/mail-passwords.txt | ssh vps 'cd /var/www/html/astromate/admin && MAILBOXES=/dev/stdin node scripts/test-e2e-email-flows.mjs'
// MAILBOXES = "address password" lines (needs contact@, support@ and admin@). Mail is read from StackMail (IMAP_HOST, default
// imap.stackmail.com). API defaults to http://127.0.0.1:4001/api.
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import fs from 'fs';
import tls from 'tls';
import jwt from 'jsonwebtoken';
import path from 'path';
dotenv.config({ path: '.env', quiet: true });

const { MongoClient } = mongodb;

const API = process.env.API || 'http://127.0.0.1:4001/api';
const DOMAIN = 'astromate.online';
const creds = Object.fromEntries(fs.readFileSync(process.env.MAILBOXES, 'utf8').trim().split('\n').map(l => l.trim().split(/\s+/)));
const TAG = Date.now().toString(36);
const letters = TAG.replace(/\d/g, d => 'abcdefghij'[d]);           // names may only hold letters
const CUST = { name: `Test Cust ${letters}`, email: `contact@${DOMAIN}` };
const ASTRO = { name: `Test Astro ${letters}`, email: `support@${DOMAIN}` };
const PW1 = 'Test@12345', PW2 = 'Newpass@678';

let failures = 0;
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '').slice(0, 300)); if (!cond) failures++; };
const call = async (method, path, token, body) => {
  const r = await fetch(API + path, { method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) }, body: body && JSON.stringify(body) });
  let j; try { j = await r.json(); } catch { j = null; }
  return { s: r.status, j };
};

// ponytail: tiny IMAP client (LOGIN/SELECT/SEARCH/FETCH/STORE) — enough for a test, not a general library
function imap(user) {
  const host = process.env.IMAP_HOST || 'imap.stackmail.com';
  const sock = tls.connect({ host, port: 993, servername: host });
  let buf = '', n = 0, waiting = null;
  sock.on('data', d => { buf += d.toString('latin1'); waiting?.(); });
  const until = re => new Promise((res, rej) => {
    const t = setTimeout(() => rej(new Error('IMAP timeout')), 20000);
    waiting = () => { const m = buf.match(re); if (m) { clearTimeout(t); waiting = null; const out = buf.slice(0, m.index + m[0].length); buf = buf.slice(out.length); res(out); } };
    waiting();
  });
  const cmd = async c => { const tag = `a${++n}`; sock.write(`${tag} ${c}\r\n`); const out = await until(new RegExp(`^${tag} (OK|NO|BAD)[^\\r\\n]*\\r\\n`, 'm')); if (!new RegExp(`^${tag} OK`, 'm').test(out)) throw new Error(`IMAP ${c.split(' ')[0]}: ${out.slice(-200)}`); return out; };
  return {
    async open() { await until(/^\* OK[^\r\n]*\r\n/m); await cmd(`LOGIN "${user}" "${creds[user]}"`); await cmd('SELECT INBOX'); },
    async maxUid() { const out = await cmd('UID SEARCH ALL'); return Math.max(0, ...(out.match(/^\* SEARCH([\d ]*)/m)?.[1] || '').trim().split(/\s+/).filter(Boolean).map(Number)); },
    async find(to, subject) { const out = await cmd(`UID SEARCH TO "${to}" SUBJECT "${subject}"`); return (out.match(/^\* SEARCH([\d ]*)/m)?.[1] || '').trim().split(/\s+/).filter(Boolean); },
    async body(uid) {
      const raw = await cmd(`UID FETCH ${uid} BODY.PEEK[]`);
      return raw.replace(/=\r?\n/g, '').replace(/=([0-9A-F]{2})/g, (_, h) => String.fromCharCode(parseInt(h, 16)));   // undo quoted-printable
    },
    async remove(uids) { if (uids.length) { await cmd(`UID STORE ${uids.join(',')} +FLAGS (\\Deleted)`); await cmd('EXPUNGE'); } },
    async close() { try { await cmd('LOGOUT'); } catch { /* closing anyway */ } sock.destroy(); },
  };
}

const BOXES = [`contact@${DOMAIN}`, `support@${DOMAIN}`, `admin@${DOMAIN}`];
const seen = Object.fromEntries(BOXES.map(b => [b, []]));
const before = {};   // highest UID per mailbox when the run started: older mail never counts
// Wait (up to 2 min — StackMail relays them) for a mail to `to` whose subject contains `subject`; returns its decoded source.
async function waitMail(box, to, subject) {
  for (let i = 0; i < 40; i++) {
    const c = imap(box); await c.open();   // fresh session each poll so new mail is always visible
    try {
      const uids = (await c.find(to, subject)).filter(u => Number(u) > before[box] && !seen[box].includes(u));
      if (uids.length) { seen[box].push(uids[0]); return await c.body(uids[0]); }
    } finally { await c.close(); }
    await new Promise(r => setTimeout(r, 3000));
  }
  return null;
}

(async () => {
  const mongo = await MongoClient.connect(process.env.MONGODB_URL || 'mongodb://127.0.0.1:27017');
  const users = mongo.db(process.env.DB_NAME || 'astromateDB').collection('users');
  const taken = await users.findOne({ email_address: { $in: [CUST.email, ASTRO.email] } });
  if (taken) { console.log(`STOP: a real account already uses ${taken.email_address}; not touching it.`); await mongo.close(); process.exit(2); }
  for (const b of BOXES) { const c = imap(b); await c.open(); before[b] = await c.maxUid(); await c.close(); }
  const ADMIN = `test_e2e_admin_${TAG}`, MANAGER = `test_e2e_manager_${TAG}`;
  const cleanup = async () => {
    for (const u of await users.find({ email_address: { $in: [CUST.email, ASTRO.email] }, pan_card_id: { $exists: true } }).toArray()) {
      const m = await mongo.db(process.env.DB_NAME || 'astromateDB').collection('media').findOne({ media_id: u.pan_card_id });
      if (m) { await mongo.db(process.env.DB_NAME || 'astromateDB').collection('media').deleteOne({ _id: m._id }); fs.rmSync(path.join(process.cwd(), 'public', m.file_path), { force: true }); }
    }
    await users.deleteMany({ $or: [{ email_address: { $in: [CUST.email, ASTRO.email] } }, { user_id: /^test_e2e_(admin|manager)_/ }] }); // also earlier runs that were cut off
    return mongo.db(process.env.DB_NAME || 'astromateDB').collection('login_history').deleteMany({ user_id: { $nin: await users.distinct('user_id') } }); // their sign-ins
  };
  await users.insertMany([
    { user_id: ADMIN, user_type: 'administrator', full_name: 'E2E Admin', account_status: 'active', created_at: new Date() },
    { user_id: MANAGER, user_type: 'manager', full_name: 'E2E Manager', account_status: 'active', manager_access: ['Astrologers', 'Pandits', 'Merchandise'], created_at: new Date() },
  ]);
  const sign = (id, type) => jwt.sign({ userId: id, user_type: type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
  const tAdmin = sign(ADMIN, 'administrator'), tManager = sign(MANAGER, 'manager');
  const ADMIN_BOX = `admin@${DOMAIN}`;

  try {
    console.log(`\n— Customer (${CUST.email})`);
    let r = await call('POST', '/auth/register', null, { full_name: CUST.name, email_address: CUST.email, password: PW1, user_type: 'customer', auth_type: 'email' });
    ok('customer signs up with email + password', r.s === 201, r.j);
    ok('email address saved exactly', (await users.findOne({ email_address: CUST.email }))?.email_address === CUST.email);
    ok('customer gets the welcome email', !!await waitMail(CUST.email, CUST.email, 'Welcome to Astromate'));
    r = await call('POST', '/auth/login', null, { identifier: CUST.email, auth_type: 'email', password: PW1 });
    ok('customer logs in', r.s === 200 && !!r.j?.data?.access_token, r.j);
    r = await call('POST', '/auth/login', null, { identifier: CUST.email, auth_type: 'email', password: 'Wrong@12345' });
    ok('wrong password refused', r.s === 401, r.j);

    r = await call('POST', '/auth/forgot-password', null, { email: CUST.email });
    ok('forgot password accepted', r.s === 200, r.j);
    const reset = await waitMail(CUST.email, CUST.email, 'Reset your Astromate password');
    const token = reset?.match(/reset-password\?token=([a-f0-9]{64})/)?.[1];
    ok('reset email arrives with a link to the website', !!token && reset.includes('https://astromate.online/reset-password'), reset?.slice(-400));
    r = await call('POST', '/auth/reset-password', null, { token, newPassword: PW2, confirmPassword: PW2 });
    ok('new password set from the link', r.s === 200, r.j);
    ok('reset link works only once', (await call('POST', '/auth/reset-password', null, { token, newPassword: PW1, confirmPassword: PW1 })).s >= 400);
    ok('old password no longer works', (await call('POST', '/auth/login', null, { identifier: CUST.email, auth_type: 'email', password: PW1 })).s === 401);
    ok('new password logs in', (await call('POST', '/auth/login', null, { identifier: CUST.email, auth_type: 'email', password: PW2 })).s === 200);

    console.log(`\n— Astrologer (${ASTRO.email})`);
    r = await call('POST', '/auth/register', null, { full_name: ASTRO.name, email_address: ASTRO.email, password: PW1, user_type: 'astrologer', auth_type: 'email' });
    ok('astrologer signs up', r.s === 201, r.j);
    ok('astrologer gets the welcome email', !!await waitMail(ASTRO.email, ASTRO.email, 'Welcome to Astromate'));
    ok('admin mailbox told about the new astrologer signup', !!await waitMail(ADMIN_BOX, ADMIN_BOX, `New astrologer sign-up: ${ASTRO.name}`));
    r = await call('POST', '/auth/login', null, { identifier: ASTRO.email, auth_type: 'email', password: PW1 });
    ok('astrologer logs in (pending accounts can still log in to finish the profile)', r.s === 200, r.j);
    const tA = r.j?.data?.access_token;

    // verify the email with the code that is actually emailed (what the website profile form does)
    await call('POST', '/auth/send-otp', null, { identifier: ASTRO.email, auth_type: 'email' });
    const otpMail = await waitMail(ASTRO.email, ASTRO.email, 'Your Astromate verification code');
    const otp = otpMail?.match(/verification code is (\d{4,8})/)?.[1];
    ok('email verification code arrives', !!otp);
    r = await call('POST', '/auth/verify-otp', null, { identifier: ASTRO.email, otp, auth_type: 'email' });
    ok('code verifies', r.s === 200, r.j);
    r = await call('PUT', '/users/profile', tA, { email_address: ASTRO.email, email_verified: true });
    ok('profile marks the email verified', r.s === 200, r.j);

    const profile = {
      phone_number: `+9197${String(Date.now()).slice(-8)}`, gender: 'male', bio: 'Vedic astrologer with years of practice. '.repeat(3), experience_years: 5,
      languages: 'Hindi,English', skills: 'Vedic Astrology,Tarot Reading', chat_rate: 20, call_rate: 30, video_rate: 40,
      address: '1 MG Road', city: 'Ranchi', state: 'Jharkhand', country: 'India', zip: '834001', qualifications: 'Jyotish Acharya',
      account_holder_name: ASTRO.name, account_number: '123456789012', bank_name: 'SBI', ifsc_code: 'SBIN0001234',
    };
    // PAN card photo is part of a complete application (multipart upload, like the app)
    const fd = new FormData();
    fd.append('pan_card_image', new Blob([Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64')], { type: 'image/png' }), 'pan.png');
    const pan = await fetch(API + '/users/profile', { method: 'PUT', headers: { Authorization: `Bearer ${tA}` }, body: fd });
    ok('astrologer uploads the PAN card', pan.status === 200, pan.status);
    r = await call('PUT', '/users/profile', tA, profile);
    ok('astrologer submits the complete profile', r.s === 200, r.j);
    let u = await users.findOne({ email_address: ASTRO.email });
    ok('profile is waiting for review (not active yet)', !!u.profile_submitted_at && u.account_status === 'pending_verification' && u.verification_status !== 'verified', { st: u.account_status, v: u.verification_status });
    ok('admin mailbox gets "Review needed"', !!await waitMail(ADMIN_BOX, ADMIN_BOX, `Review needed: astrologer ${ASTRO.name}`));
    ok('astrologer gets "profile received, under review"', !!await waitMail(ASTRO.email, ASTRO.email, 'received your astrologer profile'));

    // body the admin panel sends when saving the edit-user form
    const panelBody = extra => ({
      ...profile, full_name: ASTRO.name, email_address: ASTRO.email, user_type: 'astrologer',
      skills: ['Vedic Astrology', 'Tarot Reading'], languages: ['Hindi', 'English'], qualifications: ['Jyotish Acharya'], bank_details: u.bank_details, ...extra,
    });
    r = await call('PUT', `/users/${u._id}`, tManager, panelBody({ verification_status: 'rejected', verification_status_message: '' }));
    ok('rejecting without a reason is refused', r.s === 400, r.j);
    const REASON = 'Please add your certificate details to the bio';
    r = await call('PUT', `/users/${u._id}`, tManager, panelBody({ verification_status: 'rejected', verification_status_message: REASON }));
    ok('MANAGER rejects with a reason', r.s === 200, r.j);
    const rej = await waitMail(ASTRO.email, ASTRO.email, 'application needs changes');
    ok('astrologer gets the rejection email with the reason', !!rej && rej.includes(REASON), rej?.slice(-300));
    ok('admin mailbox gets a copy of the rejection', !!await waitMail(ADMIN_BOX, ADMIN_BOX, `Astrologer rejected: ${ASTRO.name}`));
    const me = await call('GET', '/users/profile', tA);
    const meU = me.j?.data?.user ?? me.j?.user ?? me.j?.data;
    ok('astrologer sees "rejected" + the reason in their profile', meU?.verification_status === 'rejected' && meU?.rejection_reason === REASON, meU && { v: meU.verification_status, m: meU.rejection_reason });

    r = await call('PUT', '/users/profile', tA, { bio: profile.bio + ' Certified: Jyotish Acharya, 2015.' });
    u = await users.findOne({ _id: u._id });
    ok('astrologer fixes it → back to pending review', r.s === 200 && u.verification_status === 'pending', { s: r.s, v: u.verification_status });
    ok('admin mailbox told about the resubmission', !!await waitMail(ADMIN_BOX, ADMIN_BOX, `Review needed: astrologer ${ASTRO.name}`));

    r = await call('PUT', `/users/${u._id}`, tAdmin, panelBody({ bio: u.bio, verification_status: 'verified', account_status: 'pending_verification' }));
    ok('ADMIN approves', r.s === 200, r.j);
    u = await users.findOne({ _id: u._id });
    ok('approval also activates the account', u.verification_status === 'verified' && u.account_status === 'active', { v: u.verification_status, a: u.account_status });
    ok('astrologer gets the approval email', !!await waitMail(ASTRO.email, ASTRO.email, 'approved'));
    ok('admin mailbox gets a copy of the approval', !!await waitMail(ADMIN_BOX, ADMIN_BOX, `Astrologer approved: ${ASTRO.name}`));
    r = await call('GET', '/astrologers/available?featured=false&limit=200');
    const listed = JSON.stringify(r.j).includes(ASTRO.name);
    ok('approved astrologer is listed on the platform', listed, { s: r.s });
  } catch (e) {
    ok(`no crash (${e.message})`, false, e.stack);
  } finally {
    await cleanup();
    await mongo.close();
    for (const [box, uids] of Object.entries(seen)) { const c = imap(box); try { await c.open(); await c.remove(uids); } catch { /* best effort */ } await c.close(); }
    console.log(`\n${failures ? `${failures} FAILED` : 'ALL PASSED'} — test users and test emails removed`);
    process.exit(failures ? 1 : 0);
  }
})();
