import { NextRequest, NextResponse } from 'next/server';
import { randomUUID } from 'crypto';
import DatabaseService from '@/lib/database';
import { sectionByTable } from '@/lib/site-content-config';
import { cleanContent, notFound } from '@/lib/site-content-server';

// Staff-only (middleware guards /api/admin/*). Lists every row, including hidden ones.
export async function GET(_req: NextRequest, { params }: { params: Promise<{ table: string }> }) {
  const s = sectionByTable((await params).table);
  if (!s) return notFound();
  const rows = await (await DatabaseService.getCollection(`site_${s.table}`))
    .find({}, { projection: { _id: 0 } }).sort(s.sortKey ? { [s.sortKey]: 1, created_at: 1 } : { created_at: -1 }).toArray();
  return NextResponse.json({ success: true, data: rows });
}

export async function POST(req: NextRequest, { params }: { params: Promise<{ table: string }> }) {
  const s = sectionByTable((await params).table);
  if (!s) return notFound();
  const { doc, error } = cleanContent(s, await req.json());
  if (error) return NextResponse.json({ success: false, message: error }, { status: 400 });
  const missing = s.fields.filter(f => f.required && !doc![f.key]).map(f => f.label);
  if (missing.length) return NextResponse.json({ success: false, message: `Required: ${missing.join(', ')}` }, { status: 400 });
  const now = new Date().toISOString();
  const row: Record<string, unknown> = { id: randomUUID(), ...doc, ...Object.fromEntries((s.readonly || []).map(k => [k, 0])), created_at: now, updated_at: now };
  if (s.statusKey === 'is_active' && !('is_active' in doc!)) row.is_active = true;
  if (s.statusKey === 'status' && !doc!.status) row.status = s.statusValues![0];
  await (await DatabaseService.getCollection(`site_${s.table}`)).insertOne({ ...row });
  return NextResponse.json({ success: true, data: row }, { status: 201 });
}
