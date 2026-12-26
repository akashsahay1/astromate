// Shop categories: admin add / edit rules, the public list, the pages sent to Google, forwarding of old addresses, sitemap.
// Adds a throwaway category + product, removed afterwards. Run from admin/ against a TEST database only (the product is public while it runs):
// PORT=4101 DB_NAME=astromate_shop_test node scripts/test-shop-categories.mjs
import dotenv from 'dotenv';
import mongodb from 'mongodb';
import jwt from 'jsonwebtoken';
dotenv.config({ path: '.env', quiet: true });
if (!/test/.test(process.env.DB_NAME)) { console.error('Use a test database (DB_NAME with "test" in it).'); process.exit(1); }

const HOST = `http://127.0.0.1:${process.env.PORT}`, ID = 'test_shopcat_admin';
const c = await mongodb.MongoClient.connect(process.env.MONGODB_URL);
const db = c.db(process.env.DB_NAME), cats = db.collection('product_categories'), products = db.collection('products');
const token = jwt.sign({ userId: ID, user_type: 'administrator', full_name: 'T' }, process.env.JWT_SECRET, { issuer: 'astromate-api', audience: 'astromate-app', expiresIn: '1h' });
const { csrfToken } = await (await fetch(HOST + '/api/csrf')).json();
const api = async (method, path, body) => {
  const r = await fetch(HOST + path, { method, headers: { 'Content-Type': 'application/json', 'x-csrf-token': csrfToken, Cookie: `auth-token=${token}; csrf-token=${encodeURIComponent(csrfToken)}` }, body: body && JSON.stringify(body) });
  return { s: r.status, j: await r.json().catch(() => null) };
};
const page = async p => { const r = await fetch(`${HOST}/api/public/shop-page${p}`, { redirect: 'manual' }); return { s: r.status, to: r.headers.get('location'), html: await r.text() }; };
const list = async () => (await (await fetch(HOST + '/api/public/shop-categories')).json()).categories;
let fails = 0;
const ok = (name, cond, extra) => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`, cond ? '' : JSON.stringify(extra ?? '').slice(0, 400)); if (!cond) { fails++; process.exitCode = 1; } };
const clean = () => Promise.all([cats.deleteMany({ name: /^Zztest/ }), products.deleteMany({ product_id: 'product_zztest' }), db.collection('users').deleteMany({ user_id: ID })]);
await clean();
try {
  await db.collection('users').insertOne({ user_id: ID, user_type: 'administrator', account_status: 'active', full_name: 'T', email_address: 'test_shopcat@astromate.invalid', created_at: new Date() });
  const URL_ = '/api/admin/products/categories';
  let r = await api('POST', URL_, { name: 'Zztest Evil Eye & (New)', description: 'Intro <b>"x"</b>' });
  ok('add category', r.s === 201, r);
  const id = r.j.category_id;
  ok('web address made from the name', (await cats.findOne({ name: 'Zztest Evil Eye & (New)' }))?.slug === 'zztest-evil-eye-and-new');
  ok('same name refused (with brackets in it)', (await api('POST', URL_, { name: 'zztest evil eye & (new)' })).s === 409);
  ok('same web address refused', (await api('POST', URL_, { name: 'Zztest Other', slug: 'zztest-evil-eye-and-new' })).s === 409);
  ok('no English letters and no address refused', (await api('POST', URL_, { name: 'रत्न' })).s === 400);
  ok('empty category is not public', !(await list()).some(x => x.name.startsWith('Zztest')) && (await page('/category/zztest-evil-eye-and-new')).s === 404);

  await products.insertOne({ product_id: 'product_zztest', name: 'Zz </script><script>alert(1)</script>', description: 'D "q" <i>', category: 'Zztest Evil Eye & (New)', price: 1234, stock_quantity: 0, is_active: true, created_at: new Date() });
  ok('category with a product is public', (await list()).some(x => x.slug === 'zztest-evil-eye-and-new' && x.product_count === 1));
  let p = await page('/category/zztest-evil-eye-and-new');
  ok('category page has its own title, address, text and product', p.s === 200 && p.html.includes('<title>Zztest Evil Eye &#38; (New) Online | Astromate</title>') && p.html.includes('<link rel="canonical" href="https://astromate.online/shop/category/zztest-evil-eye-and-new" />') && /<h1>Zztest/.test(p.html) && p.html.includes('/shop/product_zztest'), p);
  ok('one title and one description only', p.html.match(/<title>/g).length === 1 && p.html.match(/name="description"/g).length === 1);
  ok('product text cannot add a script', !p.html.includes('<script>alert') && !p.html.includes('<b>"x"'));
  ok('website scripts are still there', /<script type="module"[^>]*src=/.test(p.html) && p.html.includes('<div id="root">'));
  for (const m of p.html.matchAll(/<script type="application\/ld\+json">(.*?)<\/script>/g)) JSON.parse(m[1]);
  p = await page('/product_zztest');
  const data = [...p.html.matchAll(/<script type="application\/ld\+json">(.*?)<\/script>/g)].map(m => JSON.parse(m[1])).find(x => x['@type'] === 'Product');
  ok('product page has price and stock for Google', p.s === 200 && data?.offers.price === 1234 && data.offers.availability.endsWith('OutOfStock') && !data.aggregateRating, data);

  r = await api('PUT', `${URL_}/${id}`, { name: 'Zztest Eyes', slug: 'Zztest Eyes', description: 'New', seo_title: 'My title', is_active: true });
  ok('rename + new address', r.s === 200 && (await products.findOne({ product_id: 'product_zztest' })).category === 'Zztest Eyes', r);
  p = await page('/category/zztest-evil-eye-and-new');
  ok('old address forwards', p.s === 301 && p.to === 'https://astromate.online/shop/category/zztest-eyes', p);
  ok('Google title is used', (await page('/category/zztest-eyes')).html.includes('<title>My title</title>'));
  r = await api('PUT', `${URL_}/${id}`, { name: 'Zztest Eyes', description: 'New 2' });
  ok('fields not sent keep their value', (await cats.findOne({ name: 'Zztest Eyes' })).seo_title === 'My title', r);
  let map = await (await fetch(HOST + '/api/public/sitemap')).text();
  ok('sitemap lists category and product', map.startsWith('<?xml') && map.includes('/shop/category/zztest-eyes</loc>') && map.includes('/shop/product_zztest</loc>'));

  await api('PUT', `${URL_}/${id}`, { name: 'Zztest Eyes', description: 'New', is_active: false });
  ok('switched-off category disappears', !(await list()).some(x => x.slug === 'zztest-eyes') && (await page('/category/zztest-eyes')).s === 404);
  await products.updateOne({ product_id: 'product_zztest' }, { $set: { approval_status: 'pending' } });
  p = await page('/product_zztest');
  ok('unapproved product is not found, and Google is told not to list it', p.s === 404 && p.html.includes('noindex'));
  ok('odd addresses are not found', (await page('/category')).s === 404 && (await page('/category/a/b')).s === 404 && (await page('/%24ne')).s === 404);
  ok('shop page', (await page('')).s === 200);
} finally { await clean(); await c.close(); }
console.log(fails ? `${fails} FAILED` : 'ALL PASSED');
