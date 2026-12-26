import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser } from '@/lib/security';
import { decide, rateRequests, view } from '@/lib/rate-requests';

// Admin-only via middleware (/api/admin/*).
// GET ?status=pending|approved|rejected → requests with the astrologer's experience / rating / sessions.
export async function GET(request: NextRequest) {
  const status = request.nextUrl.searchParams.get('status') || 'pending';
  const list = await (await rateRequests()).find({ status }).sort({ created_at: status === 'pending' ? 1 : -1 }).limit(200).toArray();
  const ids = [...new Set(list.map(r => r.astrologer_id))];
  const users = await (await DatabaseService.getCollection('users'))
    .find({ user_id: { $in: ids } }, { projection: { user_id: 1, experience_years: 1, rating: 1, profile_image: 1 } }).toArray();
  const sessions = await (await DatabaseService.getCollection('sessions'))
    .aggregate([{ $match: { astrologer_id: { $in: ids }, status: 'completed', session_type: { $ne: 'booking_call' } } }, { $group: { _id: '$astrologer_id', n: { $sum: 1 } } }]).toArray();
  const byId = new Map(users.map(u => [u.user_id, u]));
  const count = new Map(sessions.map(s => [s._id, s.n]));
  const pending = status === 'pending' ? list.length : await (await rateRequests()).countDocuments({ status: 'pending' });
  return NextResponse.json({
    success: true,
    pending,
    requests: list.map(r => {
      const u = byId.get(r.astrologer_id);
      return { ...view(r), experience_years: u?.experience_years ?? 0, rating: u?.rating ?? 0, sessions: count.get(r.astrologer_id) ?? 0 };
    }),
  });
}

// POST { ids: string[], decision: 'approve'|'reject', reason? } → bulk decide; a reject needs one reason, sent to each astrologer.
export async function POST(request: NextRequest) {
  const body = await request.json().catch(() => ({}));
  const ids: string[] = Array.isArray(body.ids) ? body.ids.map(String).slice(0, 200) : [];
  const decision = body.decision;
  const reason = String(body.reason ?? '').trim().slice(0, 500);
  if (!ids.length || (decision !== 'approve' && decision !== 'reject')) {
    return NextResponse.json({ success: false, message: 'Choose requests and approve or reject' }, { status: 400 });
  }
  if (decision === 'reject' && reason.length < 5) {
    return NextResponse.json({ success: false, message: 'Please give a reason (at least 5 characters). The astrologer sees it.' }, { status: 400 });
  }
  const admin = await getAuthUser(request);
  const done = await decide(ids, decision, reason, admin?.userId ?? 'admin');
  return NextResponse.json({ success: true, decided: done });
}
