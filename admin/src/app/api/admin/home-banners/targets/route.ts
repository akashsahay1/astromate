import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';

// Picker for "Tapping the banner opens": GET ?type=puja|mantra|product|astrologer&q=… → [{ id, label }] (max 30).
export const dynamic = 'force-dynamic';
const SRC = {
  puja: { col: 'site_pooja_services', id: 'id', label: 'name_en', filter: {} },
  mantra: { col: 'site_mantra_services', id: 'id', label: 'name_en', filter: {} },
  product: { col: 'products', id: 'product_id', label: 'name', filter: {} },
  astrologer: { col: 'users', id: 'user_id', label: 'username', filter: { user_type: { $in: ['astrologer', 'pandit'] } } },
} as const;

export async function GET(req: NextRequest) {
  const p = req.nextUrl.searchParams;
  const s = SRC[p.get('type') as keyof typeof SRC];
  if (!s) return NextResponse.json({ success: false, message: 'Unknown type' }, { status: 400 });
  const q = (p.get('q') || '').trim().slice(0, 60).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const or = q ? { $or: [{ [s.label]: { $regex: q, $options: 'i' } }, { full_name: { $regex: q, $options: 'i' } }, { [s.id]: q }] } : {};
  const rows = await (await DatabaseService.getCollection(s.col))
    .find({ ...s.filter, ...or }, { projection: { _id: 0, [s.id]: 1, [s.label]: 1, full_name: 1 } }).limit(30).toArray();
  return NextResponse.json({ success: true, data: rows.filter(r => r[s.id]).map(r => ({ id: String(r[s.id]), label: String(r[s.label] || r.full_name || r[s.id]) })) });
}
