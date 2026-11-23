'use client';

// Merch sellers (user_type 'merch'): approve shops, see their product counts. Review happens on /accounts/edit-user.
import { useCallback, useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, MiniStats, Card, Toolbar, SearchBox, DataTable, Pager, Button, Tag, StatusTag, Person, Avatar,
  Drawer, KV, confirm, toast, fmtDate, downloadCsv, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

type Seller = {
  _id: string; user_id: string; display_id?: string; full_name: string; business_name?: string; gst_number?: string;
  email_address: string; phone_number?: string; profile_image?: string; account_status: string; verification_status: string;
  verification_status_message?: string; address?: string; city?: string; state?: string; zip?: string;
  bank_details?: { account_holder_name?: string; account_number?: string; bank_name?: string; ifsc_code?: string };
  pan_card_id?: string; created_at: string; profile_submitted_at?: string;
};
type ListRes = { data: { users: Seller[]; pagination: { totalPages: number; totalCount: number } } };
type Counts = Record<string, { total: number; pending: number }>;
type Quick = 'all' | 'active' | 'review' | 'rejected';
const QUICK: Record<Quick, Record<string, string>> = {
  all: {}, active: { accountStatus: 'active' }, review: { verificationStatus: 'review' }, rejected: { verificationStatus: 'rejected' },
};
const shop = (s: Seller) => s.business_name || s.full_name;
const mask = (v?: string) => (v ? `•••• ${v.slice(-4)}` : '—');

export default function SellersPage() {
  const router = useRouter();
  const [rows, setRows] = useState<Seller[]>([]);
  const [products, setProducts] = useState<Counts>({});
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(20);
  const [meta, setMeta] = useState({ totalPages: 1, totalCount: 0 });
  const [search, setSearch] = useState('');
  const [quick, setQuick] = useState<Quick>('all');
  const [view, setView] = useState<Seller | null>(null);
  const [counts, setCounts] = useState({ total: 0, active: 0, review: 0, rejected: 0, pendingProducts: 0 });

  const params = useCallback((p: number, l: number) => qs({ type: 'merch', page: p, limit: l, search: search.trim(), ...QUICK[quick] }), [search, quick]);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/users?${params(p, l)}`);
      setRows(r.data.users);
      setMeta({ totalPages: r.data.pagination.totalPages || 1, totalCount: r.data.pagination.totalCount });
      const ids = r.data.users.map(u => u.user_id).filter(Boolean);
      if (ids.length) api<{ counts: Counts }>(`/api/admin/products?${qs({ seller_counts: ids.join(',') })}`).then(d => setProducts(d.counts)).catch(() => setProducts({}));
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [page, limit, params]);

  const loadCounts = useCallback(async () => {
    const users = async (extra: Record<string, string>) => (await api<ListRes>(`/api/users?${qs({ type: 'merch', limit: 1, ...extra })}`)).data.pagination.totalCount;
    try {
      const [total, active, review, rejected, pendingProducts] = await Promise.all([
        users({}), users({ accountStatus: 'active' }), users({ verificationStatus: 'review' }), users({ verificationStatus: 'rejected' }),
        api<{ pagination: { total: number } }>(`/api/admin/products?${qs({ limit: 1, approval: 'pending' })}`).then(d => d.pagination.total),
      ]);
      setCounts({ total, active, review, rejected, pendingProducts });
    } catch { /* hero shows zeros */ }
  }, []);

  useEffect(() => { loadCounts(); }, [loadCounts]);
  useEffect(() => { const t = setTimeout(() => { setPage(1); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, quick]); // eslint-disable-line react-hooks/exhaustive-deps

  const go = (p: number) => { setPage(p); load(p); };

  const remove = async (s: Seller) => {
    if (!await confirm({ title: `Delete ${shop(s)}?`, text: 'The seller account is removed. Their products stay in the catalogue (hide them from Merchandise if needed). This cannot be undone.', confirmLabel: 'Delete', danger: true })) return;
    try {
      await api(`/api/users/${s._id}`, { method: 'DELETE' });
      toast.ok('Seller deleted');
      setView(null); load(); loadCounts();
    } catch (e) { toast.err((e as Error).message); }
  };

  const exportCsv = async () => {
    try {
      const r = await api<ListRes>(`/api/users?${params(1, 1000)}`);
      downloadCsv(`sellers-${new Date().toISOString().slice(0, 10)}.csv`,
        ['Business', 'Owner', 'ID', 'Email', 'Phone', 'GST', 'City', 'State', 'Verification', 'Status', 'Joined'],
        r.data.users.map(s => [shop(s), s.full_name, s.display_id, s.email_address, s.phone_number, s.gst_number, s.city, s.state, s.verification_status, s.account_status, fmtDate(s.created_at)]));
    } catch (e) { toast.err((e as Error).message); }
  };

  const verification = (s: Seller) => <StatusTag status={s.verification_status === 'unverified' && s.profile_submitted_at ? 'pending' : s.verification_status} />;
  const productCell = (s: Seller) => {
    const c = products[s.user_id];
    if (!c) return <span className="ds-muted">0</span>;
    return <span className="ds-row" style={{ gap: 6 }}>{c.total}{c.pending > 0 && <Tag tone="warning">{c.pending} to review</Tag>}</span>;
  };
  const columns: Column<Seller>[] = [
    { key: 'name', header: 'Seller', render: s => <Person name={shop(s)} sub={s.business_name ? `${s.full_name} · ${s.email_address || s.phone_number || ''}` : s.email_address || s.phone_number} src={s.profile_image} /> },
    { key: 'id', header: 'ID', render: s => <span className="ds-mono">{s.display_id || '—'}</span> },
    { key: 'products', header: 'Products', render: productCell },
    { key: 'loc', header: 'Location', render: s => [s.city, s.state].filter(Boolean).join(', ') || '—' },
    { key: 'ver', header: 'Verification', render: verification },
    { key: 'status', header: 'Status', render: s => <StatusTag status={s.account_status} /> },
    { key: 'joined', header: 'Joined', render: s => fmtDate(s.created_at) },
  ];

  const b = view?.bank_details;
  return (
    <AdminLayout pageTitle="Sellers">
      <div className="ds-stack">
        <Hero title="Sellers" kicker="Shop" subtitle="Merchants who sell through the Astromate shop — approve their accounts, then review each product before it goes live."
          stats={[
            { label: 'Total sellers', value: counts.total, icon: '🏪' },
            { label: 'Awaiting approval', value: counts.review, icon: '⏳', note: counts.review ? 'Needs review' : undefined, warn: !!counts.review },
            { label: 'Active', value: counts.active, icon: '✅' },
            { label: 'Products to review', value: counts.pendingProducts, icon: '🛍', note: counts.pendingProducts ? 'Open Merchandise → Pending approval' : undefined, warn: !!counts.pendingProducts },
          ]} />

        <SectionHeader icon="🏪" title="Seller Management" subtitle={`${meta.totalCount} shown with the current filters`}
          actions={<>
            <Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>
            <Button variant="soft" icon="🛍" href="/products">Review products</Button>
            <Button variant="gold" icon="+" href="/accounts/add-user?type=merch">Add Seller</Button>
          </>} />

        <MiniStats active={quick} onSelect={k => setQuick(k as Quick)} items={[
          { key: 'all', label: 'All', value: counts.total, icon: '🏪' },
          { key: 'active', label: 'Active', value: counts.active, icon: '✅' },
          { key: 'review', label: 'Awaiting approval', value: counts.review, icon: '⏳' },
          { key: 'rejected', label: 'Rejected', value: counts.rejected, icon: '⛔' },
        ]} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search shop, owner, email, phone or ID" />
          </Toolbar>
          <DataTable columns={columns} rows={rows} rowKey={s => s._id} loading={loading} onRowClick={setView}
            empty={{ icon: '🏪', title: 'No sellers found', text: search ? 'Try a different search.' : 'Sellers appear here when they sign up in the app as a seller, or are added from the admin panel.' }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.totalCount} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); load(1, n); }} />
        </Card>
      </div>

      {view && (
        <Drawer title="Seller" subtitle={view.display_id || view.user_id} onClose={() => setView(null)}
          headerExtra={<StatusTag status={view.account_status} />}
          footer={<>
            <Button variant="danger" onClick={() => remove(view)}>Delete</Button>
            <span className="ds-spacer" />
            <Button onClick={() => router.push(`/accounts/edit-user?id=${view._id}`)}>Open full profile & review</Button>
          </>}>
          <div className="ds-stack">
            <Card>
              <div className="ds-row" style={{ gap: 16 }}>
                <Avatar name={shop(view)} src={view.profile_image} size={72} />
                <div>
                  <h3 style={{ margin: 0, fontSize: 20, fontWeight: 800, color: 'var(--am-indigo)' }}>{shop(view)}</h3>
                  {view.business_name && <div className="ds-muted" style={{ fontSize: 13 }}>Owner: {view.full_name}</div>}
                  <div className="ds-row" style={{ marginTop: 8 }}>
                    {verification(view)}
                    {products[view.user_id]?.pending ? <Tag tone="warning">{products[view.user_id].pending} products to review</Tag> : null}
                  </div>
                  {view.verification_status === 'rejected' && view.verification_status_message && (
                    <p className="ds-hint" style={{ margin: '8px 0 0' }}>Rejection reason: {view.verification_status_message}</p>
                  )}
                </div>
              </div>
            </Card>
            <Card title="Contact">
              <KV rows={[['Email', view.email_address || '—'], ['Phone', view.phone_number || '—'],
                ['Address', [view.address, view.city, view.state, view.zip].filter(Boolean).join(', ') || '—'],
                ['Joined', fmtDate(view.created_at)], ['Profile submitted', fmtDate(view.profile_submitted_at)]]} />
            </Card>
            <Card title="Business & KYC">
              <KV rows={[['GST number', view.gst_number || 'Not provided'], ['PAN card', view.pan_card_id ? 'Uploaded' : 'Missing'],
                ['Bank', b?.bank_name || '—'], ['Account', mask(b?.account_number)], ['IFSC', b?.ifsc_code || '—'], ['Account holder', b?.account_holder_name || '—'],
                ['Products', `${products[view.user_id]?.total || 0} listed`]]} />
            </Card>
          </div>
        </Drawer>
      )}
    </AdminLayout>
  );
}
