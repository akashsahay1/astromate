import { NextRequest, NextResponse } from 'next/server';
import { renderShopPage, shopPage } from '@/lib/shop-page';

// astromate.online/shop, /shop/category/<address> and /shop/<product id>, sent here by Apache. Returns the website page as HTML.
export const dynamic = 'force-dynamic';

export async function GET(_req: NextRequest, { params }: { params: Promise<{ path?: string[] }> }) {
  try {
    const page = await shopPage((await params).path ?? []);
    if ('redirect' in page) return NextResponse.redirect(page.redirect, 301);
    return new NextResponse(await renderShopPage(page), { status: page.status, headers: { 'Content-Type': 'text/html; charset=utf-8' } });
  } catch (error) {
    console.error('shop page', error);
    return new NextResponse(null, { status: 503 }); // Apache then shows the plain website page
  }
}
