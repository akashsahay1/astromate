// Profile "add / change mobile or email" (api/users/contact) against the local dev server started with
// OTP_TEST_PHONES=*: code check, numbers/emails of other accounts refused, old Firebase link dropped.
// Run from admin/: node scripts/test-contact-change.mjs (creates and removes its own data)
import crypto from 'crypto';
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });
const { MongoClient } = mongodb;

const BASE = 'http://127.0.0.1:4001';
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const api = async (token, body) => {
  const r = await fetch(BASE + '/api/users/contact', { method: 'POST', headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) }, body: JSON.stringify(body) });
  let j; try { j = await r.json(); } catch { j = null; }
  return { s: r.status, j };
};
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '')); if (!cond) process.exitCode = 1; };
const sha = (c) => crypto.createHash('sha256').update(c).digest('hex');

(async () => {
  const c = await MongoClient.connect('mongodb://127.0.0.1:27017');
  const db = c.db('astromateDB');
  const users = db.collection('users'), codes = db.collection('otp_codes');
  const A = 'test_cc_a', B = 'test_cc_b';
  const cleanup = async () => {
    await users.deleteMany({ user_id: { $in: [A, B] } });
    await codes.deleteMany({ key: { $regex: '^(phone:\\+9198222|email:cctest)' } });
  };
  await cleanup();
  await users.insertMany([
    { user_id: A, user_type: 'customer', full_name: 'Email Only', email_address: 'cctest.a@example.com', phone_number: '', firebase_uid: 'fb_old', account_status: 'active' },
    { user_id: B, user_type: 'customer', full_name: 'Other', email_address: 'cctest.b@example.com', phone_number: '9822200002', account_status: 'active' },
  ]);
  const ta = tok(A, 'customer');

  let r = await api(null, { channel: 'phone', value: '9822200001' });
  ok('needs login', r.s === 401, r);
  r = await api(ta, { channel: 'phone', value: '+91 98222 00002' });
  ok('number of another account refused, no code sent', r.s === 409 && r.j?.error === 'IN_USE' && /already used/.test(r.j.message) && !(await codes.findOne({ key: 'phone:+919822200002' })), r);
  r = await api(ta, { channel: 'phone', value: '9822200001' });
  ok('add phone: code sent (fixed)', r.s === 200 && r.j?.data?.fixed_code === true, r);
  r = await api(ta, { action: 'verify', channel: 'phone', value: '9822200001', code: '111111' });
  ok('wrong code refused, phone unchanged', r.s === 400 && !(await users.findOne({ user_id: A })).phone_number, r);
  r = await api(ta, { action: 'verify', channel: 'phone', value: '9822200001', code: '000000' });
  const a = await users.findOne({ user_id: A });
  ok('phone added, verified, old Firebase link dropped', r.s === 200 && a.phone_number === '+919822200001' && a.phone_verified === true && !a.firebase_uid, { r, a });
  r = await api(ta, { channel: 'phone', value: '9822200001' });
  ok('same number again → "already your number"', r.s === 400 && r.j?.error === 'SAME', r);

  r = await api(ta, { channel: 'email', value: 'CCTest.B@example.com' });
  ok('email of another account refused (any case)', r.s === 409 && /email is already used/.test(r.j?.message), r);
  await codes.updateOne({ key: 'email:cctest.new@example.com' }, { $set: { key: 'email:cctest.new@example.com', code: sha('246810'), attempts: 0, expires_at: new Date(Date.now() + 600_000) } }, { upsert: true });
  r = await api(ta, { action: 'verify', channel: 'email', value: 'cctest.new@example.com', code: '246810' });
  const a2 = await users.findOne({ user_id: A });
  ok('email changed and verified', r.s === 200 && a2.email_address === 'cctest.new@example.com' && a2.email_verified === true, { r, a2 });

  await cleanup();
  await c.close();
})();
