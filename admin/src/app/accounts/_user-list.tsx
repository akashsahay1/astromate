'use client';

// Shared list page for customers / managers / administrators (same API, same features, different role).
import { useCallback, useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, MiniStats, Card, Toolbar, SearchBox, Pills, DataTable, Pager, Button, Tag, StatusTag, Person, Avatar,
  Drawer, Modal, Field, Select, Input, KV, askReason, confirm, toast, fmtDate, inr, downloadCsv, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

type Role = 'customer' | 'manager' | 'administrator';
type User = {
  _id: string; user_id?: string; display_id?: string; full_name: string; email_address: string; phone_number?: string; profile_image?: string | null;
  account_status: string; verification_status?: string; is_online?: boolean; gender?: string; auth_type?: string;
  city?: string; state?: string; country?: string; date_of_birth?: string; birth_time?: string; birth_place?: string;
  wallet_balance?: number; total_sessions?: number; created_at: string; updated_at?: string; last_login?: string | null;
};
type ListRes = { data: { users: User[]; pagination: { totalPages: number; totalCount: number } } };
type Filters = { accountStatus: string; verificationStatus: string; city: string; state: string; country: string; fromDate: string; toDate: string };
const NO_FILTERS: Filters = { accountStatus: '', verificationStatus: '', city: '', state: '', country: '', fromDate: '', toDate: '' };
type Quick = 'all' | 'active' | 'inactive' | 'banned';
const QUICK: Record<Quick, Partial<Filters>> = { all: {}, active: { accountStatus: 'active' }, inactive: { accountStatus: 'inactive' }, banned: { accountStatus: 'banned' } };

const ROLE = {
  customer: { title: 'Customers', one: 'customer', icon: '👥', sub: 'Everyone who books consultations, pujas and products on Astromate.' },
  manager: { title: 'Managers', one: 'manager', icon: '🏢', sub: 'Office managers with admin-panel access.' },
  administrator: { title: 'Administrators', one: 'administrator', icon: '🛡', sub: 'Full-access admin accounts. Keep this list short.' },
} as const;

const monthStart = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-01`; };
const place = (u: User) => [u.city, u.state, u.country].filter(Boolean).join(', ');

export default function UserListPage({ type, initialSearch = '' }: { type: Role; initialSearch?: string }) {
  const R = ROLE[type];
  const router = useRouter();
  const [rows, setRows] = useState<User[]>([]);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(30);
  const [meta, setMeta] = useState({ totalPages: 1, totalCount: 0 });
  const [search, setSearch] = useState(initialSearch);
  const [online, setOnline] = useState<'all' | 'true' | 'false'>('all');
  const [quick, setQuick] = useState<Quick>('all');
  const [filters, setFilters] = useState<Filters>(NO_FILTERS);
  const [draft, setDraft] = useState<Filters>(NO_FILTERS);
  const [showFilters, setShowFilters] = useState(false);
  const [selected, setSelected] = useState<string[]>([]);
  const [bulkStatus, setBulkStatus] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [view, setView] = useState<User | null>(null);
  const [counts, setCounts] = useState({ total: 0, active: 0, inactive: 0, banned: 0, online: 0, month: 0, verified: 0 });

  const params = useCallback((p: number, l: number) => qs({
    type, page: p, limit: l, search: search.trim(), online: online === 'all' ? '' : online, ...filters, ...QUICK[quick],
  }), [type, search, online, filters, quick]);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/users?${params(p, l)}`);
      setRows(r.data.users);
      setMeta({ totalPages: r.data.pagination.totalPages || 1, totalCount: r.data.pagination.totalCount });
    } catch (e) {
      toast.err((e as Error).message);
    } finally {
      setLoading(false);
    }
  }, [page, limit, params]);

  // Hero / quick-filter counts: each is a 1-row query reading totalCount
  const loadCounts = useCallback(async () => {
    const count = async (extra: Record<string, string>) =>
      (await api<ListRes>(`/api/users?${qs({ type, limit: 1, ...extra })}`)).data.pagination.totalCount;
    try {
      const [total, active, inactive, banned, onlineNow, month, verified] = await Promise.all([
        count({}), count({ accountStatus: 'active' }), count({ accountStatus: 'inactive' }), count({ accountStatus: 'banned' }),
        count({ online: 'true', accountStatus: 'active' }), count({ fromDate: monthStart() }),
        type === 'customer' ? count({ verificationStatus: 'verified' }) : Promise.resolve(0),
      ]);
      setCounts({ total, active, inactive, banned, online: onlineNow, month, verified });
    } catch { /* hero shows zeros */ }
  }, [type]);

  useEffect(() => { loadCounts(); }, [loadCounts]);
  useEffect(() => { const t = setTimeout(() => { setPage(1); setSelected([]); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, online, filters, quick]); // eslint-disable-line react-hooks/exhaustive-deps

  const go = (p: number) => { setPage(p); setSelected([]); load(p); };
  const activeFilterCount = Object.values(filters).filter(Boolean).length;
  // Administrators were always deleted through the admin-users route; everyone else through /api/users/:id (also cleans up their files)
  const deleteUrl = (id: string) => (type === 'administrator' ? `/api/admin/users?id=${id}` : `/api/users/${id}`);

  const remove = async (ids: string[]) => {
    const reason = await askReason({
      reasonLabel: 'Reason for deleting (sent to the user by email and notification)',
      title: ids.length > 1 ? `Delete ${ids.length} ${R.title.toLowerCase()}?` : `Delete this ${R.one}?`,
      text: 'Their account is removed permanently. This cannot be undone.', confirmLabel: 'Delete', danger: true,
    });
    if (!reason) return;
    setBusy(true);
    const res = await Promise.allSettled(ids.map(id => api(deleteUrl(id), { method: 'DELETE', body: { reason } })));
    const failed = res.filter(r => r.status === 'rejected').length;
    if (failed) toast.err(`${ids.length - failed} deleted, ${failed} failed`);
    else toast.ok(ids.length > 1 ? `${ids.length} ${R.title.toLowerCase()} deleted` : `${R.one[0].toUpperCase()}${R.one.slice(1)} deleted`);
    setSelected([]); setView(null); setBusy(false); load(); loadCounts();
  };

  const applyBulk = async () => {
    if (!bulkStatus) return toast.err('Choose a status');
    setBusy(true);
    try {
      const r = await api<{ modifiedCount: number }>('/api/users/bulk-update', { method: 'PATCH', body: { userIds: selected, updates: { account_status: bulkStatus } } });
      toast.ok(`${r.modifiedCount} ${R.title.toLowerCase()} updated`);
      setBulkStatus(null); setSelected([]); load(); loadCounts();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(false); }
  };

  const exportCsv = async () => {
    try {
      const r = await api<ListRes>(`/api/users?${params(1, 1000)}`);
      downloadCsv(`${R.title.toLowerCase()}-${new Date().toISOString().slice(0, 10)}.csv`,
        ['ID', 'Name', 'Email', 'Phone', 'City', 'State', 'Country', 'Status', 'Verification', 'Online', ...(type === 'customer' ? ['Wallet ₹'] : []), 'Joined'],
        r.data.users.map(u => [u.display_id || u.user_id, u.full_name, u.email_address, u.phone_number, u.city, u.state, u.country, u.account_status, u.verification_status, u.is_online ? 'yes' : 'no',
          ...(type === 'customer' ? [u.wallet_balance ?? 0] : []), fmtDate(u.created_at)]));
    } catch (e) { toast.err((e as Error).message); }
  };

  const columns: Column<User>[] = [
    { key: 'name', header: R.one[0].toUpperCase() + R.one.slice(1), render: u => <Person name={u.full_name || 'No name'} sub={u.email_address} src={u.profile_image} status={u.is_online ? 'online' : 'offline'} /> },
    { key: 'id', header: 'ID', render: u => <span className="ds-mono">{u.display_id || u.user_id || '—'}</span> },
    { key: 'phone', header: 'Phone', render: u => <span className="ds-mono">{u.phone_number || '—'}</span> },
    { key: 'loc', header: 'Location', render: u => [u.city, u.state].filter(Boolean).join(', ') || '—' },
    ...(type === 'customer' ? [{ key: 'wallet', header: 'Wallet', align: 'right' as const, render: (u: User) => <span className="ds-mono">{inr(u.wallet_balance)}</span> }] : []),
    { key: 'ver', header: 'Verified', render: u => <StatusTag status={u.verification_status || 'pending'} /> },
    { key: 'status', header: 'Status', render: u => <StatusTag status={u.account_status} /> },
    { key: 'joined', header: 'Joined', render: u => fmtDate(u.created_at) },
  ];

  const heroStats = type === 'customer'
    ? [
      { label: 'Total customers', value: counts.total.toLocaleString('en-IN'), icon: '👥' },
      { label: 'Online now', value: counts.online, icon: '🟢' },
      { label: 'New this month', value: counts.month, icon: '✨' },
      { label: 'Verified', value: counts.verified.toLocaleString('en-IN'), icon: '✅' },
    ]
    : [
      { label: `Total ${R.title.toLowerCase()}`, value: counts.total, icon: R.icon },
      { label: 'Active', value: counts.active, icon: '✅' },
      { label: 'Online now', value: counts.online, icon: '🟢' },
      { label: 'Suspended', value: counts.inactive + counts.banned, icon: '⏸', note: counts.banned ? `${counts.banned} banned` : undefined, warn: !!counts.banned },
    ];

  return (
    <AdminLayout pageTitle={R.title}>
      <div className="ds-stack">
        <Hero title={R.title} subtitle={R.sub} stats={heroStats} />

        <SectionHeader icon={R.icon} title={`${R.title} Management`} subtitle={`${meta.totalCount} shown with the current filters`}
          actions={<>
            <Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>
            <Button variant="gold" icon="+" href={`/accounts/add-user?type=${type}`}>Add {R.one[0].toUpperCase() + R.one.slice(1)}</Button>
          </>} />

        <MiniStats active={quick} onSelect={k => setQuick(k as Quick)} items={[
          { key: 'all', label: 'All', value: counts.total, icon: R.icon },
          { key: 'active', label: 'Active', value: counts.active, icon: '✅' },
          { key: 'inactive', label: 'Inactive', value: counts.inactive, icon: '⏸' },
          { key: 'banned', label: 'Banned', value: counts.banned, icon: '⛔' },
        ]} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search name, email or phone" />
            <Pills value={online} onChange={setOnline} options={[{ value: 'all', label: 'All' }, { value: 'true', label: 'Online' }, { value: 'false', label: 'Offline' }]} />
            <Button variant="ghost" icon="⚙" onClick={() => { setDraft(filters); setShowFilters(true); }}>
              Filters{activeFilterCount ? ` (${activeFilterCount})` : ''}
            </Button>
          </Toolbar>
          {selected.length > 0 && (
            <div className="ds-toolbar" style={{ background: 'var(--am-indigo-soft)', borderTop: '1px solid var(--am-line)' }}>
              <strong style={{ color: 'var(--am-indigo)' }}>{selected.length} selected</strong>
              <span className="ds-spacer" />
              <Button variant="soft" size="sm" onClick={() => setBulkStatus('')}>Update status</Button>
              <Button variant="danger" size="sm" loading={busy} onClick={() => remove(selected)}>Delete</Button>
              <Button variant="ghost" size="sm" onClick={() => setSelected([])}>Clear</Button>
            </div>
          )}
          <DataTable columns={columns} rows={rows} rowKey={u => u._id} loading={loading} onRowClick={setView}
            selectable selected={selected} onSelect={setSelected}
            empty={{ icon: R.icon, title: `No ${R.title.toLowerCase()} found`, text: search || activeFilterCount || quick !== 'all' || online !== 'all' ? 'Try a different search or clear the filters.' : undefined }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.totalCount} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); setSelected([]); load(1, n); }} />
        </Card>
      </div>

      {view && (
        <Drawer title={R.one[0].toUpperCase() + R.one.slice(1)} subtitle={<span className="ds-mono">{view.display_id || view.user_id}</span>} onClose={() => setView(null)}
          headerExtra={<StatusTag status={view.account_status} />}
          footer={<>
            <Button variant="danger" loading={busy} onClick={() => remove([view._id])}>Delete</Button>
            <span className="ds-spacer" />
            <Button onClick={() => router.push(`/accounts/edit-user?id=${view._id}`)}>Edit full profile</Button>
          </>}>
          <div className="ds-stack">
            <Card>
              <div className="ds-row" style={{ gap: 16 }}>
                <Avatar name={view.full_name} src={view.profile_image} size={72} status={view.is_online ? 'online' : 'offline'} />
                <div style={{ minWidth: 0 }}>
                  <h3 style={{ margin: 0, fontSize: 20, fontWeight: 800, color: 'var(--am-indigo)' }}>{view.full_name || 'No name'}</h3>
                  <div className="ds-muted" style={{ fontSize: 13, overflowWrap: 'anywhere' }}>{view.email_address}</div>
                  <div className="ds-row" style={{ marginTop: 8 }}>
                    <StatusTag status={view.verification_status || 'pending'} />
                    <Tag tone={view.is_online ? 'success' : 'neutral'} dot>{view.is_online ? 'Online' : 'Offline'}</Tag>
                  </div>
                </div>
              </div>
            </Card>
            <Card title="Contact">
              <KV rows={[['Email', view.email_address || '—'], ['Phone', view.phone_number || '—'], ['Location', place(view) || '—'],
                ['Gender', view.gender || '—'], ['Sign-in method', view.auth_type || '—']]} />
            </Card>
            {type === 'customer' && (
              <Card title="Customer">
                <KV rows={[['Wallet balance', inr(view.wallet_balance)], ['Sessions', view.total_sessions ?? 0], ['Birth date', fmtDate(view.date_of_birth)],
                  ['Birth time', view.birth_time || '—'], ['Birth place', view.birth_place || '—']]} />
              </Card>
            )}
            <Card title="Account">
              <KV rows={[['Joined', fmtDate(view.created_at, true)], ['Last updated', fmtDate(view.updated_at, true)], ['Last login', fmtDate(view.last_login, true)]]} />
            </Card>
          </div>
        </Drawer>
      )}

      {showFilters && (
        <Modal title={`Filter ${R.title.toLowerCase()}`} icon="⚙" onClose={() => setShowFilters(false)}
          footer={<>
            <Button variant="ghost" onClick={() => { setFilters(NO_FILTERS); setShowFilters(false); }}>Clear all</Button>
            <Button onClick={() => { setFilters(draft); setShowFilters(false); }}>Apply filters</Button>
          </>}>
          <div className="ds-form">
            <Field label="Account status" htmlFor="f-status">
              <Select id="f-status" value={draft.accountStatus} onChange={e => setDraft({ ...draft, accountStatus: e.target.value })}>
                <option value="">Any</option><option value="active">Active</option><option value="inactive">Inactive</option><option value="banned">Banned</option>
              </Select>
            </Field>
            <Field label="Verification" htmlFor="f-ver">
              <Select id="f-ver" value={draft.verificationStatus} onChange={e => setDraft({ ...draft, verificationStatus: e.target.value })}>
                <option value="">Any</option><option value="verified">Verified</option><option value="pending">Pending</option><option value="rejected">Rejected</option>
              </Select>
            </Field>
            <Field label="City" htmlFor="f-city"><Input id="f-city" value={draft.city} onChange={e => setDraft({ ...draft, city: e.target.value })} placeholder="e.g. Ranchi" /></Field>
            <Field label="State" htmlFor="f-state"><Input id="f-state" value={draft.state} onChange={e => setDraft({ ...draft, state: e.target.value })} placeholder="e.g. Jharkhand" /></Field>
            <Field label="Country" htmlFor="f-country" full><Input id="f-country" value={draft.country} onChange={e => setDraft({ ...draft, country: e.target.value })} placeholder="e.g. India" /></Field>
            <Field label="Joined from" htmlFor="f-from"><Input id="f-from" type="date" value={draft.fromDate} onChange={e => setDraft({ ...draft, fromDate: e.target.value })} /></Field>
            <Field label="Joined to" htmlFor="f-to"><Input id="f-to" type="date" value={draft.toDate} onChange={e => setDraft({ ...draft, toDate: e.target.value })} /></Field>
          </div>
          {quick !== 'all' && <p className="ds-hint" style={{ marginTop: 12 }}>The “{quick}” quick filter above overrides the account status chosen here.</p>}
        </Modal>
      )}

      {bulkStatus !== null && (
        <Modal title={`Update ${selected.length} ${R.title.toLowerCase()}`} icon="✏️" onClose={() => setBulkStatus(null)}
          footer={<><Button variant="ghost" onClick={() => setBulkStatus(null)}>Cancel</Button><Button loading={busy} onClick={applyBulk}>Apply</Button></>}>
          <Field label="New account status" htmlFor="bulk-status">
            <Select id="bulk-status" value={bulkStatus} onChange={e => setBulkStatus(e.target.value)}>
              <option value="">Choose…</option><option value="active">Active</option><option value="inactive">Inactive</option><option value="banned">Banned</option>
            </Select>
          </Field>
        </Modal>
      )}
    </AdminLayout>
  );
}
