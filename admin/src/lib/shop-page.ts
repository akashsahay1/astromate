// The website's index.html with a shop page's own title, description and content filled in, for Google and link previews.
// Apache sends astromate.online/shop… here; the website's script then takes over the page as usual.
import { readFile } from 'fs/promises';
import path from 'path';
import { ObjectId, type Document } from 'mongodb';
import DatabaseService from '@/lib/database';
import { PUBLIC_PRODUCT_FILTER } from '@/lib/products';
import { SITE_URL, publicCategories, type ShopCategory } from '@/lib/shop-categories';

const MEDIA_URL = 'https://api.astromate.online';
const SITE_INDEX = process.env.SITE_INDEX || path.join(process.cwd(), '..', 'site', 'index.html');

const esc = (s: unknown) => String(s ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const short = (s: string, n = 160) => { const t = s.replace(/\s+/g, ' ').trim(); return t.length <= n ? t : `${t.slice(0, n - 1).replace(/\s+\S*$/, '')}…`; };
const rupees = (n: unknown) => `₹${Number(n).toLocaleString('en-IN')}`;

export type ShopPage =
  | { redirect: string }
  | { status: number; title: string; description: string; url: string; image?: string; body: string; data: object[] };

async function withImages(products: Document[]): Promise<Document[]> {
  const ids = products.map(p => p.image_id).filter(Boolean);
  const objectIds = ids.filter(i => ObjectId.isValid(i)).map(i => new ObjectId(i));
  const media = ids.length ? await (await DatabaseService.getCollection('media')).find({ $or: [{ media_id: { $in: ids.map(String) } }, { _id: { $in: objectIds } }] }).toArray() : [];
  const url = new Map(media.flatMap(m => [[String(m.media_id), m.file_path], [String(m._id), m.file_path]]));
  return products.map(p => ({ ...p, image: url.get(String(p.image_id)) ? `${MEDIA_URL}${url.get(String(p.image_id))}` : undefined }));
}

const productUrl = (p: Document) => `${SITE_URL}/shop/${encodeURIComponent(p.product_id ?? p._id)}`;
const crumbs = (...items: [string, string][]) => ({
  '@context': 'https://schema.org', '@type': 'BreadcrumbList',
  itemListElement: items.map(([name, item], i) => ({ '@type': 'ListItem', position: i + 1, name, item })),
});
const path_ = (items: [string, string][], last: string) => `<p>${items.map(([n, u]) => `<a href="${esc(u)}">${esc(n)}</a>`).join(' / ')} / ${esc(last)}</p>`;
const menu = (cats: ShopCategory[]) => `<p>${cats.map(c => `<a href="/shop/category/${esc(c.slug)}">${esc(c.name)}</a>`).join(' · ')}</p>`;
const list = (products: Document[]) => `<ul>${products.map(p => `<li><a href="${esc(productUrl(p))}">${p.image ? `<img src="${esc(p.image)}" alt="${esc(p.name)}" width="120" height="120" loading="lazy">` : ''} ${esc(p.name)}</a> ${esc(rupees(p.price))}</li>`).join('')}</ul>`;
const listData = (products: Document[]) => ({
  '@context': 'https://schema.org', '@type': 'ItemList',
  itemListElement: products.map((p, i) => ({ '@type': 'ListItem', position: i + 1, name: p.name, url: productUrl(p) })),
});
const HOME: [string, string] = ['Home', `${SITE_URL}/`];
const SHOP: [string, string] = ['Shop', `${SITE_URL}/shop`];

/** parts: [] = /shop, ['category', slug], [product id] */
export async function shopPage(parts: string[]): Promise<ShopPage> {
  const products = await DatabaseService.getCollection('products');
  const cats = await publicCategories();
  const missing: ShopPage = { status: 404, title: 'Page not found | Astromate', description: '', url: '', body: `<h1>Page not found</h1><p><a href="/shop">Shop</a></p>`, data: [] };

  if (parts.length === 0) {
    const all = await withImages(await products.find(PUBLIC_PRODUCT_FILTER).sort({ created_at: -1 }).limit(100).toArray());
    return {
      status: 200, url: SHOP[1], title: 'Shop Rudraksha, Gemstones, Yantras and Pooja Essentials | Astromate',
      description: short(`Shop ${cats.map(c => c.name.toLowerCase()).join(', ')} and more online at Astromate.`),
      image: all[0]?.image, body: `<h1>Shop</h1>${menu(cats)}${list(all)}`, data: [crumbs(HOME, SHOP), listData(all)],
    };
  }

  if (parts[0] === 'category') {
    const cat = parts.length === 2 ? cats.find(c => c.slug === parts[1]) : undefined;
    if (!cat) {
      const moved = parts.length === 2 ? cats.find(c => c.old_slugs.includes(parts[1])) : undefined;
      return moved ? { redirect: `${SITE_URL}/shop/category/${moved.slug}` } : missing;
    }
    const items = await withImages(await products.find({ ...PUBLIC_PRODUCT_FILTER, category: cat.name }).sort({ created_at: -1 }).limit(100).toArray());
    const url = `${SITE_URL}/shop/category/${cat.slug}`;
    return {
      status: 200, url, title: cat.seo_title || `${cat.name} Online | Astromate`,
      description: short(cat.seo_description || cat.description || `Shop ${cat.name.toLowerCase()} online at Astromate.`),
      image: items[0]?.image,
      body: `${path_([HOME, SHOP], cat.name)}<h1>${esc(cat.name)}</h1>${cat.description ? `<p>${esc(cat.description)}</p>` : ''}${list(items)}${menu(cats)}`,
      data: [crumbs(HOME, SHOP, [cat.name, url]), listData(items)],
    };
  }

  if (parts.length !== 1) return missing;
  const id = parts[0];
  const found = await products.findOne({ ...PUBLIC_PRODUCT_FILTER, $or: [{ product_id: id }, ...(ObjectId.isValid(id) ? [{ _id: new ObjectId(id) }] : [])] });
  if (!found) return missing;
  const [p] = await withImages([found]);
  const cat = cats.find(c => c.name === p.category);
  const trail: [string, string][] = [HOME, SHOP, ...(cat ? [[cat.name, `${SITE_URL}/shop/category/${cat.slug}`] as [string, string]] : [])];
  const url = productUrl(p), text = String(p.description ?? '');
  return {
    status: 200, url, title: `${short(String(p.name), 60)} | Astromate`, image: p.image,
    description: short(text || `Buy ${p.name} online at Astromate for ${rupees(p.price)}.`),
    body: `${path_(trail, p.name)}<h1>${esc(p.name)}</h1>${p.image ? `<img src="${esc(p.image)}" alt="${esc(p.name)}" width="320">` : ''}<p>${esc(rupees(p.price))}</p><p>${esc(text)}</p>`,
    // No star rating here: Google wants ratings only when they come from customer reviews on the page
    data: [crumbs(...trail, [p.name, url]), {
      '@context': 'https://schema.org', '@type': 'Product', name: p.name, description: text || undefined, image: p.image, sku: p.sku || undefined, category: p.category,
      offers: { '@type': 'Offer', url, price: Number(p.price), priceCurrency: 'INR', availability: `https://schema.org/${Number(p.stock_quantity) > 0 ? 'InStock' : 'OutOfStock'}` },
    }],
  };
}

export async function renderShopPage(page: Exclude<ShopPage, { redirect: string }>): Promise<string> {
  const tags = page.status === 200 ? [
    `<meta name="description" content="${esc(page.description)}" />`, `<link rel="canonical" href="${esc(page.url)}" />`,
    `<meta property="og:url" content="${esc(page.url)}" />`, `<meta property="og:title" content="${esc(page.title)}" />`, `<meta property="og:description" content="${esc(page.description)}" />`,
    ...(page.image ? [`<meta property="og:image" content="${esc(page.image)}" />`, `<meta name="twitter:image" content="${esc(page.image)}" />`] : []),
  ] : ['<meta name="robots" content="noindex" />'];
  const replaced = /<meta\s+(?:name="description"|property="og:(?:url|title|description)")[^>]*>\s*/g;
  const image = /<meta\s+(?:property="og:image"|name="twitter:image")[^>]*>\s*/g;
  // "<" is escaped so product text can never close the script tag
  const data = page.data.map(d => `<script type="application/ld+json">${JSON.stringify(d).replace(/</g, '\\u003c')}</script>`);
  let html = (await readFile(SITE_INDEX, 'utf8')).replace(replaced, '');
  if (page.status === 200 && page.image) html = html.replace(image, '');
  return html
    .replace(/<title>[\s\S]*?<\/title>/, () => `<title>${esc(page.title)}</title>\n    ${[...tags, ...data].join('\n    ')}`)
    .replace('<div id="root"></div>', () => `<div id="root"><div style="max-width:1200px;margin:0 auto;padding:24px;font-family:Poppins,sans-serif">${page.body}</div></div>`);
}
