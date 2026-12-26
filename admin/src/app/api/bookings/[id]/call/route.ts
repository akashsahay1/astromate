import { NextRequest, NextResponse } from 'next/server';
import { ObjectId } from 'mongodb';
import DatabaseService from '@/lib/database';
import { SecurityMiddleware } from '@/lib/security';
import { Media } from '@/models';
import type { Booking } from '@/lib/bookings';
import { fail } from '../../auth';

// POST → a free in-app voice call between a booking's customer and its assigned pandit/astrologer, so
// neither sees the other's phone number. Only those two, only while the booking is confirmed.
// Returns the session to ring; the app then sends initiate_call over the socket (server.mjs), as for paid calls.
// session_type 'booking_call' keeps it out of billing, earnings and consultation history (they read voice_call/video_call/chat).
export async function POST(request: NextRequest, { params }: { params: Promise<{ id: string }> }) {
  let me;
  try {
    ({ user: me } = await SecurityMiddleware.authenticateAndVerifyUser(request));
  } catch {
    return fail(401, 'UNAUTHORIZED', 'Please sign in again');
  }
  const myId = String(me.user_id);
  const b = await (await DatabaseService.getCollection<Booking>('bookings')).findOne({ booking_id: (await params).id });
  if (!b || (b.customer_id !== myId && b.assigned_to !== myId)) return fail(404, 'NOT_FOUND', 'Booking not found');
  if (b.status !== 'confirmed' || !b.assigned_to) return fail(409, 'NOT_CALLABLE', 'Calls are available once the booking is confirmed, until it is done');

  const otherId = b.customer_id === myId ? b.assigned_to : b.customer_id;
  const other = await (await DatabaseService.getCollection('users')).findOne({ user_id: otherId }, { projection: { user_id: 1, full_name: 1, username: 1, profile_image: 1, profile_image_id: 1 } });
  if (!other) return fail(404, 'NOT_FOUND', 'This person is no longer available');

  const now = new Date();
  const _id = new ObjectId();
  await (await DatabaseService.getCollection('sessions')).insertOne({
    _id, session_id: _id.toString(), session_type: 'booking_call', call_type: 'voice',
    user_id: b.customer_id, astrologer_id: b.assigned_to, booking_id: b.booking_id, caller_id: myId,
    status: 'initiated', rate_per_minute: 0, total_amount: 0, created_at: now, updated_at: now,
  });
  const host = request.headers.get('host');
  // The customer sees the expert's username (as on the booking card), the expert the customer's name
  const name = b.customer_id === myId ? (b.assigned_name || String(other.username || other.full_name || 'Your pandit')) : (b.customer_name || String(other.full_name || 'Customer'));
  return NextResponse.json({
    success: true,
    session_id: _id.toString(),
    receiver: { id: otherId, name, profile_image: (await Media.resolveProfileImage(other, `${process.env.NODE_ENV === 'production' ? 'https' : 'http'}://${host}`)) || '' },
    booking: { booking_id: b.booking_id, service_name: b.service_name },
  });
}
