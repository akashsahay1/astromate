'use client';

import { useCallback, useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, MiniStats, Card, Toolbar, SearchBox, DataTable, Pager, Button, StatusTag, Person,
  Modal, Field, Select, Input, confirm, toast, inr, fmtDate, downloadCsv, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

export type SessionKind = 'call' | 'chat' | 'video';

export type SessionRow = {
  _id: string; session_id?: string; session_type?: string; status: string;
  customer_name?: string | null; customer_phone?: string | null; astrologer_name?: string | null; astrologer_phone?: string | null;
  start_time?: string | null; end_time?: string | null; created_at: string; last_message_time?: string | null;
  duration_minutes?: number; rate_per_minute?: number; total_amount?: number; message_count?: number;
  customer_rating?: number | null; call_quality_rating?: number | null;
};
type ListRes = { data: { sessions: SessionRow[]; pagination: { totalPages: number; totalCount: number } } };
type Stats = {
  total: number; revenue: number; byStatus: Record<string, number>; activeNow: number;
  totalToday: number; revenueToday: number; completedToday: number; avgDurationToday: number; avgMessagesToday?: number;
};
type Filters = { status: string; astrologer: string; fromDate: string; toDate: string; minAmount: string; maxAmount: string; rating: string };
const NO_FILTERS: Filters = { status: '', astrologer: '', fromDate: '', toDate: '', minAmount: '', maxAmount: '', rating: '' };

// Statuses the app/socket server actually write for each kind.
const STATUSES: Record<SessionKind, string[]> = {
  chat: ['pending', 'ringing', 'active', 'completed', 'rejected', 'cancelled'],
  call: ['pending', 'ringing', 'connected', 'completed', 'missed', 'rejected', 'cancelled'],
  video: ['pending', 'ringing', 'connected', 'completed', 'missed', 'rejected', 'cancelled'],
};
const META: Record<SessionKind, { title: string; icon: string; noun: string }> = {
  call: { title: 'Call Sessions', icon: '📞', noun: 'call' },
  chat: { title: 'Chat Sessions', icon: '💬', noun: 'chat' },
  video: { title: 'Video Sessions', icon: '🎥', noun: 'video' },
};
const label = (s: string) => s.replace(/_/g, ' ').replace(/^\w/, c => c.toUpperCase());
export const fmtMinutes = (m?: number | null) => {
  if (!m) return '—';
  const h = Math.floor(m / 60);
  return h ? `${h}h ${m % 60}m` : `${m}m`;
};
export const ago = (t?: string | null) => {
  if (!t) return '—';
  const mins = Math.floor((Date.now() - new Date(t).getTime()) / 60000);
  if (mins < 1) return 'Just now';
  if (mins < 60) return `${mins}m ago`;
  if (mins < 1440) return `${Math.floor(mins / 60)}h ago`;
  return fmtDate(t);
};
export const ratingOf = (s: { customer_rating?: number | null; call_quality_rating?: number | null }) => s.customer_rating ?? s.call_quality_rating ?? null;

export default function SessionsList({ kind }: { kind: SessionKind }) {
  const router = useRouter();
  const m = META[kind];
  const [rows, setRows] = useState<SessionRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(30);
  const [meta, setMeta] = useState({ totalPages: 1, totalCount: 0 });
  const [search, setSearch] = useState('');
  const [filters, setFilters] = useState<Filters>(NO_FILTERS);
  const [draft, setDraft] = useState<Filters>(NO_FILTERS);
  const [showFilters, setShowFilters] = useState(false);
  const [selected, setSelected] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [stats, setStats] = useState<Stats | null>(null);

  const params = useCallback((p: number, l: number) => qs({ type: kind, page: p, limit: l, search: search.trim(), ...filters }), [kind, search, filters]);

  const loadStats = useCallback(async () => {
    try { setStats((await api<{ data: Stats }>(`/api/sessions/stats?type=${kind}`)).data); } catch { /* hero shows dashes */ }
  }, [kind]);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/sessions?${params(p, l)}`);
      setRows(r.data.sessions);
      setMeta({ totalPages: r.data.pagination.totalPages || 1, totalCount: r.data.pagination.totalCount });
    } catch (e) {
      toast.err((e as Error).message);
      setRows([]);
    } finally {
      setLoading(false);
    }
    loadStats();
  }, [page, limit, params, loadStats]);

  useEffect(() => { const t = setTimeout(() => { setPage(1); setSelected([]); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, filters]); // eslint-disable-line react-hooks/exhaustive-deps

  const go = (p: number) => { setPage(p); setSelected([]); load(p); };
  const activeFilterCount = Object.values(filters).filter(Boolean).length;

  const remove = async (ids: string[]) => {
    const ok = await confirm({
      title: ids.length > 1 ? `Delete ${ids.length} sessions?` : 'Delete this session?',
      text: 'The session record is removed from the database. Wallet transactions are not touched. This cannot be undone.',
      confirmLabel: 'Delete', danger: true,
    });
    if (!ok) return;
    setBusy(true);
    try {
      const r = ids.length > 1
        ? await api<{ message: string }>('/api/sessions', { method: 'DELETE', body: { sessionIds: ids } })
        : await api<{ message: string }>(`/api/sessions/${ids[0]}`, { method: 'DELETE' });
      toast.ok(r.message || 'Session deleted');
      setSelected([]);
      load();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(false); }
  };

  const exportCsv = async () => {
    try {
      const r = await api<ListRes>(`/api/sessions?${params(1, 1000)}`);
      downloadCsv(`${kind}-sessions-${new Date().toISOString().slice(0, 10)}.csv`,
        ['Session ID', 'Customer', 'Customer contact', 'Astrologer', 'Astrologer contact', 'Status', 'Start', 'End', 'Duration (min)', ...(kind === 'chat' ? ['Messages'] : []), 'Rate ₹/min', 'Amount ₹', 'Rating', 'Created'],
        r.data.sessions.map(s => [s.session_id || s._id, s.customer_name, s.customer_phone, s.astrologer_name, s.astrologer_phone, s.status,
          fmtDate(s.start_time, true), fmtDate(s.end_time, true), s.duration_minutes ?? 0, ...(kind === 'chat' ? [s.message_count ?? 0] : []),
          s.rate_per_minute ?? '', s.total_amount ?? 0, ratingOf(s) ?? '', fmtDate(s.created_at, true)]));
    } catch (e) { toast.err((e as Error).message); }
  };

  const columns: Column<SessionRow>[] = [
    { key: 'id', header: 'Session', render: s => <span className="ds-mono" title={s._id}>{(s.session_id || s._id).slice(-8)}</span> },
    { key: 'customer', header: 'Customer', render: s => <Person name={s.customer_name || 'Unknown customer'} sub={s.customer_phone} size={32} /> },
    { key: 'astrologer', header: 'Astrologer', render: s => <Person name={s.astrologer_name || 'Unknown astrologer'} sub={s.astrologer_phone} size={32} /> },
    { key: 'start', header: 'Started', render: s => (s.start_time ? fmtDate(s.start_time, true) : <span className="ds-muted">Not started</span>) },
    { key: 'status', header: 'Status', render: s => <StatusTag status={s.status} /> },
    ...(kind === 'chat' ? [{ key: 'msgs', header: 'Messages', align: 'right' as const, render: (s: SessionRow) => s.message_count ?? 0 }] : []),
    { key: 'dur', header: 'Duration', render: s => fmtMinutes(s.duration_minutes) },
    { key: 'rate', header: 'Rate', align: 'right', render: s => (s.rate_per_minute ? `₹${s.rate_per_minute}/min` : '—') },
    { key: 'amount', header: 'Amount', align: 'right', render: s => <strong>₹{(s.total_amount ?? 0).toLocaleString('en-IN')}</strong> },
    ...(kind === 'chat' ? [{ key: 'last', header: 'Last activity', render: (s: SessionRow) => <span className="ds-muted">{ago(s.last_message_time)}</span> }] : []),
    { key: 'rating', header: 'Rating', render: s => { const r = ratingOf(s); return r ? <span style={{ color: '#F2B50B' }} aria-label={`${r} of 5 stars`}>{'★'.repeat(r)}<span style={{ color: 'var(--am-line)' }}>{'★'.repeat(Math.max(0, 5 - r))}</span></span> : <span className="ds-muted">{s.status === 'completed' ? 'Not rated' : '—'}</span>; } },
    { key: 'act', header: '', align: 'right', render: s => (
      <span onClick={e => e.stopPropagation()}>
        <Button variant="icon" size="sm" aria-label="Delete session" title="Delete" disabled={busy} onClick={() => remove([s._id])}>🗑</Button>
      </span>
    ) },
  ];

  const by = stats?.byStatus || {};
  const dash = (v?: number) => (stats ? v ?? 0 : '—');

  return (
    <AdminLayout pageTitle={m.title}>
      <div className="ds-stack">
        <Hero
          title={m.title}
          subtitle={`Every ${m.noun} consultation between customers and astrologers — status, duration and billing.`}
          stats={[
            { label: `${label(m.noun)}s today`, value: dash(stats?.totalToday), icon: m.icon, note: stats ? `${stats.completedToday} completed` : undefined },
            { label: 'Revenue today', value: stats ? inr(stats.revenueToday) : '—', icon: '💰', note: stats ? `${inr(stats.revenue)} all time` : undefined },
            { label: 'Active now', value: dash(stats?.activeNow), icon: '🟢' },
            kind === 'chat'
              ? { label: 'Avg messages today', value: dash(stats?.avgMessagesToday), icon: '✉️' }
              : { label: 'Avg duration today', value: stats ? fmtMinutes(stats.avgDurationToday) : '—', icon: '⏱' },
          ]}
        />

        <SectionHeader icon={m.icon} title={`${m.title} Management`} subtitle={`${meta.totalCount.toLocaleString('en-IN')} shown with the current filters`}
          actions={<Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>} />

        <MiniStats active={filters.status || 'all'} onSelect={k => setFilters({ ...filters, status: k === 'all' ? '' : k })} items={[
          { key: 'all', label: 'All', value: dash(stats?.total), icon: m.icon },
          ...STATUSES[kind].map(s => ({ key: s, label: label(s), value: dash(by[s]) })),
        ]} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search customer, astrologer, phone or session ID" />
            <span className="ds-spacer" />
            <Button variant="ghost" icon="⚙" onClick={() => { setDraft(filters); setShowFilters(true); }}>
              Filters{activeFilterCount ? ` (${activeFilterCount})` : ''}
            </Button>
            <Button variant="ghost" icon="↻" onClick={() => load()}>Refresh</Button>
          </Toolbar>
          {selected.length > 0 && (
            <div className="ds-toolbar" style={{ background: 'var(--am-indigo-soft)', borderTop: '1px solid var(--am-line)' }}>
              <strong style={{ color: 'var(--am-indigo)' }}>{selected.length} selected</strong>
              <span className="ds-spacer" />
              <Button variant="danger" size="sm" loading={busy} onClick={() => remove(selected)}>Delete selected</Button>
              <Button variant="ghost" size="sm" onClick={() => setSelected([])}>Clear</Button>
            </div>
          )}
          <DataTable columns={columns} rows={rows} rowKey={s => s._id} loading={loading}
            onRowClick={s => router.push(`/sessions/${kind}/details/${encodeURIComponent(s._id)}`)}
            selectable selected={selected} onSelect={setSelected}
            empty={{ icon: m.icon, title: `No ${m.noun} sessions found`, text: search || activeFilterCount ? 'Try a different search or clear the filters.' : `${label(m.noun)} sessions appear here once customers start consultations.` }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.totalCount} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); setSelected([]); load(1, n); }} />
        </Card>
      </div>

      {showFilters && (
        <Modal title={`Filter ${m.noun} sessions`} icon="⚙" onClose={() => setShowFilters(false)}
          footer={<>
            <Button variant="ghost" onClick={() => { setFilters(NO_FILTERS); setShowFilters(false); }}>Clear all</Button>
            <Button onClick={() => { setFilters(draft); setShowFilters(false); }}>Apply filters</Button>
          </>}>
          <div className="ds-form">
            <Field label="Status" htmlFor="f-status">
              <Select id="f-status" value={draft.status} onChange={e => setDraft({ ...draft, status: e.target.value })}>
                <option value="">Any</option>{STATUSES[kind].map(s => <option key={s} value={s}>{label(s)}</option>)}
              </Select>
            </Field>
            <Field label="Astrologer" htmlFor="f-astro">
              <Input id="f-astro" value={draft.astrologer} onChange={e => setDraft({ ...draft, astrologer: e.target.value })} placeholder="Name, phone or email" />
            </Field>
            <Field label="Min amount (₹)" htmlFor="f-min">
              <Input id="f-min" type="number" min={0} value={draft.minAmount} onChange={e => setDraft({ ...draft, minAmount: e.target.value })} />
            </Field>
            <Field label="Max amount (₹)" htmlFor="f-max">
              <Input id="f-max" type="number" min={0} value={draft.maxAmount} onChange={e => setDraft({ ...draft, maxAmount: e.target.value })} />
            </Field>
            <Field label="From date" htmlFor="f-from">
              <Input id="f-from" type="date" value={draft.fromDate} onChange={e => setDraft({ ...draft, fromDate: e.target.value })} />
            </Field>
            <Field label="To date" htmlFor="f-to">
              <Input id="f-to" type="date" value={draft.toDate} onChange={e => setDraft({ ...draft, toDate: e.target.value })} />
            </Field>
            <Field label="Minimum rating" htmlFor="f-rating" full>
              <Select id="f-rating" value={draft.rating} onChange={e => setDraft({ ...draft, rating: e.target.value })}>
                <option value="">Any rating</option>
                {[1, 2, 3, 4].map(n => <option key={n} value={n}>{n} star{n > 1 ? 's' : ''} & above</option>)}
                <option value="5">5 stars only</option>
              </Select>
            </Field>
          </div>
        </Modal>
      )}
    </AdminLayout>
  );
}
