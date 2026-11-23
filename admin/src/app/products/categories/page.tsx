'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import { Hero, SectionHeader, MiniStats, Card, Toolbar, SearchBox, DataTable, Pager, Button, Tag, confirm, toast, fmtDate, type Column } from '@/components/ds';
import { api } from '@/lib/admin-api';

type Category = { _id: string; name: string; description?: string; is_active: boolean; product_count?: number; created_at: string };
type Quick = 'all' | 'active' | 'inactive';

export default function CategoriesPage() {
  const router = useRouter();
  const [all, setAll] = useState<Category[]>([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState('');
  const [quick, setQuick] = useState<Quick>('all');
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(20);
  const [selected, setSelected] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);

  // The API returns every category (with product counts); search + paging happen here.
  const load = useCallback(async () => {
    setLoading(true);
    try { setAll((await api<{ categories: Category[] }>('/api/admin/products/categories')).categories); }
    catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, []);
  useEffect(() => { load(); }, [load]);
  useEffect(() => { setPage(1); setSelected([]); }, [search, quick, limit]);

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    return all.filter(c => (quick === 'all' || c.is_active === (quick === 'active')) && (!q || `${c.name} ${c.description || ''}`.toLowerCase().includes(q)));
  }, [all, search, quick]);
  const rows = filtered.slice((page - 1) * limit, page * limit);
  const active = all.filter(c => c.is_active).length;
  const products = all.reduce((n, c) => n + (c.product_count || 0), 0);

  const remove = async (ids: string[]) => {
    if (!await confirm({ title: ids.length > 1 ? `Delete ${ids.length} categories?` : 'Delete this category?', text: 'Categories that still have products cannot be deleted — move those products first.', confirmLabel: 'Delete', danger: true })) return;
    setBusy(true);
    const res = await Promise.allSettled(ids.map(id => api(`/api/admin/products/categories/${id}`, { method: 'DELETE' })));
    const errs = res.flatMap(r => (r.status === 'rejected' ? [(r.reason as Error).message] : []));
    if (errs.length) toast.err(ids.length > 1 ? `${ids.length - errs.length} deleted, ${errs.length} failed: ${errs[0]}` : errs[0]);
    else toast.ok(ids.length > 1 ? `${ids.length} categories deleted` : 'Category deleted');
    setSelected([]); setBusy(false); load();
  };

  const columns: Column<Category>[] = [
    { key: 'name', header: 'Category', render: c => <strong style={{ color: 'var(--am-ink)' }}>{c.name}</strong> },
    { key: 'desc', header: 'Description', render: c => <span className="ds-muted">{c.description || '—'}</span> },
    { key: 'count', header: 'Products', align: 'center', render: c => <Tag tone="indigo">{c.product_count ?? 0}</Tag> },
    { key: 'status', header: 'Status', render: c => <Tag tone={c.is_active ? 'success' : 'neutral'} dot>{c.is_active ? 'Active' : 'Inactive'}</Tag> },
    { key: 'created', header: 'Created', render: c => fmtDate(c.created_at) },
  ];

  return (
    <AdminLayout pageTitle="Product Categories">
      <div className="ds-stack">
        <Hero title="Product categories" subtitle="Group merchandise so customers can browse the shop by type." kicker="Shop"
          stats={[
            { label: 'Categories', value: all.length, icon: '🏷' },
            { label: 'Active', value: active, icon: '✅' },
            { label: 'Products categorised', value: products, icon: '🛍' },
          ]} />

        <SectionHeader icon="🏷" title="Categories" subtitle={`${filtered.length} shown`}
          actions={<>
            <Button variant="ghost" icon="←" href="/products">Products</Button>
            <Button variant="gold" icon="+" href="/products/categories/add">Add Category</Button>
          </>} />

        <MiniStats active={quick} onSelect={k => setQuick(k as Quick)} items={[
          { key: 'all', label: 'All', value: all.length, icon: '🏷' },
          { key: 'active', label: 'Active', value: active, icon: '✅' },
          { key: 'inactive', label: 'Inactive', value: all.length - active, icon: '⏸' },
        ]} />

        <Card flush>
          <Toolbar><SearchBox value={search} onChange={setSearch} placeholder="Search name or description" /></Toolbar>
          {selected.length > 0 && (
            <div className="ds-toolbar" style={{ background: 'var(--am-indigo-soft)', borderTop: '1px solid var(--am-line)' }}>
              <strong style={{ color: 'var(--am-indigo)' }}>{selected.length} selected</strong>
              <span className="ds-spacer" />
              <Button variant="danger" size="sm" loading={busy} onClick={() => remove(selected)}>Delete</Button>
              <Button variant="ghost" size="sm" onClick={() => setSelected([])}>Clear</Button>
            </div>
          )}
          <DataTable columns={[...columns, {
            key: 'actions', header: '', align: 'right', render: c => (
              <span className="ds-row" style={{ justifyContent: 'flex-end', flexWrap: 'nowrap' }} onClick={e => e.stopPropagation()}>
                <Button variant="soft" size="sm" href={`/products/categories/edit/${c._id}`}>Edit</Button>
                <Button variant="icon" onClick={() => remove([c._id])} aria-label={`Delete ${c.name}`}>🗑</Button>
              </span>),
          }]} rows={rows} rowKey={c => c._id} loading={loading} selectable selected={selected} onSelect={setSelected}
            onRowClick={c => router.push(`/products/categories/edit/${c._id}`)}
            empty={{ icon: '🏷', title: 'No categories found', text: search ? 'Try a different search.' : 'Add a category before adding products.' }} />
          <Pager page={page} totalPages={Math.max(1, Math.ceil(filtered.length / limit))} total={filtered.length} pageSize={limit} onPage={setPage} onPageSize={setLimit} />
        </Card>
      </div>
    </AdminLayout>
  );
}
