import { NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { PUBLIC_PRODUCT_FILTER } from '@/lib/products';
import { SITE_URL, publicCategories } from '@/lib/shop-categories';

// astromate.online/sitemap.xml, sent here by Apache: the website's fixed pages, shop categories and products.
export const dynamic = 'force-dynamic';

const PAGES = [
  '', 'astrologers', 'shop', 'pooja-services', 'ved-mantra', 'pricing', 'blog', 'horoscope', 'panchang', 'nakshatra', 'free-kundli', 'numerology', 'loshu-grid',
  'lucky-number', 'love-calculator', 'about-astrology', 'contact', 'privacy-policy', 'terms-of-service', 'disclaimer', 'astrologer-terms', 'refund-policy', 'shipping-policy', 'cookie-policy',
];

export async function GET() {
  try {
    const products = await (await DatabaseService.getCollection('products')).find(PUBLIC_PRODUCT_FILTER).project({ product_id: 1, updated_at: 1 }).limit(40_000).toArray();
    const urls = [
      ...PAGES.map(p => ({ loc: `${SITE_URL}/${p}`, at: undefined })),
      ...(await publicCategories()).map(c => ({ loc: `${SITE_URL}/shop/category/${c.slug}`, at: undefined })),
      ...products.map(p => ({ loc: `${SITE_URL}/shop/${encodeURIComponent(p.product_id ?? p._id)}`, at: p.updated_at as unknown })),
    ];
    const lastmod = (at: unknown) => { const d = new Date(at as string); return at && !isNaN(+d) ? `<lastmod>${d.toISOString().slice(0, 10)}</lastmod>` : ''; };
    return new NextResponse(
      `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.map(u => `<url><loc>${u.loc}</loc>${lastmod(u.at)}</url>`).join('\n')}\n</urlset>\n`,
      { headers: { 'Content-Type': 'application/xml; charset=utf-8' } },
    );
  } catch (error) {
    console.error('sitemap', error);
    return new NextResponse(null, { status: 503 });
  }
}
