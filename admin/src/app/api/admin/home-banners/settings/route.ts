import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { cleanTarget, DEFAULT_BANNER_SETTINGS } from '@/lib/home-banners';

// Low-balance banner settings: app_settings { type: 'home_banner' }.
export const dynamic = 'force-dynamic';

export async function GET() {
  const d = await (await DatabaseService.getCollection('app_settings')).findOne({ type: 'home_banner' }, { projection: { _id: 0, type: 0 } });
  return NextResponse.json({ success: true, data: { ...DEFAULT_BANNER_SETTINGS, ...d } });
}

export async function PUT(req: NextRequest) {
  const b = await req.json().catch(() => ({}));
  const threshold = Number(b.low_balance_threshold);
  if (!Number.isFinite(threshold) || threshold < 0) return NextResponse.json({ success: false, message: 'The balance must be 0 or more.' }, { status: 400 });
  const image = String(b.low_balance_image_url ?? '').trim();
  if (image && !/^(https?:\/\/|\/uploads\/)/.test(image)) return NextResponse.json({ success: false, message: 'The image must be an uploaded file or an http(s) link.' }, { status: 400 });
  const { target, error } = cleanTarget(b.low_balance_target ?? DEFAULT_BANNER_SETTINGS.low_balance_target);
  if (error) return NextResponse.json({ success: false, message: error }, { status: 400 });
  const data = { low_balance_threshold: threshold, low_balance_image_url: image, low_balance_target: target! };
  await (await DatabaseService.getCollection('app_settings')).updateOne(
    { type: 'home_banner' }, { $set: { ...data, updated_at: new Date() }, $setOnInsert: { created_at: new Date() } }, { upsert: true });
  return NextResponse.json({ success: true, data });
}
