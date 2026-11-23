'use client';

// Shared add/edit category form (/products/categories/add, /products/categories/edit/[id]).
import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import { SectionHeader, Card, Button, Field, Input, Textarea, Toggle, Spinner, Empty, toast } from '@/components/ds';
import { api } from '@/lib/admin-api';

type Category = { name: string; description?: string; is_active: boolean; product_count?: number };

export default function CategoryForm({ id }: { id?: string }) {
  const router = useRouter();
  const [f, setF] = useState({ name: '', description: '', is_active: true });
  const [count, setCount] = useState(0);
  const [errors, setErrors] = useState<{ name?: string; description?: string }>({});
  const [loading, setLoading] = useState(!!id);
  const [missing, setMissing] = useState(false);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!id) return;
    api<{ category: Category }>(`/api/admin/products/categories/${id}`)
      .then(({ category: c }) => { setF({ name: c.name, description: c.description || '', is_active: c.is_active !== false }); setCount(c.product_count || 0); })
      .catch(e => { toast.err(e.message); setMissing(true); })
      .finally(() => setLoading(false));
  }, [id]);

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    const err = { name: f.name.trim() ? undefined : 'Category name is required', description: f.description.trim() ? undefined : 'Description is required' };
    setErrors(err);
    if (err.name || err.description) return toast.err((err.name || err.description) as string);
    setSaving(true);
    try {
      await api(id ? `/api/admin/products/categories/${id}` : '/api/admin/products/categories', { method: id ? 'PUT' : 'POST', body: { ...f, name: f.name.trim() } });
      toast.ok(id ? 'Category updated' : 'Category created');
      router.push('/products/categories');
    } catch (e2) { toast.err((e2 as Error).message); setSaving(false); }
  };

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
            <Field label="Category name" htmlFor="c-name" required error={errors.name} full>
              <Input id="c-name" value={f.name} invalid={!!errors.name} placeholder="e.g. Bracelet" onChange={e => setF({ ...f, name: e.target.value })} />
            </Field>
            <Field label="Description" htmlFor="c-desc" required error={errors.description} full>
              <Textarea id="c-desc" rows={4} value={f.description} invalid={!!errors.description} onChange={e => setF({ ...f, description: e.target.value })} />
            </Field>
            <div className="is-full"><Toggle checked={f.is_active} onChange={v => setF({ ...f, is_active: v })} label={f.is_active ? 'Active — shown in the shop' : 'Inactive — hidden from the shop'} /></div>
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
