// Six-step pandit registration from the admin panel. Runs against the local server (127.0.0.1:PORT) and its database
// with throwaway accounts, removed afterwards. Run from admin/: node scripts/test-pandit-registration.mjs
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });
const HOST = `http://127.0.0.1:${process.env.PORT || 4001}`;
const tok = (userId, user_type) => jwt.sign({ userId, user_type, full_name: 'Test' }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const { csrfToken } = await (await fetch(HOST + '/api/csrf')).json();
const req = async (method, path, token, body, bearer) => {
  const r = await fetch(HOST + path, { method, redirect: 'manual', body: body && JSON.stringify(body),
    headers: { 'Content-Type': 'application/json', ...(token && { 'x-csrf-token': csrfToken, Cookie: `auth-token=${token}; csrf-token=${encodeURIComponent(csrfToken)}` }), ...(bearer && { Authorization: `Bearer ${bearer}` }) } });
  const t = await r.text(); let j = null; try { j = JSON.parse(t); } catch { /* not json */ }
  return { s: r.status, j, t };
};
let fails = 0;
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '').slice(0, 300)); if (!cond) { fails++; process.exitCode = 1; } };
const c = await mongodb.MongoClient.connect(process.env.MONGODB_URL || 'mongodb://127.0.0.1:27017');
const db = c.db(process.env.DB_NAME || 'astromateDB'), users = db.collection('users'), kyc = db.collection('user_kyc');
const PHONE = '9000000771', PHONE2 = '9000000772', AADHAAR = '123412341234';
const counter = await db.collection('counters').findOne({ _id: 'display_id_PND' });
const mine = { $or: [{ user_id: /^test_pr_/ }, { phone_number: { $in: [PHONE, PHONE2] } }] };
const cleanup = async () => { for (const u of await users.find(mine).toArray()) await kyc.deleteMany({ user_id: u.user_id }); await users.deleteMany(mine); };
await cleanup();
try {
  const now = new Date();
  await users.insertMany([
    { user_id: 'test_pr_admin', user_type: 'administrator', full_name: 'A', account_status: 'active', created_at: now },
    { user_id: 'test_pr_mgr', user_type: 'manager', full_name: 'M', account_status: 'active', manager_access: ['Pandits'], created_at: now },
    { user_id: 'test_pr_blog', user_type: 'manager', full_name: 'B', account_status: 'active', manager_access: ['Blog'], created_at: now },
    { user_id: 'test_pr_cust', user_type: 'customer', full_name: 'C', account_status: 'active', country_code: '+91', phone_number: PHONE2, created_at: now },
  ]);
  const A = tok('test_pr_admin', 'administrator'), M = tok('test_pr_mgr', 'manager'), B = tok('test_pr_blog', 'manager');
  const form = { title: 'Acharya', first_name: 'Ram', last_name: 'Sharma', phone: PHONE, email: '', aadhaar: AADHAAR, experience: '10-15 years', city: 'Ranchi', about: 'x', benefits: '• Shanti\nSukh',
    agree_terms: true, categories: ['c3', 'c4'], services: [{ id: 's36', dakshina: '2100', hours: '2.5' }, { id: 's33', dakshina: '', hours: '' }, { id: 's1', dakshina: '1', hours: '1' }],
    service_cities: ['Ranchi', 'Gaya'], availability: ['SUNDAY', 'MONDAY', 'NOPE'], languages: ['Hindi'], wallet_balance: 999999, verification_status: 'verified' };
  const P = '/api/admin/pandits';
  const bad = async (name, change) => { const r = await req('POST', P, A, { ...form, ...change }); ok(`refused: ${name}`, r.s === 400 && !!r.j?.message, r); };
  await bad('no last name', { last_name: ' ' });
  await bad('no phone and no email', { phone: '' });
  await bad('short phone', { phone: '98765' });
  await bad('Aadhaar not 12 digits', { aadhaar: '1234' });
  await bad('service charges not accepted', { agree_terms: 'yes' });
  await bad('no category', { categories: [] });
  await bad('only services outside the chosen categories', { services: [{ id: 's1' }] });
  await bad('negative dakshina', { services: [{ id: 's36', dakshina: '-5', hours: '' }] });
  await bad('no city', { service_cities: [] });
  await bad('no day', { availability: ['NOPE'] });
  await bad('no language', { languages: [] });
  ok('no login → refused', [401, 403].includes((await req('POST', P, '', form)).s));
  ok('manager without Pandits → refused', (await req('POST', P, B, form)).s === 403);
  ok('phone of another account → 409', (await req('POST', P, A, { ...form, phone: PHONE2 })).s === 409);

  const made = await req('POST', P, M, form);
  const u = await users.findOne({ phone_number: PHONE });
  ok('manager with Pandits can register one', made.s === 201 && u?.user_type === 'pandit' && /^PND\d+/.test(made.j.data.display_id), made);
  ok('needs approval, wallet untouched', u.verification_status === 'pending' && u.account_status === 'pending_verification' && u.wallet_balance === 0);
  ok('answers saved', u.full_name === 'Acharya Ram Sharma' && u.experience_years === 10 && u.skills.join() === 'Nav Chandi Pooja,Jagran' && u.pandit_profile.services.length === 2
    && u.pandit_profile.services[0].dakshina === 2100 && u.pandit_profile.services[0].hours === 2.5 && u.pandit_profile.availability.join() === 'MONDAY,SUNDAY', u.pandit_profile);
  ok('Aadhaar not on the user record', !JSON.stringify(u).includes(AADHAAR) && (await kyc.findOne({ user_id: u.user_id }))?.aadhaar_number === AADHAAR);
  ok('registering twice → 409', (await req('POST', P, A, form)).s === 409);

  const one = await req('GET', `/api/users/${u._id}`, A);
  ok('staff see only the last 4 digits', one.j?.user?.aadhaar_masked === 'XXXX XXXX 1234' && !one.t.includes(AADHAAR), one.j?.user?.aadhaar_masked);
  const own = await req('GET', '/api/users/profile', '', null, tok(u.user_id, 'pandit'));
  const lst = await req('GET', '/api/users?type=pandit&limit=100', A);
  ok('never in the app profile or the list', own.s === 200 && lst.s === 200 && !own.t.includes(AADHAAR) && !lst.t.includes(AADHAAR), [own.s, lst.s]);

  await users.updateOne({ _id: u._id }, { $set: { experience_years: 12, skills: [...u.skills, 'Own Puja'], verification_status: 'verified', account_status: 'active' } });
  const ed = await req('PUT', `${P}/${u._id}`, A, { ...form, aadhaar: '', first_name: 'Shyam' });
  const e = await users.findOne({ _id: u._id });
  ok('edit keeps exact years, own specialty, approval and Aadhaar', ed.s === 200 && e.full_name === 'Acharya Shyam Sharma' && e.experience_years === 12 && e.skills.includes('Own Puja') && e.verification_status === 'verified'
    && (await kyc.findOne({ user_id: u.user_id }))?.aadhaar_number === AADHAAR, ed);
  const cust = await users.findOne({ user_id: 'test_pr_cust' });
  ok('cannot edit a customer through it', (await req('PUT', `${P}/${cust._id}`, A, form)).s === 404);
  ok('deleting the pandit deletes the Aadhaar', (await req('DELETE', `/api/users/${u._id}`, A, { reason: 'test cleanup' })).s === 200 && !(await kyc.findOne({ user_id: u.user_id })));
} finally {
  await cleanup();
  await db.collection('deleted_accounts').deleteMany({ phone_number: PHONE });
  // give the public IDs back
  if (counter) await db.collection('counters').replaceOne({ _id: 'display_id_PND' }, counter); else await db.collection('counters').deleteOne({ _id: 'display_id_PND' });
  await c.close();
}
console.log(fails ? `${fails} failed` : 'all passed');
