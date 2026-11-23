import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { sectionByTable } from '@/lib/site-content-config';
import { cleanContent, notFound } from '@/lib/site-content-server';

type P = { params: Promise<{ table: string; id: string }> };

export async function PUT(req: NextRequest, { params }: P) {
  const { table, id } = await params;
  const s = sectionByTable(table);
  if (!s) return notFound();
  const { doc, error } = cleanContent(s, await req.json());
  if (error) return NextResponse.json({ success: false, message: error }, { status: 400 });
  const emptyRequired = s.fields.filter(f => f.required && f.key in doc! && !doc![f.key]).map(f => f.label);
  if (emptyRequired.length) return NextResponse.json({ success: false, message: `Required: ${emptyRequired.join(', ')}` }, { status: 400 });
  const col = await DatabaseService.getCollection(`site_${s.table}`);
  const r = await col.findOneAndUpdate({ id }, { $set: { ...doc, updated_at: new Date().toISOString() } }, { returnDocument: 'after', projection: { _id: 0 } });
  if (!r) return NextResponse.json({ success: false, message: 'Not found' }, { status: 404 });
  return NextResponse.json({ success: true, data: r });
}

export async function DELETE(_req: NextRequest, { params }: P) {
  const { table, id } = await params;
  const s = sectionByTable(table);
  if (!s) return notFound();
  const r = await (await DatabaseService.getCollection(`site_${s.table}`)).deleteOne({ id });
  if (!r.deletedCount) return NextResponse.json({ success: false, message: 'Not found' }, { status: 404 });
  return NextResponse.json({ success: true });
}
