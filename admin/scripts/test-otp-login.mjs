// Phone / Email code login (api/auth/otp/send + verify) against the local dev server started with
// OTP_TEST_PHONES=*: phones get 000000, emails a random code (set here straight in the DB, since local has no SMTP).
// Run from admin/: node scripts/test-otp-login.mjs (creates and removes its own data)
import crypto from 'crypto';
import mongodb from 'mongodb';
const { MongoClient } = mongodb;

const BASE = 'http://127.0.0.1:4001';
const api = async (path, body) => {
  const r = await fetch(BASE + '/api/auth/otp/' + path, { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': '10.9.' + Math.floor(Math.random() * 250) + '.1' }, body: JSON.stringify(body) });
  let j; try { j = await r.json(); } catch { j = null; }
  return { s: r.status, j };
};
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '')); if (!cond) process.exitCode = 1; };
const sha = (c) => crypto.createHash('sha256').update(c).digest('hex');

(async () => {
  const c = await MongoClient.connect('mongodb://127.0.0.1:27017');
  const db = c.db('astromateDB');
  const users = db.collection('users'), codes = db.collection('otp_codes');
  const PH_NEW = '+919811100001', PH_OLD = '+919811100002', PH_EXP = '+919811100003', EM_NEW = 'otptest.new@example.com', EM_OLD = 'otptest.old@example.com', EM_STAFF = 'otptest.admin@example.com';
  const cleanup = async () => {
    await users.deleteMany({ $or: [{ phone_number: { $in: [PH_NEW, PH_OLD, PH_EXP, PH_NEW.slice(-10)] } }, { email_address: { $in: [EM_NEW, EM_OLD, EM_STAFF] } }] });
    await codes.deleteMany({ key: { $regex: '^(phone:\\+9198111|email:otptest)' } });
  };
  await cleanup();
  await users.insertMany([
    { user_id: 'test_otp_old_phone', user_type: 'customer', full_name: 'Old Phone', phone_number: PH_OLD.slice(-10), account_status: 'active' },
    { user_id: 'test_otp_old_email', user_type: 'astrologer', full_name: 'Old Email', email_address: EM_OLD, account_status: 'active' },
    { user_id: 'test_otp_admin', user_type: 'administrator', full_name: 'Admin', email_address: EM_STAFF, account_status: 'active' },
  ]);
  const before = await users.countDocuments();

  // phone, existing user stored as 10 digits
  let r = await api('send', { channel: 'phone', value: '98111 00002' });
  ok('phone send → fixed code', r.s === 200 && r.j?.data?.fixed_code === true && r.j.data.sent_to === PH_OLD, r);
  ok('send creates no user', (await users.countDocuments()) === before);
  r = await api('verify', { channel: 'phone', value: PH_OLD, code: '123456' });
  ok('wrong code refused', r.s === 400 && r.j?.error === 'WRONG', r);
  r = await api('verify', { channel: 'phone', value: PH_OLD, code: '000000' });
  ok('existing phone user logged in', r.s === 200 && r.j?.data?.user?.id === 'test_otp_old_phone' && r.j.data.access_token && r.j.data.is_new_user === false, r);
  r = await api('verify', { channel: 'phone', value: PH_OLD, code: '000000' });
  ok('code works once', r.s === 410, r);

  // phone, new person: website asks the name first
  await api('send', { channel: 'phone', value: PH_NEW });
  r = await api('verify', { channel: 'phone', value: PH_NEW, code: '000000' });
  ok('new phone → needs_signup, no account yet', r.s === 200 && r.j?.data?.needs_signup === true && !(await users.findOne({ phone_number: PH_NEW })), r);
  r = await api('verify', { channel: 'phone', value: PH_NEW, code: '000000', full_name: 'New Phone', user_type: 'pandit' });
  const np = await users.findOne({ phone_number: PH_NEW });
  ok('name step creates pandit, pending, phone verified', r.s === 200 && r.j?.data?.is_new_user === true && np?.user_type === 'pandit' && np.account_status === 'pending_verification' && np.phone_verified === true && np.full_name === 'New Phone', { r, np });
  await api('send', { channel: 'phone', value: PH_NEW });
  r = await api('verify', { channel: 'phone', value: PH_NEW, code: '000000', user_type: 'customer' });
  ok('same phone later logs into the same account (no duplicate)', r.j?.data?.user?.id === np?.user_id && (await users.countDocuments({ phone_number: PH_NEW })) === 1 && r.j.data.user.user_type === 'pandit', r);

  // app: create:true makes the account straight away
  await api('send', { channel: 'phone', value: PH_EXP });
  r = await api('verify', { channel: 'phone', value: PH_EXP, code: '000000', create: true });
  ok('app create:true → customer account', r.s === 200 && r.j?.data?.is_new_user === true && r.j.data.user.user_type === 'customer', r);

  // email: local has no SMTP → send fails, so set a known code in the DB
  r = await api('send', { channel: 'email', value: EM_OLD });
  ok('email send without SMTP reports failure', r.s === 503 && r.j?.error === 'SEND_FAILED', r);
  const setCode = (id, code) => codes.updateOne({ key: 'email:' + id }, { $set: { key: 'email:' + id, code: sha(code), attempts: 0, expires_at: new Date(Date.now() + 600_000) } }, { upsert: true });
  await setCode(EM_OLD, '482913');
  r = await api('verify', { channel: 'email', value: 'OtpTest.Old@Example.com', code: '000000' });
  ok('000000 does not work for email', r.s === 400, r);
  r = await api('verify', { channel: 'email', value: 'OtpTest.Old@Example.com', code: '482913' });
  ok('existing email user logged in (case-insensitive)', r.s === 200 && r.j?.data?.user?.id === 'test_otp_old_email', r);
  await setCode(EM_NEW, '111222');
  r = await api('verify', { channel: 'email', value: EM_NEW, code: '111222', full_name: 'New Email', user_type: 'astrologer' });
  const ne = await users.findOne({ email_address: EM_NEW });
  ok('new email astrologer created, email verified', r.s === 200 && ne?.user_type === 'astrologer' && ne.email_verified === true && ne.account_status === 'pending_verification', { r, ne });

  // limits and staff
  await setCode(EM_NEW, '999999');
  for (let i = 0; i < 4; i++) await api('verify', { channel: 'email', value: EM_NEW, code: '000001' });
  r = await api('verify', { channel: 'email', value: EM_NEW, code: '000002' });
  ok('5th wrong try kills the code', r.s === 410 && r.j?.error === 'TOO_MANY', r);
  r = await api('verify', { channel: 'email', value: EM_NEW, code: '999999' });
  ok('right code after that is refused', r.s === 410, r);
  r = await api('send', { channel: 'email', value: EM_STAFF });
  ok('admin email refused', r.s === 403, r);
  r = await api('send', { channel: 'phone', value: '12' });
  ok('bad phone refused', r.s === 400, r);
  await codes.updateOne({ key: 'phone:' + PH_OLD }, { $set: { sends: Array(10).fill(new Date()) } });
  r = await api('send', { channel: 'phone', value: PH_OLD });
  ok('11th code in an hour refused', r.s === 429, r);

  await cleanup();
  await users.deleteMany({ user_id: { $in: ['test_otp_old_phone', 'test_otp_old_email', 'test_otp_admin'] } });
  await c.close();
})();
