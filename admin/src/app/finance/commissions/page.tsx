'use client';

import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, Card, Toolbar, SearchBox, DataTable, Pager, Button, StatusTag, Person, Drawer, Modal,
  Field, Select, Input, KV, toast, inr, fmtDate, downloadCsv, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

type Part = { count: number; revenue: number; astrologer_earnings: number; platform_commission: number; platform_rate: number };
type Commission = {
  _id: string; astrologer_id: string; astrologer_name: string; email?: string; phone?: string; status: string;
  commission_rates: { call_rate: number; chat_rate: number; video_rate: number };
  sessions: { call: Part; chat: Part; video: Part };
  total_sessions: number; total_revenue: number; total_astrologer_earnings: number; total_platform_commission: number;
  wallet_balance: number; last_session: string | null; created_at: string;
};
type Summary = { totalSessions: number; totalRevenue: number; platformCommission: number; astrologerEarnings: number };
type ListRes = { data: { commissions: Commission[]; summary: Summary; pagination: { totalPages: number; totalCount: number } } };
type Filters = { status: string; dateFrom: string; dateTo: string };
const NO_FILTERS: Filters = { status: '', dateFrom: '', dateTo: '' };
const rupees = (n?: number) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;

export default function CommissionsPage() {
  const [rows, setRows] = useState<Commission[]>([]);
  const [summary, setSummary] = useState<Summary>({ totalSessions: 0, totalRevenue: 0, platformCommission: 0, astrologerEarnings: 0 });
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(30);
  const [meta, setMeta] = useState({ totalPages: 1, totalCount: 0 });
  const [search, setSearch] = useState('');
  const [filters, setFilters] = useState<Filters>(NO_FILTERS);
  const [draft, setDraft] = useState<Filters>(NO_FILTERS);
  const [showFilters, setShowFilters] = useState(false);
  const [view, setView] = useState<Commission | null>(null);

  const params = useCallback((p: number, l: number) => qs({
    page: p, limit: l, search: search.trim(), status: filters.status, date_from: filters.dateFrom, date_to: filters.dateTo,
  }), [search, filters]);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/finance/commissions?${params(p, l)}`);
      setRows(r.data.commissions);
      if (r.data.summary) setSummary(r.data.summary);
      setMeta({ totalPages: r.data.pagination.totalPages || 1, totalCount: r.data.pagination.totalCount });
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [page, limit, params]);

  useEffect(() => { const t = setTimeout(() => { setPage(1); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, filters]); // eslint-disable-line react-hooks/exhaustive-deps

  const go = (p: number) => { setPage(p); load(p); };
  const activeFilterCount = Object.values(filters).filter(Boolean).length;
  const period = filters.dateFrom || filters.dateTo ? `${filters.dateFrom || '…'} → ${filters.dateTo || 'today'}` : 'All time';

  const exportCsv = async () => {
    try {
      const r = await api<ListRes>(`/api/finance/commissions?${params(1, 1000)}`);
      downloadCsv(`commissions-${new Date().toISOString().slice(0, 10)}.csv`,
        ['Astrologer', 'Email', 'Status', 'Sessions', 'Call', 'Chat', 'Video', 'Revenue', 'Astrologer earnings', 'Platform commission', 'Call %', 'Chat %', 'Video %', 'Wallet', 'Last session'],
        r.data.commissions.map(c => [c.astrologer_name, c.email, c.status, c.total_sessions, c.sessions.call.count, c.sessions.chat.count, c.sessions.video.count,
          c.total_revenue, c.total_astrologer_earnings, c.total_platform_commission, c.commission_rates.call_rate, c.commission_rates.chat_rate, c.commission_rates.video_rate,
          c.wallet_balance, fmtDate(c.last_session)]));
    } catch (e) { toast.err((e as Error).message); }
  };

  const columns: Column<Commission>[] = [
    { key: 'name', header: 'Astrologer', render: c => <Person name={c.astrologer_name} sub={c.email || c.phone} /> },
    { key: 'status', header: 'Status', render: c => <StatusTag status={c.status} /> },
    {
      key: 'sessions', header: 'Sessions', render: c => (
        <span><strong>{c.total_sessions}</strong><br /><small className="ds-muted">📞 {c.sessions.call.count} · 💬 {c.sessions.chat.count} · 🎥 {c.sessions.video.count}</small></span>
      ),
    },
    { key: 'revenue', header: 'Revenue', align: 'right', render: c => <strong style={{ color: 'var(--am-indigo)' }}>{rupees(c.total_revenue)}</strong> },
    { key: 'earn', header: 'Earnings', align: 'right', render: c => <span style={{ color: 'var(--am-success)' }}>{rupees(c.total_astrologer_earnings)}</span> },
    { key: 'platform', header: 'Platform', align: 'right', render: c => <span style={{ color: '#b45309' }}>{rupees(c.total_platform_commission)}</span> },
    { key: 'rates', header: 'Platform rates', render: c => <span className="ds-mono">📞 {c.commission_rates?.call_rate ?? 0}% · 💬 {c.commission_rates?.chat_rate ?? 0}% · 🎥 {c.commission_rates?.video_rate ?? 0}%</span> },
    { key: 'wallet', header: 'Wallet', align: 'right', render: c => rupees(c.wallet_balance) },
    { key: 'last', header: 'Last session', render: c => c.last_session ? fmtDate(c.last_session) : <span className="ds-muted">No sessions</span> },
  ];

  return (
    <AdminLayout pageTitle="Commissions">
      <div className="ds-stack">
        <Hero
          title="Commissions"
          subtitle="Session revenue split between astrologers and the platform (completed sessions only)."
          kicker={period}
          stats={[
            { label: 'Session revenue', value: inr(summary.totalRevenue), icon: '💰' },
            { label: 'Astrologer earnings', value: inr(summary.astrologerEarnings), icon: '♉' },
            { label: 'Platform commission', value: inr(summary.platformCommission), icon: '🏦' },
            { label: 'Completed sessions', value: summary.totalSessions.toLocaleString('en-IN'), icon: '✅' },
          ]}
        />

        <SectionHeader icon="🏦" title="Astrologer Commissions" subtitle={`${meta.totalCount} astrologers with the current filters`}
          actions={<Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search astrologer name or email" />
            <Button variant="ghost" icon="⚙" onClick={() => { setDraft(filters); setShowFilters(true); }}>
              Filters{activeFilterCount ? ` (${activeFilterCount})` : ''}
            </Button>
          </Toolbar>
          <DataTable columns={columns} rows={rows} rowKey={c => c._id} loading={loading} onRowClick={setView}
            empty={{ icon: '🏦', title: 'No astrologers found', text: search || activeFilterCount ? 'Try a different search or clear the filters.' : 'Commission figures appear once astrologers complete sessions.' }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.totalCount} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); load(1, n); }} />
        </Card>
      </div>

      {view && (
        <Drawer title="Commission" subtitle={view.astrologer_name} onClose={() => setView(null)} headerExtra={<StatusTag status={view.status} />}
          footer={<Button href={`/finance/transactions?user_id=${encodeURIComponent(view.astrologer_id)}`}>View transactions</Button>}>
          <div className="ds-stack">
            <Card>
              <Person name={view.astrologer_name} sub={view.email || view.phone} size={48} />
            </Card>
            <Card title="Totals" subtitle={period}>
              <KV rows={[
                ['Sessions', view.total_sessions], ['Revenue', rupees(view.total_revenue)],
                ['Astrologer earnings', rupees(view.total_astrologer_earnings)], ['Platform commission', rupees(view.total_platform_commission)],
                ['Wallet balance', rupees(view.wallet_balance)], ['Last session', fmtDate(view.last_session, true)],
              ]} />
            </Card>
            {(['call', 'chat', 'video'] as const).map(k => (
              <Card key={k} title={{ call: '📞 Voice calls', chat: '💬 Chats', video: '🎥 Video calls' }[k]}>
                <KV rows={[
                  ['Sessions', view.sessions[k].count], ['Revenue', rupees(view.sessions[k].revenue)],
                  ['Platform rate', `${view.sessions[k].platform_rate}%`], ['Platform commission', rupees(view.sessions[k].platform_commission)],
                  ['Astrologer earnings', rupees(view.sessions[k].astrologer_earnings)],
                ]} />
              </Card>
            ))}
          </div>
        </Drawer>
      )}

      {showFilters && (
        <Modal title="Filter commissions" icon="⚙" onClose={() => setShowFilters(false)}
          footer={<>
            <Button variant="ghost" onClick={() => { setFilters(NO_FILTERS); setShowFilters(false); }}>Clear all</Button>
            <Button onClick={() => { setFilters(draft); setShowFilters(false); }}>Apply filters</Button>
          </>}>
          <div className="ds-form">
            <Field label="Account status" full htmlFor="c-status">
              <Select id="c-status" value={draft.status} onChange={e => setDraft({ ...draft, status: e.target.value })}>
                <option value="">Any</option><option value="active">Active</option><option value="inactive">Inactive</option>
                <option value="pending_verification">Pending verification</option><option value="suspended">Suspended</option><option value="banned">Banned</option>
              </Select>
            </Field>
            <Field label="Sessions from" htmlFor="c-from"><Input id="c-from" type="date" value={draft.dateFrom} onChange={e => setDraft({ ...draft, dateFrom: e.target.value })} /></Field>
            <Field label="Sessions to" htmlFor="c-to"><Input id="c-to" type="date" value={draft.dateTo} onChange={e => setDraft({ ...draft, dateTo: e.target.value })} /></Field>
          </div>
        </Modal>
      )}
    </AdminLayout>
  );
}
