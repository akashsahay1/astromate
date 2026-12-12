import { NextRequest, NextResponse } from 'next/server';
import { jwtVerify } from 'jose';
import { sweepBookings } from '@/lib/booking-sweep';

const JWT_SECRET = new TextEncoder().encode(process.env.JWT_SECRET!);

// Called every minute by the socket server (server.mjs) with a short-lived token signed for this purpose.
export async function POST(request: NextRequest) {
  try {
    const { payload } = await jwtVerify(request.headers.get('authorization')?.replace('Bearer ', '') || '', JWT_SECRET);
    if (payload.purpose !== 'booking-sweep') throw new Error('wrong purpose');
  } catch {
    return NextResponse.json({ ok: false }, { status: 401 });
  }
  return NextResponse.json({ ok: true, sent: await sweepBookings() });
}
