'use client';

// Shared add/edit product form (/products/add, /products/edit/[id]).
import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import MediaLibrary from '@/components/admin/MediaLibrary';
import { SectionHeader, Card, Button, Field, Input, Select, Textarea, Toggle, ChipInput, KV, Spinner, Empty, toast } from '@/components/ds';
import { api } from '@/lib/admin-api';
import { useProductReview, SellerTag, ApprovalTag, type Seller } from './_ProductReview';

type Img = { id: string; url: string };
type Form = {
  name: string; description: string; category: string; brand: string; tags: string[]; sku: string; barcode: string;
  price: string; compare_price: string; cost_price: string; stock_quantity: string; status: string;
  is_active: boolean; is_featured: boolean; is_bestseller: boolean;
  material: string; weight: string; dimensions: string; color: string; size: string; warranty: string; return_policy: string; care_instructions: string;
  shipping_weight: string; shipping_cost: string; shipping_class: string; free_shipping: boolean;
};
type Product = Partial<Record<keyof Form, unknown>> & {
  image_id?: string | null; image_url?: string | null; featured_image?: string | null; gallery?: { id: string; url: string | null }[];
  rating?: number; total_reviews?: number; total_sales?: number; original_price?: unknown;
  _id?: string; approval_status?: string; approval_note?: string; seller?: Seller & { email_address?: string; phone_number?: string };
};
type ReviewInfo = Required<Pick<Product, '_id'>> & Pick<Product, 'approval_status' | 'approval_note' | 'seller'>;

const EMPTY: Form = {
  name: '', description: '', category: '', brand: '', tags: [], sku: '', barcode: '', price: '', compare_price: '', cost_price: '', stock_quantity: '', status: 'draft',
  is_active: true, is_featured: false, is_bestseller: false, material: '', weight: '', dimensions: '', color: '', size: '', warranty: '', return_policy: '', care_instructions: '',
  shipping_weight: '', shipping_cost: '', shipping_class: 'standard', free_shipping: false,
};
const str = (v: unknown) => (v === undefined || v === null ? '' : String(v));
const num = (v: string) => (v.trim() === '' ? undefined : Number(v));

