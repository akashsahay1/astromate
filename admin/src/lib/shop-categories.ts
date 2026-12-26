// Shop categories: the admin form's rules, and the public list the website shows (menu, buttons, category pages, sitemap).
import type { Collection, Document, ObjectId } from 'mongodb';
import DatabaseService from '@/lib/database';
import { PUBLIC_PRODUCT_FILTER } from '@/lib/products';

export const SITE_URL = 'https://astromate.online';

export const slugify = (s: string) =>
  s.toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').replace(/&/g, ' and ').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');

const TEXT_FIELDS = ['name_hi', 'description', 'description_hi', 'seo_title', 'seo_description'] as const;
const escapeRegex = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/**
 * What the admin form may save, checked. `current` is the saved category when editing.
 * Fields that are not sent keep their saved value. A changed web address keeps the old one in old_slugs, so it can forward.
 */
export async function categoryFromForm(
  body: Record<string, unknown>, categories: Collection<Document>, current?: Document,
): Promise<{ error: string; status: number } | { data: Document }> {
  const name = String(body.name ?? '').trim();
  if (!name) return { error: 'Category name is required', status: 400 };
  const slug = slugify(String(body.slug ?? '').trim() || String(current?.slug ?? '') || name);
  if (!slug) return { error: 'Write the web address in English letters, e.g. bracelets', status: 400 };
  const others: Document = current ? { _id: { $ne: current._id as ObjectId } } : {};
  if (await categories.findOne({ ...others, name: { $regex: new RegExp(`^${escapeRegex(name)}$`, 'i') } })) {
    return { error: 'A category with this name already exists', status: 409 };
  }
  if (await categories.findOne({ ...others, $or: [{ slug }, { slug: { $exists: false }, name: { $regex: new RegExp(`^${slug.split('-').map(escapeRegex).join('[^a-z0-9]+')}$`, 'i') } }] })) {
    return { error: 'Another category already uses this web address', status: 409 };
  }
  const data: Document = { name, slug, is_active: body.is_active !== undefined ? body.is_active === true : current?.is_active ?? true, updated_at: new Date() };
  for (const k of TEXT_FIELDS) if (body[k] !== undefined || !current) data[k] = String(body[k] ?? '').trim();
  const before = current ? String(current.slug || slugify(String(current.name))) : slug;
  data.old_slugs = [...new Set([...((current?.old_slugs as string[]) ?? []), before])].filter(s => s && s !== slug);
  return { data };
}

export type ShopCategory = {
  name: string; name_hi: string; slug: string; old_slugs: string[]; description: string; description_hi: string;
  seo_title: string; seo_description: string; product_count: number;
};

/** Categories that have products a customer can see, A to Z with "Others" last. A name that is only on products works too. */
export async function publicCategories(): Promise<ShopCategory[]> {
  const [products, saved] = await Promise.all([DatabaseService.getCollection('products'), DatabaseService.getCollection('product_categories')]);
  const [counts, docs] = await Promise.all([
    products.aggregate<{ _id: string; n: number }>([{ $match: PUBLIC_PRODUCT_FILTER }, { $group: { _id: '$category', n: { $sum: 1 } } }]).toArray(),
    saved.find({}).toArray(),
  ]);
  const byName = new Map(docs.map(d => [d.name as string, d]));
  const last = (c: ShopCategory) => Number(/^others?$/i.test(c.name));
  return counts
    .filter(c => c._id && byName.get(c._id)?.is_active !== false)
    .map(c => {
      const d: Document = byName.get(c._id) ?? {};
      const text = (k: string) => String(d[k] ?? '');
      return {
        name: c._id, slug: text('slug') || slugify(c._id), old_slugs: (d.old_slugs as string[]) ?? [], product_count: c.n,
        name_hi: text('name_hi'), description: text('description'), description_hi: text('description_hi'),
        seo_title: text('seo_title'), seo_description: text('seo_description'),
      };
    })
    .filter(c => c.slug)
    .sort((a, b) => last(a) - last(b) || a.name.localeCompare(b.name));
}
