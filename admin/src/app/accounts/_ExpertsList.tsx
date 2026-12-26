'use client';

// Shared list page for the two "expert" roles that go through approval: astrologers and pandits.
// /accounts/astrologers and /pandits are thin wrappers around this.
import { useCallback, useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, MiniStats, Card, Toolbar, SearchBox, Pills, DataTable, Pager, Button, Tag, StatusTag, Person,
  Modal, Field, Select, Input, askReason, confirm, toast, fmtDate, downloadCsv, inr, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';
import { expertMissing } from '@/lib/expert-profile';
import { PERIODS } from '@/lib/periods';
import PanditRegistration from '../pandits/_registration';
import ExpertProfile from './_ExpertProfile';

type Expert = {
  _id: string; user_id?: string; display_id?: string; username?: string; full_name: string; email_address: string; phone_number?: string; profile_image?: string;
  account_status: string; verification_status: string; is_online?: boolean; is_featured?: boolean;
  city?: string; state?: string; skills?: string[] | string; languages?: string[] | string; experience_years?: number;
  chat_rate?: number; call_rate?: number; video_rate?: number; bio?: string; created_at: string; profile_submitted_at?: string;
};
type RowStats = { jobs: number; earned: number; rating: number | null; reviews: number; pending: number };
type Stats = {
  banner: { label: string; value: number; money?: boolean; note: string; icon: string }[];
  totals: { jobs: number; earned: number; avgRating: number | null }; rows: Record<string, RowStats>;
};
type ListRes = { data: { users: Expert[]; pagination: { currentPage: number; totalPages: number; totalCount: number } } };
type Filters = { verificationStatus: string; accountStatus: string; featuredStatus: string; skills: string; city: string; state: string; fromDate: string; toDate: string };
const NO_FILTERS: Filters = { verificationStatus: '', accountStatus: '', featuredStatus: '', skills: '', city: '', state: '', fromDate: '', toDate: '' };
type Quick = 'all' | 'active' | 'inactive' | 'review' | 'rejected';
const QUICK: Record<Quick, Partial<Filters>> = {
  all: {}, active: { accountStatus: 'active' }, inactive: { accountStatus: 'inactive' }, review: { verificationStatus: 'review' }, rejected: { verificationStatus: 'rejected' },
};
const list = (v?: string[] | string) => (Array.isArray(v) ? v : (v || '').split(',')).map(s => s.trim()).filter(Boolean);

export type ExpertRole = 'astrologer' | 'pandit';
const ROLE = {
  astrologer: {
    one: 'Astrologer', many: 'astrologers', icon: '♉', skill: 'Specialty', skillFilter: 'Skill',
    subtitle: 'Everyone who consults on Astromate — approve applications, manage profiles and rates.',
    empty: 'Astrologers appear here when they sign up in the app or website.',
  },
  pandit: {
    one: 'Pandit', many: 'pandits', icon: '🪔', skill: 'Puja specialties', skillFilter: 'Puja specialty',
    subtitle: 'Priests who perform pujas and mantra jaap — approve applications and manage profiles.',
    empty: 'Pandits appear here when they register in the app or you add them.',
  },
} as const;

export default function ExpertsList({ role }: { role: ExpertRole }) {
  const R = ROLE[role];
  const isPandit = role === 'pandit';
  const Many = R.many[0].toUpperCase() + R.many.slice(1);
  const router = useRouter();
  const [rows, setRows] = useState<Expert[]>([]);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(20);
  const [meta, setMeta] = useState({ totalPages: 1, totalCount: 0 });
  const [search, setSearch] = useState('');
  const [online, setOnline] = useState<'all' | 'true' | 'false'>('all');
  const [quick, setQuick] = useState<Quick>('all');
  const [filters, setFilters] = useState<Filters>(NO_FILTERS);
  const [draft, setDraft] = useState<Filters>(NO_FILTERS);
  const [showFilters, setShowFilters] = useState(false);
  const [selected, setSelected] = useState<string[]>([]);
  const [bulk, setBulk] = useState<{ field: string; value: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [view, setView] = useState<Expert | null>(null);
  // Full record of the open application (bank, PAN, address…) to show what's missing before approving
  const [full, setFull] = useState<Record<string, unknown> | null>(null);
  // Pandits: the six-step window (undefined = closed, '' = new, an account id = edit)
  const [registration, setRegistration] = useState<string>();
  useEffect(() => {
    if (!isPandit || !new URLSearchParams(window.location.search).has('add')) return;
    setRegistration('');
    window.history.replaceState(null, '', '/pandits'); // a refresh shouldn't open it again
  }, [isPandit]);
  const [deciding, setDeciding] = useState(false);
  useEffect(() => {
    setFull(null);
    if (view) api<{ user: Record<string, unknown> }>(`/api/users/${view._id}`).then(d => setFull(d.user)).catch(() => {});
  }, [view]);
  const missing = full ? expertMissing(full) : [];
  const decide = async (decision: 'approve' | 'reject') => {
    if (!view) return;
    let reason: string | null = '';
    if (decision === 'reject') {
      reason = await askReason({ title: `Reject ${view.full_name}?`, text: 'They can fix their profile in the app and it comes back for review.',
        reasonLabel: 'What should they fix? (sent to them by email)', confirmLabel: 'Reject', danger: true });
      if (!reason) return;
    } else if (!(await confirm({ title: `Approve ${view.full_name}?`, text: isPandit ? 'Their account becomes active and you can assign puja and mantra bookings to them.' : 'Their account becomes active and they can go online for consultations.', confirmLabel: 'Approve' }))) return;
    setDeciding(true);
    try {
      await api(`/api/admin/experts/${view._id}/review`, { method: 'POST', body: { decision, reason } });
      toast.ok(decision === 'approve' ? `${view.full_name} approved` : `${view.full_name} rejected — they've been emailed the reason`);
      setView(null); load(page); loadCounts();
    } catch (e) { toast.err((e as Error).message); }
    setDeciding(false);
  };
  const [counts, setCounts] = useState({ total: 0, active: 0, inactive: 0, review: 0, rejected: 0 });
  // His period banner + per-row jobs / earnings / rating / pending payout (api/admin/experts/stats)
  const [period, setPeriod] = useState<string>(PERIODS[0]);
  const [stats, setStats] = useState<Stats | null>(null);
  const rowIds = rows.map(r => r.user_id).filter(Boolean).join(',');
  useEffect(() => {
    api<Stats>(`/api/admin/experts/stats?${qs({ role, period, ids: rowIds })}`).then(setStats).catch(() => {});
  }, [role, period, rowIds]);
  const row = (a: Expert) => (a.user_id && stats?.rows[a.user_id]) || null;
  const [skills, setSkills] = useState<string[]>([]);

  const params = useCallback((p: number, l: number) => qs({
    type: role, page: p, limit: l, search: search.trim(), online: online === 'all' ? '' : online, ...filters, ...QUICK[quick],
  }), [role, search, online, filters, quick]);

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

  // Counts for the hero / quick filters (each is a 1-row query reading totalCount)
  const loadCounts = useCallback(async () => {
    const count = async (extra: Record<string, string>) =>
      (await api<ListRes>(`/api/users?${qs({ type: role, limit: 1, ...extra })}`)).data.pagination.totalCount;
    try {
      const [total, active, inactive, review, rejected] = await Promise.all([
        count({}), count({ accountStatus: 'active' }), count({ accountStatus: 'inactive' }), count({ verificationStatus: 'review' }), count({ verificationStatus: 'rejected' }),
      ]);
      setCounts({ total, active, inactive, review, rejected });
    } catch { /* cards show zeros */ }
  }, [role]);

  useEffect(() => {
    loadCounts();
    // astrologer skill list; pandit specialties are free text, filtered by typing
    if (!isPandit) api<{ skills?: (string | { name?: string })[] }>('/api/astrologer-options?type=skills').then(d => setSkills((d.skills || []).map(s => (typeof s === 'string' ? s : s.name || '')).filter(Boolean))).catch(() => {});
  }, [loadCounts, isPandit]);
  useEffect(() => { const t = setTimeout(() => { setPage(1); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, online, filters, quick]); // eslint-disable-line react-hooks/exhaustive-deps

  const go = (p: number) => { setPage(p); load(p); };
  const activeFilterCount = Object.values(filters).filter(Boolean).length;

  const remove = async (ids: string[]) => {
    const reason = await askReason({
      reasonLabel: 'Reason for deleting (sent to the user by email and notification)',
      title: ids.length > 1 ? `Delete ${ids.length} ${R.many}?` : `Delete this ${R.one.toLowerCase()}?`,
      text: 'Their account and profile are removed. This cannot be undone.', confirmLabel: 'Delete', danger: true,
    });
    if (!reason) return;
    setBusy(true);
    const res = await Promise.allSettled(ids.map(id => api(`/api/users/${id}`, { method: 'DELETE', body: { reason } })));
    const failed = res.filter(r => r.status === 'rejected').length;
    if (failed) toast.err(`${ids.length - failed} deleted, ${failed} failed`); else toast.ok(ids.length > 1 ? `${ids.length} ${R.many} deleted` : `${R.one} deleted`);
    setSelected([]); setView(null); setBusy(false); load(); loadCounts();
  };

  const toggleActive = async () => {
    if (!view || !full) return;
    const next = full.account_status === 'active' ? 'inactive' : 'active';
    if (next === 'inactive' && !(await confirm({ title: `Suspend ${view.full_name}?`, text: isPandit ? 'They are signed out of bookings and no new ones can be assigned.' : 'They go offline and customers cannot reach them.', confirmLabel: 'Suspend', danger: true }))) return;
    try {
      await api('/api/users/bulk-update', { method: 'PATCH', body: { userIds: [view._id], updates: { account_status: next, ...(next === 'inactive' && { is_online: false }) } } });
      setFull({ ...full, account_status: next });
      toast.ok(next === 'active' ? `${view.full_name} activated` : `${view.full_name} suspended`);
      load(page); loadCounts();
    } catch (e) { toast.err((e as Error).message); }
  };

  const applyBulk = async () => {
    if (!bulk?.field || !bulk.value) return toast.err('Choose a field and a value');
    setBusy(true);
    try {
      const value = bulk.field === 'is_featured' || bulk.field === 'is_online' ? bulk.value === 'true' : bulk.value;
      const r = await api<{ modifiedCount: number }>('/api/users/bulk-update', { method: 'PATCH', body: { userIds: selected, updates: { [bulk.field]: value } } });
      toast.ok(`${r.modifiedCount} ${R.many} updated`);
      setBulk(null); setSelected([]); load(); loadCounts();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(false); }
  };

  const exportCsv = async () => {
    try {
      const r = await api<ListRes>(`/api/users?${params(1, 1000)}`);
      const file = `${R.many}-${new Date().toISOString().slice(0, 10)}.csv`;
      if (isPandit) {
        downloadCsv(file,
          ['Name', 'Username', 'ID', 'Email', 'Phone', 'City', 'State', 'Puja specialties', 'Experience (yr)', 'Verification', 'Status', 'Online', 'Joined'],
          r.data.users.map(a => [a.full_name, a.username, a.display_id, a.email_address, a.phone_number, a.city, a.state, list(a.skills).join('; '), a.experience_years, a.verification_status, a.account_status, a.is_online ? 'yes' : 'no', fmtDate(a.created_at)]));
      } else {
        downloadCsv(file,
          ['Name', 'Email', 'Phone', 'City', 'State', 'Skills', 'Chat ₹/min', 'Call ₹/min', 'Verification', 'Status', 'Online', 'Joined'],
          r.data.users.map(a => [a.full_name, a.email_address, a.phone_number, a.city, a.state, list(a.skills).join('; '), a.chat_rate, a.call_rate, a.verification_status, a.account_status, a.is_online ? 'yes' : 'no', fmtDate(a.created_at)]));
      }
    } catch (e) { toast.err((e as Error).message); }
  };

  const verification = (a: Expert) => <StatusTag status={a.verification_status === 'unverified' && a.profile_submitted_at ? 'pending' : a.verification_status} />;
  const status = (a: Expert) => (a.verification_status === 'verified' ? <StatusTag status={a.account_status} /> : verification(a));
  const rating = (a: Expert) => { const r = row(a); return r?.rating ? <span>⭐ {r.rating.toFixed(1)}{r.reviews ? <span className="ds-muted"> ({r.reviews})</span> : null}</span> : <span className="ds-muted">—</span>; };
  const actions = (a: Expert) => (
    <span className="ds-row" style={{ gap: 6, flexWrap: 'nowrap' }} onClick={e => e.stopPropagation()}>
      {!!row(a)?.pending && <Button variant="gold" size="sm" title="Open their payout request" href={`/finance/payouts?search=${encodeURIComponent(a.display_id || a.full_name)}`}>💰 Pay</Button>}
      {isPandit ? <Button variant="soft" size="sm" title="Edit" aria-label="Edit" onClick={() => setRegistration(a._id)}>✏️</Button>
        : <Button variant="soft" size="sm" title="Edit" aria-label="Edit" href={`/accounts/edit-user?id=${a._id}`}>✏️</Button>}
      <Button variant="ghost" size="sm" title="View profile" aria-label="View profile" onClick={() => setView(a)}>👁</Button>
    </span>
  );
  // Columns follow Arvind's tables: Pandits — Pujas / Kamai / Rating / Pending Payout; Astrologers — Exp / Rating / Sessions / Earnings
  const columns: Column<Expert>[] = isPandit ? [
    { key: 'name', header: 'Pandit', render: a => <Person name={a.full_name} sub={a.display_id || (a.username ? `@${a.username}` : a.phone_number)} src={a.profile_image} status={a.is_online ? 'online' : 'offline'} /> },
    { key: 'skills', header: 'Specialty', render: a => { const k = list(a.skills); return <span className="ds-muted" style={{ whiteSpace: 'nowrap' }}>{k[0] || '—'}{k.length > 1 && <Tag tone="neutral">+{k.length - 1}</Tag>}</span>; } },
    { key: 'city', header: 'City', render: a => a.city || '—' },
    { key: 'jobs', header: 'Pujas', render: a => (row(a)?.jobs ?? '—') },
    { key: 'earned', header: 'Kamai', render: a => <strong>{row(a) ? inr(row(a)!.earned) : '—'}</strong> },
    { key: 'rating', header: 'Rating', render: rating },
    { key: 'pending', header: 'Pending Payout', render: a => (row(a)?.pending ? <Tag tone="warning">{inr(row(a)!.pending)}</Tag> : <span className="ds-muted">—</span>) },
    { key: 'status', header: 'Status', render: status },
    { key: 'act', header: 'Action', render: actions },
  ] : [
    { key: 'name', header: 'Name', render: a => <Person name={a.full_name} sub={a.city || a.email_address || a.phone_number} src={a.profile_image} status={a.is_online ? 'online' : 'offline'} /> },
    { key: 'skills', header: 'Specialty', render: a => { const k = list(a.skills); return <span className="ds-muted" style={{ whiteSpace: 'nowrap' }}>{k[0] || '—'}{k.length > 1 && <Tag tone="neutral">+{k.length - 1}</Tag>}</span>; } },
    { key: 'exp', header: 'Exp', render: a => <span style={{ whiteSpace: 'nowrap' }}>{a.experience_years ? `${a.experience_years} yr` : '—'}</span> },
    { key: 'rating', header: 'Rating', render: rating },
    { key: 'jobs', header: 'Sessions', render: a => (row(a)?.jobs ?? '—') },
    { key: 'earned', header: 'Earnings (All-time)', render: a => <strong>{row(a) ? inr(row(a)!.earned) : '—'}</strong> },
    { key: 'status', header: 'Status', render: status },
    { key: 'act', header: '', render: actions },
  ];

  return (
    <AdminLayout pageTitle={Many}>
      <div className="ds-stack">
        <Hero title={Many} subtitle={R.subtitle} periods={[...PERIODS]} period={period} onPeriod={setPeriod}
          stats={(stats?.banner || []).map(b => ({ label: b.label, icon: b.icon, value: b.money ? inr(b.value) : b.value.toLocaleString('en-IN'), note: b.note }))} />

        <SectionHeader icon={R.icon} title={`${Many} Management`} subtitle={`${meta.totalCount} shown with the current filters`}
          actions={<>
            <Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>
            {isPandit ? <Button variant="gold" icon="+" onClick={() => setRegistration('')}>Add Pandit</Button>
              : <Button variant="gold" icon="+" href={`/accounts/add-user?type=${role}`}>Add {R.one}</Button>}
          </>} />

        <MiniStats items={isPandit ? [
          { label: 'Total Pandits', value: counts.total, icon: '🕉️' },
          { label: 'Active', value: counts.active, icon: '✅' },
          { label: 'Kul Pujas Done', value: (stats?.totals.jobs ?? 0).toLocaleString('en-IN'), icon: '📿' },
          { label: 'Kul Kamai', value: inr(stats?.totals.earned), icon: '💰' },
        ] : [
          { label: 'Total', value: counts.total, icon: '♉' },
          { label: 'Active', value: counts.active, icon: '✅' },
          { label: 'Inactive', value: counts.inactive, icon: '⏸' },
          { label: 'Avg Rating', value: stats?.totals.avgRating ? `${stats.totals.avgRating}★` : '—', icon: '⭐' },
        ]} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder={isPandit ? 'Search pandit, specialty, city…' : 'Search name, email or phone'} />
            <Pills value={quick} onChange={v => setQuick(v as Quick)} options={[
              { value: 'all', label: 'All' }, { value: 'active', label: 'Active' }, { value: 'inactive', label: 'Inactive' },
              { value: 'review', label: `Awaiting approval${counts.review ? ` (${counts.review})` : ''}` }, { value: 'rejected', label: 'Rejected' },
            ]} />
            {!isPandit && <Pills value={online} onChange={setOnline} options={[{ value: 'all', label: 'Anyone' }, { value: 'true', label: 'Online' }, { value: 'false', label: 'Offline' }]} />}
            <Button variant="ghost" icon="⚙" onClick={() => { setDraft(filters); setShowFilters(true); }}>
              Filters{activeFilterCount ? ` (${activeFilterCount})` : ''}
            </Button>
          </Toolbar>
          {selected.length > 0 && (
            <div className="ds-toolbar" style={{ background: 'var(--am-indigo-soft)', borderTop: '1px solid var(--am-line)' }}>
              <strong style={{ color: 'var(--am-indigo)' }}>{selected.length} selected</strong>
              <span className="ds-spacer" />
              <Button variant="soft" size="sm" onClick={() => setBulk({ field: 'account_status', value: '' })}>Update status</Button>
              <Button variant="danger" size="sm" loading={busy} onClick={() => remove(selected)}>Delete</Button>
              <Button variant="ghost" size="sm" onClick={() => setSelected([])}>Clear</Button>
            </div>
          )}
          <DataTable columns={columns} rows={rows} rowKey={a => a._id} loading={loading} onRowClick={setView}
            selectable selected={selected} onSelect={setSelected}
            empty={{ icon: R.icon, title: `No ${R.many} found`, text: search || activeFilterCount ? 'Try a different search or clear the filters.' : R.empty }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.totalCount} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); load(1, n); }} />
        </Card>
      </div>

      {view && full && (
        <ExpertProfile user={full} role={role} missing={missing} deciding={deciding} onClose={() => setView(null)}
          onEdit={() => { if (isPandit) { setRegistration(view._id); setView(null); } else router.push(`/accounts/edit-user?id=${view._id}`); }}
          onDecide={decide} onDelete={() => remove([view._id])} onToggleActive={toggleActive} />
      )}

      {registration !== undefined && <PanditRegistration id={registration || undefined} onClose={() => setRegistration(undefined)}
        onSaved={() => { setRegistration(undefined); load(page); loadCounts(); }} />}

      {showFilters && (
        <Modal title={`Filter ${R.many}`} icon="⚙" onClose={() => setShowFilters(false)}
          footer={<>
            <Button variant="ghost" onClick={() => { setFilters(NO_FILTERS); setShowFilters(false); }}>Clear all</Button>
            <Button onClick={() => { setFilters(draft); setShowFilters(false); }}>Apply filters</Button>
          </>}>
          <div className="ds-form">
            <Field label="Verification">
              <Select value={draft.verificationStatus} onChange={e => setDraft({ ...draft, verificationStatus: e.target.value })}>
                <option value="">Any</option><option value="verified">Verified</option><option value="review">Awaiting approval</option><option value="unverified">Unverified</option><option value="rejected">Rejected</option>
              </Select>
            </Field>
            <Field label="Account status">
              <Select value={draft.accountStatus} onChange={e => setDraft({ ...draft, accountStatus: e.target.value })}>
                <option value="">Any</option><option value="active">Active</option><option value="pending_verification">Pending verification</option><option value="inactive">Inactive</option><option value="banned">Banned</option>
              </Select>
            </Field>
            <Field label="Featured">
              <Select value={draft.featuredStatus} onChange={e => setDraft({ ...draft, featuredStatus: e.target.value })}>
                <option value="">Any</option><option value="true">Featured</option><option value="false">Not featured</option>
              </Select>
            </Field>
            <Field label={R.skillFilter}>
              {isPandit
                ? <Input value={draft.skills} onChange={e => setDraft({ ...draft, skills: e.target.value })} placeholder="e.g. Rudrabhishek" />
                : <Select value={draft.skills} onChange={e => setDraft({ ...draft, skills: e.target.value })}>
                  <option value="">Any</option>{skills.map(s => <option key={s}>{s}</option>)}
                </Select>}
            </Field>
            <Field label="City"><Input value={draft.city} onChange={e => setDraft({ ...draft, city: e.target.value })} placeholder="e.g. Ranchi" /></Field>
            <Field label="State"><Input value={draft.state} onChange={e => setDraft({ ...draft, state: e.target.value })} placeholder="e.g. Jharkhand" /></Field>
            <Field label="Joined from"><Input type="date" value={draft.fromDate} onChange={e => setDraft({ ...draft, fromDate: e.target.value })} /></Field>
            <Field label="Joined to"><Input type="date" value={draft.toDate} onChange={e => setDraft({ ...draft, toDate: e.target.value })} /></Field>
          </div>
        </Modal>
      )}

      {bulk && (
        <Modal title={`Update ${selected.length} ${R.many}`} icon="✏️" onClose={() => setBulk(null)}
          footer={<><Button variant="ghost" onClick={() => setBulk(null)}>Cancel</Button><Button loading={busy} onClick={applyBulk}>Apply</Button></>}>
          <div className="ds-form">
            <Field label="Field">
              <Select value={bulk.field} onChange={e => setBulk({ field: e.target.value, value: '' })}>
                <option value="account_status">Account status</option><option value="verification_status">Verification</option><option value="is_featured">Featured</option>
              </Select>
            </Field>
            <Field label="New value">
              <Select value={bulk.value} onChange={e => setBulk({ ...bulk, value: e.target.value })}>
                <option value="">Choose…</option>
                {bulk.field === 'account_status' && <><option value="active">Active</option><option value="inactive">Inactive</option><option value="banned">Banned</option></>}
                {bulk.field === 'verification_status' && <><option value="verified">Verified</option><option value="pending">Pending</option></>}
                {bulk.field === 'is_featured' && <><option value="true">Featured</option><option value="false">Not featured</option></>}
              </Select>
            </Field>
          </div>
          <p className="ds-hint" style={{ marginTop: 12 }}>To reject {isPandit ? 'a pandit' : 'an astrologer'} with a reason (and email them), open their full profile instead.</p>
        </Modal>
      )}
    </AdminLayout>
  );
}
