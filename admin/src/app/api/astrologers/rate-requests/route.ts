import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser, unauthorized } from '@/lib/security';
import { currentRates, notifyTeamOfRequest, parseRequest, rateRequests, view } from '@/lib/rate-requests';

// An approved astrologer's own rate change requests: GET (latest first), POST (send one), DELETE (withdraw the pending one).
async function me(request: NextRequest) {
  const auth = await getAuthUser(request);
  if (!auth) return null;
  const u = await (await DatabaseService.getCollection('users')).findOne({ user_id: auth.userId });
  return u && u.user_type === 'astrologer' ? u : null;
}

export async function GET(request: NextRequest) {
  const u = await me(request);
  if (!u) return unauthorized();
  const list = await (await rateRequests()).find({ astrologer_id: u.user_id }).sort({ created_at: -1 }).limit(10).toArray();
  return NextResponse.json({ success: true, locked: u.verification_status === 'verified', requests: list.map(view) });
}

export async function POST(request: NextRequest) {
  const u = await me(request);
  if (!u) return unauthorized();
  if (u.verification_status !== 'verified') {
    return NextResponse.json({ success: false, message: 'Your profile is not approved yet. You can still edit your rates directly.' }, { status: 400 });
  }
  const col = await rateRequests();
  if (await col.findOne({ astrologer_id: u.user_id, status: 'pending' })) {
    return NextResponse.json({ success: false, message: 'You already have a request under review. Withdraw it first to send a new one.' }, { status: 409 });
  }
  const current = currentRates(u);
  const parsed = parseRequest(await request.json().catch(() => ({})), current);
  if ('error' in parsed) return NextResponse.json({ success: false, message: parsed.error }, { status: 400 });

  const doc = {
    astrologer_id: u.user_id,
    astrologer_name: String(u.username || u.full_name || ''),
    current,
    requested: parsed.requested,
    message: parsed.message,
    status: 'pending',
    created_at: new Date(),
  };
  const { insertedId } = await col.insertOne(doc);
  notifyTeamOfRequest({ ...doc, experience: Number(u.experience_years) || undefined });
  return NextResponse.json({ success: true, request: view({ ...doc, _id: insertedId }) });
}

export async function DELETE(request: NextRequest) {
  const u = await me(request);
  if (!u) return unauthorized();
  const r = await (await rateRequests()).updateOne({ astrologer_id: u.user_id, status: 'pending' }, { $set: { status: 'withdrawn', decided_at: new Date() } });
  return NextResponse.json({ success: r.modifiedCount > 0 });
}
