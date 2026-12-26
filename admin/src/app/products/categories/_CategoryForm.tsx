'use client';

// Shared add/edit category form (/products/categories/add, /products/categories/edit/[id]).
import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import { SectionHeader, Card, Button, Field, Input, Textarea, Toggle, Spinner, Empty, toast } from '@/components/ds';
import { api } from '@/lib/admin-api';

const EMPTY = { name: '', name_hi: '', slug: '', description: '', description_hi: '', seo_title: '', seo_description: '', is_active: true };
type Category = Partial<typeof EMPTY> & { name: string; product_count?: number };
// Same rule as the server (lib/shop-categories.ts), to show the web address while typing
const slugify = (v: string) => v.toLowerCase().replace(/&/g, ' and ').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');

export default function CategoryForm({ id }: { id?: string }) {
  const router = useRouter();
  const [f, setF] = useState(EMPTY);
  const [count, setCount] = useState(0);
  const [errors, setErrors] = useState<{ name?: string; description?: string }>({});
  const [loading, setLoading] = useState(!!id);
  const [missing, setMissing] = useState(false);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!id) return;
    api<{ category: Category }>(`/api/admin/products/categories/${id}`)
      .then(({ category: c }) => { setF(Object.fromEntries(Object.entries(EMPTY).map(([k, empty]) => [k, c[k as keyof typeof EMPTY] ?? empty])) as typeof EMPTY); setCount(c.product_count || 0); })
      .catch(e => { toast.err(e.message); setMissing(true); })
      .finally(() => setLoading(false));
  }, [id]);

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    const err = { name: f.name.trim() ? undefined : 'Category name is required', description: f.description.trim() ? undefined : 'Introduction is required' };
    setErrors(err);
    if (err.name || err.description) return toast.err((err.name || err.description) as string);
    setSaving(true);
    try {
      await api(id ? `/api/admin/products/categories/${id}` : '/api/admin/products/categories', { method: id ? 'PUT' : 'POST', body: f });
      toast.ok(id ? 'Category updated' : 'Category created');
      router.push('/products/categories');
    } catch (e2) { toast.err((e2 as Error).message); setSaving(false); }
  };

  const set = (k: keyof typeof EMPTY) => (e: { target: { value: string } }) => setF({ ...f, [k]: e.target.value });
  const slug = slugify(f.slug || f.name);
  const googleTitle = f.seo_title.trim() || `${f.name.trim() || 'Category'} Online | Astromate`;
  const about = f.seo_description.trim() || f.description.trim();
  const title = id ? 'Edit Category' : 'Add Category';
  if (loading || missing) {
    return <AdminLayout pageTitle={title}>{loading ? <Spinner label="Loading category…" /> : <Empty icon="🏷" title="Category not found" action={<Button href="/products/categories">Back to categories</Button>} />}</AdminLayout>;
  }

  return (
    <AdminLayout pageTitle={title}>
      <form className="ds-stack" onSubmit={save} noValidate style={{ maxWidth: 760 }}>
        <SectionHeader icon="🏷" title={id ? f.name || title : 'New category'} subtitle={id && count ? `Used by ${count} product${count === 1 ? '' : 's'} — renaming moves them too.` : 'Products are grouped by category in the shop.'} />
        <Card title="Category information">
          <div className="ds-form">
            <Field label="Category name" htmlFor="c-name" required error={errors.name}>
              <Input id="c-name" value={f.name} invalid={!!errors.name} placeholder="e.g. Bracelets" onChange={set('name')} />
            </Field>
            <Field label="Hindi name" htmlFor="c-name-hi" hint="If empty, the English name is shown.">
              <Input id="c-name-hi" lang="hi" value={f.name_hi} placeholder="e.g. ब्रेसलेट" onChange={set('name_hi')} />
            </Field>
            <Field label="Web address" htmlFor="c-slug" full hint={`astromate.online/shop/category/${slug || '…'}${id ? '. If you change it, the old address forwards to the new one.' : ''}`}>
              <Input id="c-slug" value={f.slug} placeholder={slugify(f.name) || 'e.g. bracelets'} onChange={set('slug')} />
            </Field>
            <Field label="Introduction" htmlFor="c-desc" required error={errors.description} full hint="Shows under the heading on the category page.">
              <Textarea id="c-desc" rows={3} value={f.description} invalid={!!errors.description} onChange={set('description')} />
            </Field>
            <Field label="Introduction in Hindi" htmlFor="c-desc-hi" full hint="If empty, the English introduction is shown.">
              <Textarea id="c-desc-hi" lang="hi" rows={3} value={f.description_hi} onChange={set('description_hi')} />
            </Field>
            <div className="is-full"><Toggle checked={f.is_active} onChange={v => setF({ ...f, is_active: v })} label={f.is_active ? 'Active — shown in the shop' : 'Inactive — hidden from the shop'} /></div>
          </div>
        </Card>
        <Card title="How it looks on Google">
          <div className="ds-form">
            <Field label="Google title" htmlFor="c-seo-title" full hint={`${googleTitle.length} of 60 letters. If empty, the category name is used.`}>
              <Input id="c-seo-title" value={f.seo_title} placeholder={googleTitle} onChange={set('seo_title')} />
            </Field>
            <Field label="Google description" htmlFor="c-seo-desc" full hint={`${about.length} of 160 letters. If empty, the introduction is used.`}>
              <Textarea id="c-seo-desc" rows={2} value={f.seo_description} placeholder={about} onChange={set('seo_description')} />
            </Field>
            <div className="is-full" aria-label="Preview" style={{ border: '1px solid var(--am-line)', borderRadius: 12, padding: '16px 18px', fontFamily: 'Arial, sans-serif', overflowWrap: 'anywhere' }}>
              <div style={{ fontSize: 13, color: '#4d5156' }}>https://astromate.online › shop › category › {slug || '…'}</div>
              <div style={{ fontSize: 20, lineHeight: 1.3, color: '#1a0dab', margin: '4px 0' }}>{googleTitle.length > 60 ? `${googleTitle.slice(0, 59)}…` : googleTitle}</div>
              <div style={{ fontSize: 14, lineHeight: 1.55, color: '#474747' }}>{about.length > 160 ? `${about.slice(0, 159)}…` : about}</div>
            </div>
          </div>
        </Card>
        <div className="ds-row" style={{ justifyContent: 'flex-end' }}>
          <Button variant="ghost" href="/products/categories">Cancel</Button>
          <Button type="submit" variant="gold" loading={saving}>{id ? 'Update category' : 'Add category'}</Button>
        </div>
      </form>
    </AdminLayout>
  );
}
