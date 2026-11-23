'use client';

import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, MiniStats, Card, Toolbar, SearchBox, Pills, DataTable, Pager, Button, Tag, Tile, Spinner, Empty,
  confirm, toast, fmtDate, downloadCsv, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';
import { useProductReview, SellerTag, ApprovalTag, type Seller } from './_ProductReview';

type Product = {
  _id: string; name: string; description?: string; price: number; compare_price?: number; category: string; brand?: string; sku?: string;
  featured_image?: string | null; stock_quantity: number; is_active: boolean; is_featured?: boolean; is_bestseller?: boolean; total_sales?: number; created_at: string;
  approval_status?: string; approval_note?: string; seller?: Seller;
};
type ListRes = { products: Product[]; pagination: { total: number; page: number; totalPages: number } };
type Quick = 'all' | 'true' | 'false';
type Approval = '' | 'pending' | 'rejected';

const rs = (n?: number) => `₹${Number(n ?? 0).toLocaleString('en-IN')}`;
const off = (p: Product) => (p.compare_price && p.compare_price > p.price ? Math.round((1 - p.price / p.compare_price) * 100) : 0);
const stockTone = (n: number) => (n > 10 ? 'success' : n > 0 ? 'warning' : 'danger');

export default function ProductsPage() {
  const [rows, setRows] = useState<Product[]>([]);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(30);
  const [meta, setMeta] = useState({ total: 0, totalPages: 1 });
  const [search, setSearch] = useState('');
  const [category, setCategory] = useState('');
  const [quick, setQuick] = useState<Quick>('all');
  const [approval, setApproval] = useState<Approval>('');
  const [view, setView] = useState<'grid' | 'table'>('grid');
  const [selected, setSelected] = useState<string[]>([]);
  const [busy, setBusy] = useState('');
  const [categories, setCategories] = useState<string[]>([]);
  const [counts, setCounts] = useState({ total: 0, active: 0, hidden: 0, pending: 0, rejected: 0 });

  const params = useCallback((p: number, l: number) => qs({ page: p, limit: l, search: search.trim(), category, approval, active: quick === 'all' ? '' : quick }), [search, category, quick, approval]);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/admin/products?${params(p, l)}`);
      setRows(r.products);
      setMeta({ total: r.pagination.total, totalPages: r.pagination.totalPages || 1 });
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [page, limit, params]);

  const loadCounts = useCallback(async () => {
    const count = async (active: string, appr = '') => (await api<ListRes>(`/api/admin/products?${qs({ limit: 1, active, approval: appr })}`)).pagination.total;
    try {
      const [total, active, hidden, pending, rejected] = await Promise.all([count(''), count('true'), count('false'), count('', 'pending'), count('', 'rejected')]);
      setCounts({ total, active, hidden, pending, rejected });
    } catch { /* hero keeps zeros */ }
  }, []);

  useEffect(() => {
    loadCounts();
    api<{ categories: { name: string }[] }>('/api/admin/products/categories').then(d => setCategories(d.categories.map(c => c.name))).catch(() => {});
  }, [loadCounts]);
  useEffect(() => { const t = setTimeout(() => { setPage(1); setSelected([]); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, category, quick, approval]); // eslint-disable-line react-hooks/exhaustive-deps
  const review = useProductReview(() => { load(); loadCounts(); });

  const go = (p: number) => { setPage(p); setSelected([]); load(p); };

  const remove = async (ids: string[]) => {
    if (!await confirm({ title: ids.length > 1 ? `Delete ${ids.length} products?` : 'Delete this product?', text: 'Removed from the shop in the app and website. This cannot be undone.', confirmLabel: 'Delete', danger: true })) return;
    setBusy('delete');
    const res = await Promise.allSettled(ids.map(id => api(`/api/admin/products/${id}`, { method: 'DELETE' })));
    const failed = res.filter(r => r.status === 'rejected').length;
    if (failed) toast.err(`${ids.length - failed} deleted, ${failed} failed`); else toast.ok(ids.length > 1 ? `${ids.length} products deleted` : 'Product deleted');
    setSelected([]); setBusy(''); load(); loadCounts();
  };

  const toggleActive = async (p: Product) => {
    setBusy(p._id);
    try {
      await api(`/api/admin/products/${p._id}`, { method: 'PUT', body: { is_active: !p.is_active } });
      toast.ok(p.is_active ? `${p.name} hidden from the shop` : `${p.name} is live`);
      load(); loadCounts();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };

  const exportCsv = async () => {
    try {
      const r = await api<ListRes>(`/api/admin/products?${params(1, 1000)}`);
      downloadCsv(`products-${new Date().toISOString().slice(0, 10)}.csv`, ['Name', 'Category', 'Brand', 'SKU', 'Price', 'Compare price', 'Stock', 'Active', 'Seller', 'Approval', 'Created'],
        r.products.map(p => [p.name, p.category, p.brand, p.sku, p.price, p.compare_price, p.stock_quantity, p.is_active ? 'yes' : 'no', p.seller ? p.seller.business_name || p.seller.user_id : 'Platform', p.approval_status || 'approved', fmtDate(p.created_at)]));
    } catch (e) { toast.err((e as Error).message); }
  };

  const columns: Column<Product>[] = [
    { key: 'name', header: 'Product', render: p => (
      <span className="ds-row" style={{ flexWrap: 'nowrap', minWidth: 220 }}>
        {/* eslint-disable-next-line @next/next/no-img-element -- media can live on any host */}
        {p.featured_image ? <img src={p.featured_image} alt="" width={44} height={44} style={{ objectFit: 'cover', borderRadius: 10, flexShrink: 0 }} /> : <span aria-hidden style={{ fontSize: 26 }}>🪔</span>}
        <span style={{ minWidth: 0 }}>
          <strong style={{ color: 'var(--am-ink)' }}>{p.name}</strong>
          <span className="ds-muted" style={{ display: 'block', fontSize: 12 }}>{(p.description || '').slice(0, 60)}{(p.description || '').length > 60 ? '…' : ''}</span>
        </span>
      </span>) },
    { key: 'category', header: 'Category', render: p => <Tag tone="gold">{p.category}</Tag> },
    { key: 'seller', header: 'Seller', render: p => <span className="ds-row" style={{ gap: 6 }}><SellerTag seller={p.seller} /><ApprovalTag status={p.approval_status} /></span> },
    { key: 'price', header: 'Price', align: 'right', render: p => <span>{rs(p.price)}{off(p) > 0 && <span className="ds-muted" style={{ display: 'block', fontSize: 12, textDecoration: 'line-through' }}>{rs(p.compare_price)}</span>}</span> },
    { key: 'stock', header: 'Stock', render: p => <Tag tone={stockTone(p.stock_quantity)}>{p.stock_quantity}</Tag> },
    { key: 'status', header: 'Status', render: p => <Tag tone={p.is_active ? 'success' : 'neutral'} dot>{p.is_active ? 'Active' : 'Hidden'}</Tag> },
    { key: 'created', header: 'Created', render: p => fmtDate(p.created_at) },
    { key: 'actions', header: '', align: 'right', render: p => (
      <span className="ds-row" style={{ justifyContent: 'flex-end', flexWrap: 'nowrap' }}>
        {p.approval_status !== 'approved' && review.actions(p)}
        <Button variant="soft" size="sm" href={`/products/edit/${p._id}`}>Edit</Button>
        <Button variant="icon" loading={busy === p._id} onClick={() => toggleActive(p)} aria-label={p.is_active ? `Hide ${p.name}` : `Show ${p.name}`}>{p.is_active ? '⏸' : '▶'}</Button>
        <Button variant="icon" onClick={() => remove([p._id])} aria-label={`Delete ${p.name}`}>🗑</Button>
      </span>) },
  ];

  return (
    <AdminLayout pageTitle="Merchandise">
      <div className="ds-stack">
        <Hero title="Merchandise" subtitle="Bracelets, yantras, remedy kits and more — sold in the Astromate app and website." kicker="Shop"
          stats={[
            { label: 'Total products', value: counts.total, icon: '🛍' },
            { label: 'Active', value: counts.active, icon: '✅' },
            { label: 'Awaiting approval', value: counts.pending, icon: '⏳', note: counts.pending ? 'Seller products to review' : undefined, warn: !!counts.pending },
            { label: 'Categories', value: categories.length, icon: '🏷' },
          ]} />

        <SectionHeader icon="🛍" title="Products" subtitle={`${meta.total} shown with the current filters`}
          actions={<>
            <Button variant="ghost" icon="🏷" href="/products/categories">Categories</Button>
            <Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>
            <Button variant="gold" icon="+" href="/products/add">Add Product</Button>
          </>} />

        <MiniStats active={quick} onSelect={k => setQuick(k as Quick)} items={[
          { key: 'all', label: 'All products', value: counts.total, icon: '🛍' },
          { key: 'true', label: 'Active', value: counts.active, icon: '✅' },
          { key: 'false', label: 'Hidden', value: counts.hidden, icon: '⏸' },
        ]} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search name or description" />
            <Pills value={approval} onChange={setApproval} options={[
              { value: '', label: 'All' }, { value: 'pending', label: 'Pending approval', count: counts.pending }, { value: 'rejected', label: 'Rejected', count: counts.rejected },
            ]} />
            <Pills value={view} onChange={setView} options={[{ value: 'grid', label: '▦ Grid' }, { value: 'table', label: '☰ List' }]} />
          </Toolbar>
          {categories.length > 0 && (
            <div className="ds-toolbar" style={{ paddingTop: 0 }}>
              <Pills value={category} onChange={setCategory} options={[{ value: '', label: 'All' }, ...categories.map(c => ({ value: c, label: c }))]} />
            </div>
          )}

          {view === 'table' ? (
            <>
              {selected.length > 0 && (
                <div className="ds-toolbar" style={{ background: 'var(--am-indigo-soft)', borderTop: '1px solid var(--am-line)' }}>
                  <strong style={{ color: 'var(--am-indigo)' }}>{selected.length} selected</strong>
                  <span className="ds-spacer" />
                  <Button variant="danger" size="sm" loading={busy === 'delete'} onClick={() => remove(selected)}>Delete</Button>
                  <Button variant="ghost" size="sm" onClick={() => setSelected([])}>Clear</Button>
                </div>
              )}
              <DataTable columns={columns} rows={rows} rowKey={p => p._id} loading={loading} selectable selected={selected} onSelect={setSelected}
                empty={{ icon: '🛍', title: 'No products found', text: search || category ? 'Try a different search or category.' : 'Add your first product to open the shop.' }} />
            </>
          ) : (
            <div style={{ padding: 16, borderTop: '1px solid var(--am-line)' }}>
              {loading ? <Spinner /> : rows.length === 0 ? (
                <Empty icon="🛍" title="No products found" text={search || category ? 'Try a different search or category.' : 'Add your first product to open the shop.'}
                  action={<Button variant="gold" icon="+" href="/products/add">Add Product</Button>} />
              ) : (
                <div className="ds-tiles">
                  {rows.map(p => (
                    <Tile key={p._id} image={p.featured_image} title={p.name}
                      badge={p.approval_status && p.approval_status !== 'approved' ? <ApprovalTag status={p.approval_status} />
                        : off(p) > 0 ? <Tag tone="gold">{off(p)}% OFF</Tag> : !p.is_active ? <Tag tone="neutral">Hidden</Tag> : undefined}
                      actions={<>
                        {p.approval_status !== 'approved' && review.actions(p)}
                        <Button variant="soft" size="sm" href={`/products/edit/${p._id}`}>✏️ Edit</Button>
                        <Button variant="ghost" size="sm" loading={busy === p._id} onClick={() => toggleActive(p)}>{p.is_active ? '⏸ Hide' : '▶ Show'}</Button>
                        <span className="ds-spacer" />
                        <Button variant="icon" onClick={() => remove([p._id])} aria-label={`Delete ${p.name}`}>🗑</Button>
                      </>}>
                      <div className="ds-row" style={{ gap: 6 }}>
                        <Tag tone="gold">{p.category}</Tag>
                        <SellerTag seller={p.seller} />
                        {p.is_featured && <Tag tone="indigo">★ Featured</Tag>}
                        {p.is_bestseller && <Tag tone="info">Bestseller</Tag>}
                      </div>
                      <div>
                        <strong style={{ fontSize: 17, color: 'var(--am-indigo)' }}>{rs(p.price)}</strong>
                        {off(p) > 0 && <span className="ds-muted" style={{ marginLeft: 6, fontSize: 12, textDecoration: 'line-through' }}>{rs(p.compare_price)}</span>}
                      </div>
                      <span className="ds-row" style={{ gap: 6, fontSize: 12 }}>
                        <Tag tone={stockTone(p.stock_quantity)}>{p.stock_quantity > 0 ? `${p.stock_quantity} in stock` : 'Out of stock'}</Tag>
                        {!!p.total_sales && <span className="ds-muted">{p.total_sales} sold</span>}
                      </span>
                      {p.approval_status === 'rejected' && p.approval_note && <span className="ds-hint">Rejected: {p.approval_note}</span>}
                    </Tile>
                  ))}
                </div>
              )}
            </div>
          )}
          <Pager page={page} totalPages={meta.totalPages} total={meta.total} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); setSelected([]); load(1, n); }} />
        </Card>
      </div>
      {review.modal}
    </AdminLayout>
  );
}
