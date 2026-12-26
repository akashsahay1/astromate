'use client';

import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, MiniStats, Card, Toolbar, SearchBox, DataTable, Pager, Button, Tag, StatusTag, Person, Drawer, Modal,
  Field, Select, Input, KV, toast, inr, fmtDate, downloadCsv, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

type Wallet = {
  _id: string; user_id: string; user_name: string; user_type: Who | 'customer'; reserved_balance?: number; email?: string; phone?: string;
  wallet_balance: number; total_spent?: number; total_earned?: number; total_recharged?: number; total_withdrawn?: number;
  session_count: number; status: string; last_transaction: string; created_at: string; transaction_count: number;
};
type Summary = { totalBalance: number; customers: number; astrologers: number; pandits: number; sellers: number };
type ListRes = { data: { wallets: Wallet[]; summary: Summary; pagination: { totalPages: number; totalCount: number } } };
type Filters = { status: string; minBalance: string; maxBalance: string };
const NO_FILTERS: Filters = { status: '', minBalance: '', maxBalance: '' };
type Who = '' | 'customer' | 'astrologer' | 'pandit' | 'merch';
const TYPE_NAME: Record<string, string> = { customer: 'Customer', astrologer: 'Astrologer', pandit: 'Pandit', merch: 'Seller' };
const EMPTY: Summary = { totalBalance: 0, customers: 0, astrologers: 0, pandits: 0, sellers: 0 };
const rupees = (n?: number) => `₹${Number(n || 0).toLocaleString('en-IN')}`;

