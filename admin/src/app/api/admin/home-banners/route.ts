import { NextRequest, NextResponse } from 'next/server';
import { randomUUID } from 'crypto';
import DatabaseService from '@/lib/database';
import { cleanBanner } from '@/lib/home-banners';

// Staff-only (middleware guards /api/admin/*). Home screen banners for the app.
export const dynamic = 'force-dynamic';
const col = () => DatabaseService.getCollection('home_banners');
const bad = (message: string, status = 400) => NextResponse.json({ success: false, message }, { status });

export async function GET() {
  const rows = await (await col()).find({}, { projection: { _id: 0 } }).sort({ sort: 1, created_at: 1 }).toArray();
  return NextResponse.json({ success: true, data: rows });
}

export async function POST(req: NextRequest) {
  const { doc, error } = cleanBanner(await req.json().catch(() => ({})));
  if (error) return bad(error);
  const c = await col();
  const last = await c.find({}, { projection: { sort: 1 } }).sort({ sort: -1 }).limit(1).next();
  const now = new Date();
  const row = { id: randomUUID(), ...doc!, sort: (Number(last?.sort) || 0) + 1, created_at: now, updated_at: now };
  if (row.is_default) await c.updateMany({ is_default: true }, { $set: { is_default: false, updated_at: now } });
  await c.insertOne({ ...row });
  return NextResponse.json({ success: true, data: row }, { status: 201 });
}

// Reorder: body { ids: [...] } top to bottom; the first one wins when dates overlap.
export async function PATCH(req: NextRequest) {
  const { ids } = await req.json().catch(() => ({}));
  if (!Array.isArray(ids) || !ids.every(i => typeof i === 'string')) return bad('Send ids as a list.');
  const c = await col();
  await c.bulkWrite(ids.map((id: string, i: number) => ({ updateOne: { filter: { id }, update: { $set: { sort: i + 1 } } } })));
  return NextResponse.json({ success: true });
}
