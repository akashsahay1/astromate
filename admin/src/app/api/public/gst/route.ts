import { NextResponse } from 'next/server';
import { gstRate } from '@/lib/gst';

export const dynamic = 'force-dynamic';

/** GST % included in every price, for the website's cart and price boxes (no login needed). */
export async function GET() {
  try {
    return NextResponse.json({ success: true, rate: await gstRate() });
  } catch (e) {
    console.error('public gst failed:', e);
    return NextResponse.json({ success: false, error: 'Internal server error' }, { status: 500 });
  }
}