export default function ProductForm({ id }: { id?: string }) {
  const router = useRouter();
  const [f, setF] = useState<Form>(EMPTY);
  const [primary, setPrimary] = useState<Img | null>(null);
  const [gallery, setGallery] = useState<Img[]>([]);
  const [stats, setStats] = useState<{ rating: number; total_reviews: number; total_sales: number } | null>(null);
  const [categories, setCategories] = useState<string[]>([]);
  const [picker, setPicker] = useState<'primary' | 'gallery' | null>(null);
  const [errors, setErrors] = useState<Partial<Record<keyof Form, string>>>({});
  const [loading, setLoading] = useState(!!id);
  const [missing, setMissing] = useState(false);
  const [saving, setSaving] = useState(false);
  const [review, setReview] = useState<ReviewInfo | null>(null);
  const [reload, setReload] = useState(0);
  const reviewer = useProductReview(() => setReload(n => n + 1));

  useEffect(() => {
    api<{ categories: { name: string }[] }>('/api/admin/products/categories').then(d => setCategories(d.categories.map(c => c.name))).catch(e => toast.err(e.message));
    if (!id) return;
    api<{ product: Product }>(`/api/admin/products/${id}`).then(({ product: p }) => {
      setF(Object.fromEntries(Object.entries(EMPTY).map(([k, d]) => {
        const v = p[k as keyof Form];
        return [k, typeof d === 'boolean' ? (v === undefined ? d : !!v) : Array.isArray(d) ? (Array.isArray(v) ? v : str(v).split(',').map(s => s.trim()).filter(Boolean)) : str(v ?? (k === 'compare_price' ? p.original_price : undefined))];
      })) as Form);
      // image_id is the media id the app/website read; legacy products only have a plain image_url
      const url = p.featured_image || p.image_url;
      setPrimary(url ? { id: p.image_id || '', url } : null);
      setGallery((p.gallery || []).filter(g => g.url).map(g => ({ id: g.id, url: g.url as string })));
      if (p.seller) setReview({ _id: p._id || id, approval_status: p.approval_status, approval_note: p.approval_note, seller: p.seller });
      if (p.rating || p.total_reviews || p.total_sales) setStats({ rating: p.rating || 0, total_reviews: p.total_reviews || 0, total_sales: p.total_sales || 0 });
    }).catch(e => { toast.err(e.message); setMissing(true); }).finally(() => setLoading(false));
  }, [id, reload]);

  const set = <K extends keyof Form>(k: K, v: Form[K]) => { setF(x => ({ ...x, [k]: v })); setErrors(x => ({ ...x, [k]: undefined })); };
  const text = (k: keyof Form, label: string, o: { required?: boolean; type?: string; placeholder?: string; full?: boolean; hint?: string; step?: string } = {}) => (
    <Field label={label} htmlFor={`p-${k}`} required={o.required} error={errors[k]} full={o.full} hint={o.hint}>
      <Input id={`p-${k}`} type={o.type} min={o.type === 'number' ? 0 : undefined} step={o.step} placeholder={o.placeholder} value={f[k] as string} invalid={!!errors[k]} onChange={e => set(k, e.target.value as never)} />
    </Field>
  );

  const pick = (url: string, mediaId?: string) => {
    if (!mediaId) return toast.err('That file has no media id — upload it again from the media library');
    if (picker === 'primary') setPrimary({ id: mediaId, url });
    else if (!gallery.some(g => g.id === mediaId)) setGallery([...gallery, { id: mediaId, url }]);
    setPicker(null);
  };

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    const err: typeof errors = {};
    if (!f.name.trim()) err.name = 'Product name is required';
    if (!f.description.trim()) err.description = 'Description is required';
    if (!f.category) err.category = 'Please select a category';
    if (!(Number(f.price) > 0)) err.price = 'Enter a price above 0';
    if (f.stock_quantity.trim() === '' || Number(f.stock_quantity) < 0) err.stock_quantity = 'Enter the stock (0 or more)';
    setErrors(err);
    if (Object.keys(err).length) return toast.err(Object.values(err)[0] as string);
    setSaving(true);
    const compare = num(f.compare_price);
    const body = {
      ...f, name: f.name.trim(), price: Number(f.price), compare_price: compare, original_price: compare, cost_price: num(f.cost_price),
      stock_quantity: parseInt(f.stock_quantity, 10), weight: num(f.weight), shipping_weight: num(f.shipping_weight), shipping_cost: num(f.shipping_cost),
      image_id: primary?.id || null, image_url: primary && !primary.id ? primary.url : '', images: gallery.map(g => g.id),
    };
    try {
      await api(id ? `/api/admin/products/${id}` : '/api/admin/products', { method: id ? 'PUT' : 'POST', body });
      toast.ok(id ? 'Product updated' : 'Product created');
      router.push('/products');
    } catch (e2) { toast.err((e2 as Error).message); setSaving(false); }
  };

  const title = id ? 'Edit Product' : 'Add Product';
  if (loading || missing) {
    return <AdminLayout pageTitle={title}>{loading ? <Spinner label="Loading product…" /> : <Empty icon="🛍" title="Product not found" action={<Button href="/products">Back to products</Button>} />}</AdminLayout>;
  }

  const thumb = (img: Img, label: string, onRemove: () => void) => (
    <div key={img.id || img.url} style={{ position: 'relative', width: 140 }}>
      {/* eslint-disable-next-line @next/next/no-img-element -- media can live on any host */}
      <img src={img.url} alt={label} style={{ width: 140, height: 140, objectFit: 'cover', borderRadius: 14, border: '1px solid var(--am-line)' }} />
      <Button variant="icon" onClick={onRemove} aria-label={`Remove ${label}`} style={{ position: 'absolute', top: 6, right: 6, background: '#fff', width: 30, height: 30 }}>✕</Button>
    </div>
  );

  return (
    <AdminLayout pageTitle={title}>
      <form className="ds-stack" onSubmit={save} noValidate>
        <SectionHeader icon="🛍" title={id ? f.name || title : 'New product'} subtitle={id ? 'Update the product shown in the app and website shop.' : 'Create a product for the app and website shop.'}
          actions={<><Button variant="ghost" href="/products">Cancel</Button><Button type="submit" variant="gold" loading={saving}>{id ? 'Save changes' : 'Create product'}</Button></>} />

        {review && (
          <Card title="Seller product review" subtitle="Seller products are hidden from the shop until approved."
            actions={<span className="ds-row" style={{ gap: 6 }}><SellerTag seller={review.seller} /><ApprovalTag status={review.approval_status} /></span>}>
            <div className="ds-stack" style={{ gap: 12 }}>
              <KV rows={[
                ['Seller', review.seller?.business_name || '—'], ['Seller ID', <span key="i" className="ds-mono">{review.seller?.display_id || review.seller?.user_id}</span>],
                ['Contact', [review.seller?.email_address, review.seller?.phone_number].filter(Boolean).join(' · ') || '—'],
                ['Review status', review.approval_status === 'pending' ? 'Pending approval' : review.approval_status === 'rejected' ? 'Rejected' : 'Approved'],
                ...(review.approval_status === 'rejected' && review.approval_note ? [['Reason given', review.approval_note] as [string, string]] : []),
              ]} />
              <div className="ds-row" style={{ gap: 8 }}>{reviewer.actions({ ...review, name: f.name || 'this product' }, 'md')}</div>
            </div>
          </Card>
        )}

        <Card title="Basic information">
          <div className="ds-form">
            {text('name', 'Product name', { required: true })}
            <Field label="Category" htmlFor="p-category" required error={errors.category}>
              <Select id="p-category" value={f.category} invalid={!!errors.category} onChange={e => set('category', e.target.value)}>
                <option value="">Select category</option>
                {[...new Set([...categories, ...(f.category ? [f.category] : [])])].map(c => <option key={c}>{c}</option>)}
              </Select>
            </Field>
            <Field label="Description" htmlFor="p-description" required error={errors.description} full>
              <Textarea id="p-description" rows={4} value={f.description} invalid={!!errors.description} onChange={e => set('description', e.target.value)} />
            </Field>
            {text('brand', 'Brand', { placeholder: 'Enter brand name' })}
            <Field label="Tags" hint="Type a tag and press Enter"><ChipInput value={f.tags} onChange={v => set('tags', v)} placeholder="e.g. rudraksha" /></Field>
            {text('sku', 'SKU')}
            {text('barcode', 'Barcode')}
          </div>
        </Card>

        <Card title="Pricing & inventory">
          <div className="ds-form">
            {text('price', 'Price (₹)', { required: true, type: 'number', step: '0.01' })}
            {text('compare_price', 'Compare-at price (₹)', { type: 'number', step: '0.01', hint: 'Shown struck through; sets the % OFF badge' })}
            {text('cost_price', 'Cost price (₹)', { type: 'number', step: '0.01', hint: 'Internal only' })}
            {text('stock_quantity', 'Stock quantity', { required: true, type: 'number' })}
            <Field label="Product status" htmlFor="p-status">
              <Select id="p-status" value={f.status} onChange={e => set('status', e.target.value)}>
                <option value="draft">Draft</option><option value="active">Active</option><option value="archived">Archived</option>
              </Select>
            </Field>
            <div className="ds-field" style={{ justifyContent: 'flex-end', gap: 10 }}>
              <Toggle checked={f.is_active} onChange={v => set('is_active', v)} label="Visible in the shop" />
              <Toggle checked={f.is_featured} onChange={v => set('is_featured', v)} label="Featured" />
              <Toggle checked={f.is_bestseller} onChange={v => set('is_bestseller', v)} label="Bestseller" />
            </div>
          </div>
          {stats && (
            <div style={{ marginTop: 16 }}>
              <KV rows={[['Average rating', stats.rating], ['Reviews', stats.total_reviews], ['Units sold', stats.total_sales]]} />
            </div>
          )}
        </Card>

        <Card title="Images" subtitle="Square images of at least 800×800px work best (JPG, PNG or WebP).">
          <div className="ds-stack" style={{ gap: 18 }}>
            <div>
              <div className="ds-label" style={{ marginBottom: 8 }}>Main image</div>
              <div className="ds-row" style={{ alignItems: 'flex-end' }}>
                {primary && thumb(primary, 'main image', () => setPrimary(null))}
                <Button variant="soft" icon="🖼" onClick={() => setPicker('primary')}>{primary ? 'Change main image' : 'Choose main image'}</Button>
              </div>
            </div>
            <div>
              <div className="ds-label" style={{ marginBottom: 8 }}>Gallery</div>
              <div className="ds-row" style={{ alignItems: 'flex-end' }}>
                {gallery.map((g, i) => thumb(g, `gallery image ${i + 1}`, () => setGallery(gallery.filter(x => x.id !== g.id))))}
                <Button variant="ghost" icon="+" onClick={() => setPicker('gallery')}>Add image</Button>
              </div>
            </div>
          </div>
        </Card>

        <Card title="Product details">
          <div className="ds-form">
            {text('material', 'Material', { placeholder: 'e.g. Sterling silver' })}
            {text('weight', 'Weight', { type: 'number', step: '0.01' })}
            {text('dimensions', 'Dimensions', { placeholder: 'e.g. 10 × 5 × 2 cm' })}
            {text('color', 'Color')}
            {text('size', 'Size')}
            {text('warranty', 'Warranty')}
            {text('return_policy', 'Return policy', { full: true })}
            <Field label="Care instructions" htmlFor="p-care" full>
              <Textarea id="p-care" rows={3} value={f.care_instructions} onChange={e => set('care_instructions', e.target.value)} />
            </Field>
          </div>
        </Card>

        <Card title="Shipping">
          <div className="ds-form">
            {text('shipping_weight', 'Shipping weight (kg)', { type: 'number', step: '0.01' })}
            {text('shipping_cost', 'Shipping cost (₹)', { type: 'number', step: '0.01' })}
            <Field label="Shipping class" htmlFor="p-ship">
              <Select id="p-ship" value={f.shipping_class} onChange={e => set('shipping_class', e.target.value)}>
                <option value="standard">Standard</option><option value="express">Express</option><option value="overnight">Overnight</option><option value="free">Free shipping</option>
              </Select>
            </Field>
            <div className="ds-field" style={{ justifyContent: 'flex-end' }}><Toggle checked={f.free_shipping} onChange={v => set('free_shipping', v)} label="Free shipping" /></div>
          </div>
        </Card>

        <div className="ds-row" style={{ justifyContent: 'flex-end' }}>
          <Button variant="ghost" href="/products">Cancel</Button>
          <Button type="submit" variant="gold" loading={saving}>{id ? 'Save changes' : 'Create product'}</Button>
        </div>
      </form>

      {reviewer.modal}
      <MediaLibrary isOpen={!!picker} onClose={() => setPicker(null)} onSelect={pick} selectedImage={picker === 'primary' ? primary?.url : ''} />
    </AdminLayout>
  );
}
