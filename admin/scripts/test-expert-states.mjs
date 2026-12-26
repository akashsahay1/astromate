// Astrologer lifecycle rules, enforced by the server (run from admin/ against a running server):
// editable until submitted, read-only under review, editable when rejected, only a few fields after approval;
// unapproved astrologers can't go online (login or toggle); admin delete needs a reason and is recorded.
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
import bcrypt from 'bcryptjs';
import path from 'path';
import fs from 'fs';
dotenv.config({ path: '.env', quiet: true });
const { MongoClient } = mongodb;

const BASE = process.env.API_BASE || 'http://127.0.0.1:4001';
let fails = 0;
const ok = (n, c, x) => { console.log(`${c ? 'PASS' : 'FAIL'}  ${n}`, c ? '' : JSON.stringify(x ?? '').slice(0, 300)); if (!c) fails++; };
const tok = (userId, user_type) => jwt.sign({ userId, user_type }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const call = async (method, path, t, body) => { const r = await fetch(BASE + path, { method, headers: { 'Content-Type': 'application/json', ...(t && { Authorization: `Bearer ${t}` }) }, body: body && JSON.stringify(body) }); return { s: r.status, j: await r.json().catch(() => ({})) }; };
(async () => {
  const c = await MongoClient.connect(process.env.MONGODB_URL || 'mongodb://127.0.0.1:27017');
  const db = c.db(process.env.DB_NAME || 'astromateDB'); const users = db.collection('users');
  const A = 'test_state_astro', ADM = 'test_state_admin', EMAIL = 'test.state.astro@example.com', PW = 'Test@12345x';
  const cleanup = async () => { await users.deleteMany({ user_id: { $in: [A, ADM] } }); await db.collection('login_history').deleteMany({ user_id: { $nin: await users.distinct('user_id') } }); await db.collection('deleted_accounts').deleteMany({ user_id: A }); await db.collection('rate_change_requests').deleteMany({ astrologer_id: A }); };
  await cleanup();
  const base = { user_id: A, user_type: 'astrologer', full_name: 'State Astro', email_address: EMAIL, email_verified: true, password: await bcrypt.hash(PW, 10),
    bio: 'Vedic astrologer with many years of practice and happy clients.', experience_years: 5, languages: ['Hindi'], skills: ['Vedic', 'Tarot'], qualifications: ['MA Jyotish'], call_rate: 20, phone_number: '+919876500011', address: '1 MG Road', city: 'Ranchi', state: 'Jharkhand', zip: '834001',
    account_status: 'pending_verification', verification_status: 'pending', created_at: new Date() };
  await users.insertMany([base, { user_id: ADM, user_type: 'administrator', full_name: 'State Admin', account_status: 'active', created_at: new Date() }]);
  const t = tok(A, 'astrologer'), tAdm = tok(ADM, 'administrator');
  const setState = (s) => users.updateOne({ user_id: A }, { $set: s });
  try {
    let r = await call('POST', '/api/auth/login', null, { identifier: EMAIL, auth_type: 'email', password: PW });
    const loginUser = r.j?.data?.user ?? r.j?.user;
    ok('pending astrologer can log in', r.s === 200, r.j);
    ok('…but is not marked online', loginUser?.is_online === false && (await users.findOne({ user_id: A })).is_online === false, loginUser?.is_online);
    r = await call('PUT', '/api/astrologers/dashboard', t, { is_online: true });
    ok('pending astrologer cannot go online', r.s === 403 && r.j.error === 'NOT_APPROVED', r);

    await setState({ profile_submitted_at: null });
    r = await call('PUT', '/api/users/profile', t, { bio: base.bio + ' Updated.' });
    ok('before submitting: can edit', r.s === 200, r);
    // file uploads (PAN card) must pass through the account-check middleware untouched
    const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
    const big = Buffer.concat([png, Buffer.alloc(3 * 1024 * 1024)]); // ~3 MB, like a phone photo
    const fd = new FormData(); fd.append('account_holder_name', 'State Astro'); fd.append('pan_card_image', new Blob([big], { type: 'image/png' }), 'pan.png');
    const up = await fetch(BASE + '/api/users/profile', { method: 'PUT', headers: { Authorization: `Bearer ${t}` }, body: fd });
    const upUser = await users.findOne({ user_id: A });
    ok('PAN card upload (3 MB) saves', up.status === 200 && !!upUser.pan_card_id, { s: up.status, b: (await up.text()).slice(0, 200) });
    if (upUser.pan_card_id) {
      const m = await db.collection('media').findOne({ media_id: upUser.pan_card_id });
      if (m) { await db.collection('media').deleteOne({ _id: m._id }); fs.rmSync(path.join(process.cwd(), 'public', m.file_path), { force: true }); }
    }

    await setState({ profile_submitted_at: new Date(), bio: base.bio });
    r = await call('PUT', '/api/users/profile', t, { bio: base.bio + ' Sneaky change.' });
    ok('under review: edit refused', r.s === 403 && r.j.error === 'PROFILE_UNDER_REVIEW', r);
    r = await call('PUT', '/api/users/profile', t, { account_holder_name: 'State Astro', account_number: '123456789012', bank_name: 'SBI', ifsc_code: 'SBIN0001234' });
    ok('under review: missing bank details can still be added', r.s === 200, r);
    r = await call('PUT', '/api/users/profile', t, { account_number: '999999999999' });
    ok('under review: bank details can\'t be changed once given', r.s === 403, r);
    r = await call('PUT', '/api/users/profile', t, { bio: base.bio, full_name: 'State Astro' });
    ok('under review: resending the same values is fine', r.s === 200, r);
    await setState({ verification_status: 'rejected', verification_status_message: 'Add certificates' });
    r = await call('PUT', '/api/users/profile', t, { bio: base.bio + ' Certified 2015.' });
    ok('rejected: can edit (and goes back to review)', r.s === 200 && (await users.findOne({ user_id: A })).verification_status === 'pending', r);

    // admin review buttons: reject needs a reason; approve needs a complete application (shared rule)
    const oid0 = String((await users.findOne({ user_id: A }))._id);
    await setState({ verification_status: 'pending' });
    r = await call('POST', `/api/admin/experts/${oid0}/review`, tAdm, { decision: 'reject' });
    ok('admin reject without a reason refused', r.s === 400, r);
    await users.updateOne({ user_id: A }, { $unset: { zip: '' } });
    r = await call('POST', `/api/admin/experts/${oid0}/review`, tAdm, { decision: 'approve' });
    ok('admin cannot approve an incomplete application', r.s === 400 && (r.j.missing_fields || []).includes('PIN code'), r);
    await setState({ zip: '834001', qualifications: [] });
    r = await call('POST', `/api/admin/experts/${oid0}/review`, tAdm, { decision: 'approve' });
    ok('admin cannot approve without a qualification', r.s === 400 && (r.j.missing_fields || []).some(m => /qualification/i.test(m)) && (await users.findOne({ user_id: A })).verification_status === 'pending', r);
    await setState({ qualifications: ['MA Jyotish'] });
    r = await call('POST', `/api/admin/experts/${oid0}/review`, tAdm, { decision: 'reject', reason: 'Please add certificate details' });
    let st = await users.findOne({ user_id: A });
    ok('admin reject with a reason (no form to fill)', r.s === 200 && st.verification_status === 'rejected' && st.verification_status_message === 'Please add certificate details', r);
    r = await call('POST', `/api/admin/experts/${oid0}/review`, tAdm, { decision: 'approve' });
    st = await users.findOne({ user_id: A });
    ok('admin approve of a complete application activates it', r.s === 200 && st.verification_status === 'verified' && st.account_status === 'active', { r, v: st.verification_status, a: st.account_status });

    r = await call('PUT', '/api/users/profile', t, { bio: base.bio + ' Now approved.' });
    ok('approved: can change bio', r.s === 200, r);
    r = await call('PUT', '/api/users/profile', t, { languages: ['Hindi', 'Tamil'] });
    ok('approved: languages locked', r.s === 403 && r.j.error === 'PROFILE_LOCKED', r);
    r = await call('PUT', '/api/astrologers/dashboard', t, { skills: ['Numerology'] });
    ok('approved: skills locked on the dashboard route too', r.s === 403 && r.j.error === 'PROFILE_LOCKED', r);

    // Rates are locked after approval; changes go through a rate change request the team decides on
    const rr = db.collection('rate_change_requests');
    r = await call('PUT', '/api/users/profile', t, { call_rate: 99 });
    ok('approved: rates locked in profile', r.s === 403 && /rate change request/.test(r.j.message) && (await users.findOne({ user_id: A })).call_rate === 20, r);
    r = await call('PUT', '/api/astrologers/dashboard', t, { call_rate: 99 });
    ok('approved: rates locked in dashboard', r.s === 403 && r.j.error === 'RATES_LOCKED', r);
    r = await call('PUT', '/api/astrologers/dashboard', t, { call_rate: 20 });
    ok('approved: re-sending the same rate is fine', r.s === 200, r);
    r = await call('PUT', `/api/users/${A}`, t, { call_rate: 99, verification_status: 'verified' });
    ok('user_xxx edit route is admin-only', r.s === 401 || r.s === 403, r);
    r = await call('POST', '/api/astrologers/rate-requests', t, { chat_rate: 20, call_rate: 30, video_rate: 40, message: 'short' });
    ok('request needs a real message', r.s === 400, r);
    r = await call('POST', '/api/astrologers/rate-requests', t, { chat_rate: 20, call_rate: 5000, video_rate: 40, message: 'Fully booked most evenings now' });
    ok('request rates must be within limits', r.s === 400, r);
    r = await call('POST', '/api/astrologers/rate-requests', t, { chat_rate: 20, call_rate: 30, video_rate: 40, message: 'Fully booked most evenings now' });
    const req1 = r.j.request?.id;
    ok('request sent', r.s === 200 && r.j.request?.status === 'pending' && r.j.request.current.call === 20, r);
    r = await call('POST', '/api/astrologers/rate-requests', t, { chat_rate: 25, call_rate: 30, video_rate: 40, message: 'Fully booked most evenings now' });
    ok('only one pending request', r.s === 409, r);
    r = await call('GET', '/api/admin/rate-requests?status=pending', t);
    ok('astrologer cannot see the admin list', r.s === 401 || r.s === 403, r);
    r = await call('GET', '/api/admin/rate-requests?status=pending', tAdm);
    ok('admin sees the request', r.s === 200 && r.j.requests.some(x => x.id === req1) && r.j.pending >= 1, r);
    r = await call('POST', '/api/admin/rate-requests', tAdm, { ids: [req1], decision: 'reject', reason: 'no' });
    ok('reject needs a reason', r.s === 400, r);
    r = await call('POST', '/api/admin/rate-requests', tAdm, { ids: [req1], decision: 'reject', reason: 'Please build more reviews first' });
    ok('admin rejects; rates unchanged', r.s === 200 && r.j.decided === 1 && (await users.findOne({ user_id: A })).call_rate === 20, r);
    r = await call('GET', '/api/astrologers/rate-requests', t);
    ok('astrologer sees the reason', r.j.locked === true && r.j.requests[0]?.status === 'rejected' && r.j.requests[0].reject_reason === 'Please build more reviews first', r);
    r = await call('POST', '/api/astrologers/rate-requests', t, { chat_rate: 20, call_rate: 30, video_rate: 40, message: 'Fully booked most evenings now' });
    const req2 = r.j.request?.id;
    r = await call('DELETE', '/api/astrologers/rate-requests', t);
    ok('astrologer can withdraw', r.s === 200 && (await rr.findOne({ astrologer_id: A, status: 'pending' })) === null, r);
    r = await call('POST', '/api/astrologers/rate-requests', t, { chat_rate: 22, call_rate: 30, video_rate: 45, message: 'Fully booked most evenings now' });
    const req3 = r.j.request?.id;
    r = await call('POST', '/api/admin/rate-requests', tAdm, { ids: [req2, req3, 'not-an-id'], decision: 'approve' });
    const after = await users.findOne({ user_id: A });
    ok('bulk approve skips withdrawn / bad ids, applies new rates', r.s === 200 && r.j.decided === 1 && after.chat_rate === 22 && after.call_rate === 30 && after.video_rate === 45, { r, after });
    r = await call('POST', '/api/admin/rate-requests', tAdm, { ids: [req3], decision: 'reject', reason: 'Changed my mind' });
    ok('already decided can not be decided again', r.j.decided === 0 && (await rr.findOne({ astrologer_id: A, status: 'approved' })) !== null, r);
    await rr.deleteMany({ astrologer_id: A });
    r = await call('PUT', '/api/users/profile', t, { full_name: 'Someone Else' });
    ok('approved: name locked', r.s === 403 && r.j.error === 'PROFILE_LOCKED', r);
    r = await call('PUT', '/api/users/profile', t, { account_number: '999999999999' });
    ok('approved: bank details locked', r.s === 403 && r.j.error === 'PROFILE_LOCKED', r);
    r = await call('PUT', '/api/astrologers/dashboard', t, { is_online: true });
    ok('approved astrologer can go online', r.s === 200, r);

    const oid = String((await users.findOne({ user_id: A }))._id);
    r = await call('DELETE', `/api/users/${oid}`, tAdm, {});
    ok('delete without a reason is refused', r.s === 400 && !!(await users.findOne({ user_id: A })), r);
    r = await call('DELETE', `/api/users/${oid}`, tAdm, { reason: 'Fake documents submitted' });
    const audit = await db.collection('deleted_accounts').findOne({ user_id: A });
    ok('delete with a reason works and is recorded', r.s === 200 && !(await users.findOne({ user_id: A })) && audit?.reason === 'Fake documents submitted' && audit?.deleted_by === ADM, { r, audit });
  } catch (e) { ok(`no crash (${e.message})`, false, e.stack); }
  finally { await cleanup(); await c.close(); console.log(fails ? `${fails} FAILED` : 'ALL PASSED'); process.exit(fails ? 1 : 0); }
})();
