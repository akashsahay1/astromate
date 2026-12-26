import { NextRequest, NextResponse } from 'next/server';
import { panchang } from '@/lib/vedic';

// GET ?date=YYYY-MM-DD&lat=&lon= → panchang for that IST day at the place (New Delhi by default). No auth.
// &days=N (up to 32) also returns `days`: that many days in a row from date, for the website's month calendar.
export const dynamic = 'force-dynamic';

export async function GET(req: NextRequest) {
  const q = req.nextUrl.searchParams;
  const date = q.get('date') || new Date(Date.now() + 5.5 * 3600e3).toISOString().slice(0, 10);
  const lat = Number(q.get('lat') ?? 28.6139), lon = Number(q.get('lon') ?? 77.209);
  const y = Number(date.slice(0, 4));
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || y < 1900 || y > 2100 || !(Math.abs(lat) <= 66) || !(Math.abs(lon) <= 180)) {
    return NextResponse.json({ success: false, error: 'Send date (YYYY-MM-DD) and a place.' }, { status: 400 });
  }
  try {
    const n = Math.min(32, Math.max(1, Math.floor(Number(q.get('days')) || 1)));
    const days = Array.from({ length: n }, (_, i) => panchang(new Date(Date.parse(`${date}T00:00:00Z`) + i * 864e5).toISOString().slice(0, 10), lat, lon));
    return NextResponse.json({ success: true, panchang: days[0], ...(q.has('days') ? { days } : {}) });
  } catch (e) {
    return NextResponse.json({ success: false, error: (e as Error).message }, { status: 422 });
  }
}
