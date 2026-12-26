import { NextResponse } from 'next/server';
import { publicCategories } from '@/lib/shop-categories';

// Website: shop categories that have products, with their web address and texts. No auth.
export const dynamic = 'force-dynamic';

export async function GET() {
  try {
    return NextResponse.json({ success: true, categories: await publicCategories() });
  } catch (error) {
    console.error(error);
    return NextResponse.json({ success: false, error: 'Internal server error' }, { status: 500 });
  }
}
