import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { cleanBanner } from '@/lib/home-banners';

type P = { params: Promise<{ id: string }> };
const col = () => DatabaseService.getCollection('home_banners');

// Update (partial updates are merged with the saved banner, then validated as a whole).
export async function PUT(req: NextRequest, { params }: P) {
  const { id } = await params;
  const c = await col();
  const cur = await c.findOne({ id }, { projection: { _id: 0 } });
  if (!cur) return NextResponse.json({ success: false, message: 'Not found' }, { status: 404 });
  const { doc, error } = cleanBanner({ ...cur, ...(await req.json().catch(() => ({}))) });
  if (error) return NextResponse.json({ success: false, message: error }, { status: 400 });
  const now = new Date();
  if (doc!.is_default) await c.updateMany({ is_default: true, id: { $ne: id } }, { $set: { is_default: false, updated_at: now } });
  const r = await c.findOneAndUpdate({ id }, { $set: { ...doc, updated_at: now } }, { returnDocument: 'after', projection: { _id: 0 } });
  return NextResponse.json({ success: true, data: r });
}

export async function DELETE(_req: NextRequest, { params }: P) {
  const r = await (await col()).deleteOne({ id: (await params).id });
  if (!r.deletedCount) return NextResponse.json({ success: false, message: 'Not found' }, { status: 404 });
  return NextResponse.json({ success: true });
}
