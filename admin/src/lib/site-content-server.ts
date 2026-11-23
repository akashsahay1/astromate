import { NextResponse } from 'next/server';
import type { ContentSection } from './site-content-config';

/** Keeps only the section's fields and coerces them to the stored types. */
export function cleanContent(section: ContentSection, body: Record<string, unknown>): { doc?: Record<string, unknown>; error?: string } {
  const doc: Record<string, unknown> = {};
  for (const f of section.fields) {
    if (!(f.key in body)) continue;
    const v = body[f.key];
    if (f.type === 'number') doc[f.key] = v === '' || v === null ? 0 : Number(v);
    else if (f.type === 'active') doc[f.key] = v === true || v === 'true';
    else if (f.type === 'points') doc[f.key] = Array.isArray(v) ? v.filter(p => p && typeof p === 'object').map(p => ({ heading: String((p as Record<string, unknown>).heading ?? ''), text: String((p as Record<string, unknown>).text ?? '') })).filter(p => p.heading || p.text) : [];
    else doc[f.key] = typeof v === 'string' ? v.trim() : String(v ?? '');
    if (f.type === 'number' && Number.isNaN(doc[f.key])) return { error: `${f.label} must be a number` };
  }
  return { doc };
}

export const notFound = () => NextResponse.json({ success: false, message: 'Unknown section' }, { status: 404 });