export default function WalletsPage() {
  const [rows, setRows] = useState<Wallet[]>([]);
  const [summary, setSummary] = useState<Summary>(EMPTY);
  const [allSummary, setAllSummary] = useState<Summary>(EMPTY);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(30);
  const [meta, setMeta] = useState({ totalPages: 1, totalCount: 0 });
  const [search, setSearch] = useState('');
  const [who, setWho] = useState<Who>('');
  const [filters, setFilters] = useState<Filters>(NO_FILTERS);
  const [draft, setDraft] = useState<Filters>(NO_FILTERS);
  const [showFilters, setShowFilters] = useState(false);
  const [view, setView] = useState<Wallet | null>(null);

  const params = useCallback((p: number, l: number) => qs({
    page: p, limit: l, search: search.trim(), type: who, status: filters.status, min_balance: filters.minBalance, max_balance: filters.maxBalance,
  }), [search, who, filters]);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/finance/wallets?${params(p, l)}`);
      setRows(r.data.wallets);
      if (r.data.summary) setSummary(r.data.summary);
      setMeta({ totalPages: r.data.pagination.totalPages || 1, totalCount: r.data.pagination.totalCount });
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [page, limit, params]);

  // Unfiltered totals for the hero (1-row query reading the summary)
  useEffect(() => { api<ListRes>('/api/finance/wallets?limit=1').then(r => r.data.summary && setAllSummary(r.data.summary)).catch(() => {}); }, []);
  useEffect(() => { const t = setTimeout(() => { setPage(1); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, who, filters]); // eslint-disable-line react-hooks/exhaustive-deps

  const go = (p: number) => { setPage(p); load(p); };
  const activeFilterCount = Object.values(filters).filter(Boolean).length;

  const exportCsv = async () => {
    try {
      const r = await api<ListRes>(`/api/finance/wallets?${params(1, 1000)}`);
      downloadCsv(`wallets-${new Date().toISOString().slice(0, 10)}.csv`,
        ['Name', 'Type', 'Email', 'Phone', 'Balance', 'Spent / Earned', 'Recharged / Withdrawn', 'Sessions', 'Transactions', 'Status', 'Last transaction'],
        r.data.wallets.map(w => [w.user_name, w.user_type, w.email, w.phone, w.wallet_balance,
          w.user_type === 'customer' ? w.total_spent : w.total_earned, w.user_type === 'customer' ? w.total_recharged : w.total_withdrawn,
          w.session_count, w.transaction_count, w.status, fmtDate(w.last_transaction)]));
    } catch (e) { toast.err((e as Error).message); }
  };

  const columns: Column<Wallet>[] = [
    { key: 'user', header: 'User', render: w => <Person name={w.user_name} sub={w.email || w.phone} /> },
    { key: 'type', header: 'Type', render: w => <Tag tone={w.user_type === 'customer' ? 'indigo' : 'gold'}>{TYPE_NAME[w.user_type] || w.user_type}</Tag> },
    { key: 'phone', header: 'Phone', render: w => w.phone || '—' },
    { key: 'balance', header: 'Balance', align: 'right', render: w => <strong style={{ color: 'var(--am-success)' }}>{rupees(w.wallet_balance)}</strong> },
    { key: 'spent', header: 'Spent / Earned', align: 'right', render: w => w.user_type === 'customer' ? rupees(w.total_spent) : rupees(w.total_earned) },
    { key: 'moved', header: 'Recharged / Withdrawn', align: 'right', render: w => w.user_type === 'customer' ? rupees(w.total_recharged) : rupees(w.total_withdrawn) },
    { key: 'sessions', header: 'Sessions', align: 'center', render: w => w.session_count },
    { key: 'txns', header: 'Txns', align: 'center', render: w => w.transaction_count },
    { key: 'status', header: 'Status', render: w => <StatusTag status={w.status} /> },
    { key: 'last', header: 'Last activity', render: w => fmtDate(w.last_transaction) },
  ];

  return (
    <AdminLayout pageTitle="Wallets">
      <div className="ds-stack">
        <Hero
          title="Wallets"
          subtitle="Customer wallets, and the balances of astrologers, pandits and sellers: earnings and payouts."
          stats={[
            { label: 'Money held in wallets', value: inr(allSummary.totalBalance), icon: '👛' },
            { label: 'Customer wallets', value: allSummary.customers.toLocaleString('en-IN'), icon: '👥' },
            { label: 'Earner wallets', value: (allSummary.astrologers + allSummary.pandits + allSummary.sellers).toLocaleString('en-IN'), icon: '♉', note: `${allSummary.astrologers} astrologers · ${allSummary.pandits} pandits · ${allSummary.sellers} sellers` },
          ]}
        />

        <SectionHeader icon="👛" title="Wallet Management" subtitle={`${meta.totalCount} wallets · ${inr(summary.totalBalance)} balance with the current filters`}
          actions={<Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>} />

        <MiniStats active={who || 'all'} onSelect={k => setWho(k === 'all' ? '' : k as Who)} items={[
          { key: 'all', label: 'All wallets', value: (allSummary.customers + allSummary.astrologers + allSummary.pandits + allSummary.sellers).toLocaleString('en-IN'), icon: '👛' },
          { key: 'customer', label: 'Customers', value: allSummary.customers.toLocaleString('en-IN'), icon: '👥' },
          { key: 'astrologer', label: 'Astrologers', value: allSummary.astrologers.toLocaleString('en-IN'), icon: '♉' },
          { key: 'pandit', label: 'Pandits', value: allSummary.pandits.toLocaleString('en-IN'), icon: '🕉️' },
          { key: 'merch', label: 'Sellers', value: allSummary.sellers.toLocaleString('en-IN'), icon: '🛍️' },
        ]} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search name, email or phone" />
            <Button variant="ghost" icon="⚙" onClick={() => { setDraft(filters); setShowFilters(true); }}>
              Filters{activeFilterCount ? ` (${activeFilterCount})` : ''}
            </Button>
          </Toolbar>
          <DataTable columns={columns} rows={rows} rowKey={w => w._id} loading={loading} onRowClick={setView}
            empty={{ icon: '👛', title: 'No wallets found', text: search || activeFilterCount ? 'Try a different search or clear the filters.' : 'Wallets appear as customers and astrologers sign up.' }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.totalCount} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); load(1, n); }} />
        </Card>
      </div>

      {view && (
        <Drawer title="Wallet" subtitle={view.user_name} onClose={() => setView(null)} headerExtra={<StatusTag status={view.status} />}
          footer={<Button href={`/finance/transactions?user_id=${encodeURIComponent(view.user_id)}`}>View transactions</Button>}>
          <div className="ds-stack">
            <Card>
              <div className="ds-row" style={{ justifyContent: 'space-between' }}>
                <Person name={view.user_name} sub={TYPE_NAME[view.user_type] || view.user_type} size={48} />
                <div style={{ textAlign: 'right' }}>
                  <div className="ds-muted" style={{ fontSize: 12 }}>Balance</div>
                  <strong style={{ fontSize: 22, color: 'var(--am-indigo)' }}>{rupees(view.wallet_balance)}</strong>
                </div>
              </div>
            </Card>
            <Card title="Activity">
              <KV rows={view.user_type === 'customer' ? [
                ['Total recharged', rupees(view.total_recharged)], ['Total spent', rupees(view.total_spent)],
                ['Sessions', view.session_count], ['Transactions', view.transaction_count], ['Last activity', fmtDate(view.last_transaction, true)],
              ] : [
                ['Total earned', rupees(view.total_earned)], ['Total withdrawn', rupees(view.total_withdrawn)],
                ...(view.reserved_balance ? [['Waiting for payout', rupees(view.reserved_balance)] as [string, string]] : []),
                ['Sessions', view.session_count], ['Transactions', view.transaction_count], ['Last activity', fmtDate(view.last_transaction, true)],
              ]} />
            </Card>
            <Card title="Contact">
              <KV rows={[['Email', view.email || '—'], ['Phone', view.phone || '—'], ['Joined', fmtDate(view.created_at)]]} />
            </Card>
          </div>
        </Drawer>
      )}

      {showFilters && (
        <Modal title="Filter wallets" icon="⚙" onClose={() => setShowFilters(false)}
          footer={<>
            <Button variant="ghost" onClick={() => { setFilters(NO_FILTERS); setShowFilters(false); }}>Clear all</Button>
            <Button onClick={() => { setFilters(draft); setShowFilters(false); }}>Apply filters</Button>
          </>}>
          <div className="ds-form">
            <Field label="Account status" full htmlFor="w-status">
              <Select id="w-status" value={draft.status} onChange={e => setDraft({ ...draft, status: e.target.value })}>
                <option value="">Any</option><option value="active">Active</option><option value="inactive">Inactive</option>
                <option value="pending_verification">Pending verification</option><option value="suspended">Suspended</option><option value="banned">Banned</option>
              </Select>
            </Field>
            <Field label="Min balance (₹)" htmlFor="w-min"><Input id="w-min" type="number" min={0} value={draft.minBalance} onChange={e => setDraft({ ...draft, minBalance: e.target.value })} /></Field>
            <Field label="Max balance (₹)" htmlFor="w-max"><Input id="w-max" type="number" min={0} value={draft.maxBalance} onChange={e => setDraft({ ...draft, maxBalance: e.target.value })} /></Field>
          </div>
        </Modal>
      )}
    </AdminLayout>
  );
}
