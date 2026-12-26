import { NextRequest, NextResponse } from 'next/server';
import { istToUtc, kundli } from '@/lib/vedic';

// GET ?date=YYYY-MM-DD&time=HH:mm&lat=&lon= → free kundli (time in IST, noon if missing). No auth.
export const dynamic = 'force-dynamic';

export async function GET(req: NextRequest) {
  const q = req.nextUrl.searchParams;
  const date = q.get('date') || '', time = q.get('time') || '12:00';
  const lat = Number(q.get('lat') ?? 28.6139), lon = Number(q.get('lon') ?? 77.209); // New Delhi if no place picked
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || !/^\d{2}:\d{2}$/.test(time) || !(Math.abs(lat) <= 66) || !(Math.abs(lon) <= 180)) {
    return NextResponse.json({ success: false, error: 'Send date (YYYY-MM-DD), time (HH:mm) and a place.' }, { status: 400 });
  }
  const birth = istToUtc(date, time);
  if (isNaN(birth.getTime()) || birth.getUTCFullYear() < 1800 || birth.getUTCFullYear() > 2100) {
    return NextResponse.json({ success: false, error: 'Birth date must be between 1800 and 2100.' }, { status: 400 });
  }
  return NextResponse.json({ success: true, kundli: kundli(birth, lat, lon) });
}
