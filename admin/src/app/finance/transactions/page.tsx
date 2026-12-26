'use client';

import { gstLines, gstShort } from '@/lib/gst-text';
import { Suspense, useCallback, useEffect, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, Card, Toolbar, SearchBox, Pills, DataTable, Pager, Button, Tag, StatusTag, Person, Drawer, Modal,
  Field, Select, Input, KV, Spinner, confirm, askReason, toast, inr, fmtDate, downloadCsv, type Column, type Tone,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

type Txn = {
  _id: string; user_id: string; user_type?: string | null; user_name: string; user_email?: string | null; user_phone?: string | null;
  transaction_type: string; amount: number; gst_rate?: number; gst_amount?: number; gst_mode?: string; base_amount?: number; total_amount?: number; status: string; payment_method?: string; reference_id?: string; description?: string;
  gateway_transaction_id?: string; notes?: string; created_at: string; on_hold?: boolean;
  bank_details?: { account_number: string; ifsc_code: string; bank_name?: string };
  account_details?: { upi_id?: string; account_holder_name?: string; account_number?: string; bank_name?: string; ifsc_code?: string };
};
type Summary = { totalAmount: number; completedAmount: number; pendingAmount: number; pendingCount: number };
type ListRes = { data: { transactions: Txn[]; summary: Summary; pagination: { totalPages: number; totalCount: number } } };
type Filters = { type: string; dateFrom: string; dateTo: string };
const NO_FILTERS: Filters = { type: '', dateFrom: '', dateTo: '' };
type StatusPill = '' | 'pending' | 'completed' | 'processing' | 'failed';

const TYPES: Record<string, { label: string; tone: Tone; credit: boolean }> = {
  recharge: { label: 'Recharge', tone: 'indigo', credit: true },
  credit: { label: 'Credit', tone: 'success', credit: true },
  commission: { label: 'Commission', tone: 'success', credit: true },
  refund: { label: 'Refund', tone: 'info', credit: true },
  debit: { label: 'Debit', tone: 'danger', credit: false },
  payment: { label: 'Payment', tone: 'danger', credit: false },
  withdrawal: { label: 'Withdrawal', tone: 'warning', credit: false },
};
const METHODS: Record<string, string> = { upi: 'UPI', bank_transfer: 'Bank Transfer', razorpay: 'Razorpay', paytm: 'Paytm', wallet: 'Wallet', cash: 'Cash', card: 'Card' };
const typeOf = (t: string) => TYPES[t] ?? { label: t, tone: 'neutral' as Tone, credit: false };
const signed = (t: Txn) => (
  <strong style={{ color: typeOf(t.transaction_type).credit ? 'var(--am-success)' : '#dc2626' }}>
    {typeOf(t.transaction_type).credit ? '+' : '−'}₹{Number(t.amount || 0).toLocaleString('en-IN')}
  </strong>
);
const payoutTo = (t: Txn) => t.account_details?.upi_id
  || (t.account_details?.account_number ? `•••${t.account_details.account_number.slice(-4)} · ${t.account_details.bank_name || ''}` : '');

function TransactionsContent() {
  const router = useRouter();
  const userId = useSearchParams()?.get('user_id') || '';
  const [rows, setRows] = useState<Txn[]>([]);
  const [summary, setSummary] = useState<Summary>({ totalAmount: 0, completedAmount: 0, pendingAmount: 0, pendingCount: 0 });
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(30);
  const [meta, setMeta] = useState({ totalPages: 1, totalCount: 0 });
  const [search, setSearch] = useState('');
  const [status, setStatus] = useState<StatusPill>('');
  const [filters, setFilters] = useState<Filters>(NO_FILTERS);
  const [draft, setDraft] = useState<Filters>(NO_FILTERS);
  const [showFilters, setShowFilters] = useState(false);
  const [view, setView] = useState<Txn | null>(null);
  const [busy, setBusy] = useState(false);

  const params = useCallback((p: number, l: number) => qs({
    page: p, limit: l, search: search.trim(), user_id: userId, status, type: filters.type, date_from: filters.dateFrom, date_to: filters.dateTo,
  }), [search, userId, status, filters]);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/finance/transactions?${params(p, l)}`);
      setRows(r.data.transactions);
      if (r.data.summary) setSummary(r.data.summary);
      setMeta({ totalPages: r.data.pagination.totalPages || 1, totalCount: r.data.pagination.totalCount });
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [page, limit, params]);

  useEffect(() => { const t = setTimeout(() => { setPage(1); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, status, filters, userId]); // eslint-disable-line react-hooks/exhaustive-deps

  const go = (p: number) => { setPage(p); load(p); };
  const activeFilterCount = Object.values(filters).filter(Boolean).length;

  const decide = async (t: Txn, action: 'approve' | 'reject') => {
    let note = `Transaction ${action}d by admin`;
    if (action === 'reject' && isPayout(t)) {
      const why = await askReason({ title: 'Reject this payout?', reasonLabel: 'Reason (they will see it)', confirmLabel: 'Reject', danger: true,
        text: `₹${Number(t.amount).toLocaleString('en-IN')} goes back to ${t.user_name}'s balance.` });
      if (!why) return;
      note = why;
    }
    const ok = (action === 'reject' && isPayout(t)) || await confirm({
      title: action === 'reject' ? 'Reject this transaction?' : isPayout(t) ? 'Approve this payout?' : 'Check this payment with Razorpay?',
      text: `${typeOf(t.transaction_type).label} of ₹${Number(t.amount).toLocaleString('en-IN')} for ${t.user_name}. ${action === 'approve' && !isPayout(t) ? 'It is completed only if Razorpay confirms the money was received.' : 'This cannot be undone.'}`,
      confirmLabel: action === 'reject' ? 'Reject' : isPayout(t) ? 'Approve' : 'Check payment', danger: action === 'reject',
    });
    if (!ok) return;
    setBusy(true);
    try {
      await api(`/api/finance/transactions/${t._id}`, {
        method: 'PATCH',
        body: { status: action === 'approve' ? 'completed' : 'failed', admin_action: action, admin_notes: note },
      });
      toast.ok(`Transaction ${action}d`);
      setView(null); load();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(false); }
  };

  const exportCsv = async () => {
    try {
      const r = await api<ListRes>(`/api/finance/transactions?${params(1, 1000)}`);
      downloadCsv(`transactions-${new Date().toISOString().slice(0, 10)}.csv`,
        ['Reference', 'User', 'Email', 'User type', 'Type', 'Amount', 'GST', 'GST %', 'GST type', 'Total paid', 'Status', 'Method', 'Description', 'Date'],
        r.data.transactions.map(t => [t.reference_id, t.user_name, t.user_email, t.user_type, t.transaction_type, t.amount, t.gst_amount ?? '', t.gst_rate ?? '', t.gst_mode === 'exclusive' ? 'Added on top' : t.gst_mode === 'wallet' ? 'Paid at recharge' : t.gst_amount ? 'Included' : '', t.total_amount ?? t.amount, t.status, t.payment_method, t.description, fmtDate(t.created_at, true)]));
    } catch (e) { toast.err((e as Error).message); }
  };

  const columns: Column<Txn>[] = [
    { key: 'ref', header: 'Reference', render: t => <span className="ds-mono" style={{ color: 'var(--am-indigo)' }}>{t.reference_id || '—'}</span> },
    { key: 'user', header: 'User', render: t => <Person name={t.user_name} sub={<>{t.user_email || t.user_phone || '—'}{t.user_type && <> · {t.user_type}</>}</>} /> },
    { key: 'type', header: 'Type', render: t => <Tag tone={typeOf(t.transaction_type).tone}>{typeOf(t.transaction_type).label}</Tag> },
    { key: 'amount', header: 'Amount', align: 'right', render: t => <>{signed(t)}{!!gstShort(t) && <><br /><small className="ds-muted" style={{ whiteSpace: 'nowrap' }}>{gstShort(t)}</small></>}</> },
    { key: 'status', header: 'Status', render: t => <StatusTag status={t.status} /> },
    {
      key: 'method', header: 'Method', render: t => (
        <span>{METHODS[t.payment_method || ''] || t.payment_method || '—'}
          {t.transaction_type === 'withdrawal' && payoutTo(t) && <><br /><small className="ds-muted">{payoutTo(t)}</small></>}
        </span>
      ),
    },
    { key: 'desc', header: 'Description', render: t => <span className="ds-muted" style={{ display: 'inline-block', maxWidth: 260 }}>{t.description || '—'}</span> },
    { key: 'date', header: 'Date', render: t => fmtDate(t.created_at, true) },
    {
      key: 'actions', header: '', render: t => t.status === 'pending' && isPayout(t) && t.on_hold ? <Tag tone="neutral" dot>On hold</Tag> : t.status === 'pending' ? (
        <span className="ds-row" style={{ gap: 6, flexWrap: 'nowrap' }} onClick={e => e.stopPropagation()}>
          <Button variant="success" size="sm" disabled={busy} onClick={() => decide(t, 'approve')}>{isPayout(t) ? 'Approve' : 'Check payment'}</Button>
          <Button variant="danger" size="sm" disabled={busy} onClick={() => decide(t, 'reject')}>Reject</Button>
        </span>
      ) : null,
    },
  ];

  return (
    <AdminLayout pageTitle="Transactions">
      <div className="ds-stack">
        <Hero
          title="Transactions"
          subtitle="Every wallet recharge, payment, earning, refund and payout. Payout requests are easier to handle in Money → Payouts."
          kicker={userId ? 'Filtered to one user' : undefined}
          stats={[
            { label: 'Total amount', value: inr(summary.totalAmount), icon: '💰' },
            { label: 'Completed', value: inr(summary.completedAmount), icon: '✅' },
            { label: 'Pending', value: inr(summary.pendingAmount), icon: '⏳', note: summary.pendingCount ? `${summary.pendingCount} awaiting action` : undefined, warn: !!summary.pendingCount },
            { label: 'Transactions', value: meta.totalCount.toLocaleString('en-IN'), icon: '🧾' },
          ]}
        />

        <SectionHeader icon="🧾" title="Transaction Management" subtitle={`${meta.totalCount} shown with the current filters`}
          actions={<>
            {userId && <Button variant="soft" icon="✕" onClick={() => router.push('/finance/transactions')}>Show all users</Button>}
            <Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>
          </>} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search name, email or reference" />
            <Pills value={status} onChange={setStatus} options={[
              { value: '', label: 'All' }, { value: 'pending', label: 'Pending' }, { value: 'completed', label: 'Completed' },
              { value: 'processing', label: 'Processing' }, { value: 'failed', label: 'Failed' },
            ]} />
            <Button variant="ghost" icon="⚙" onClick={() => { setDraft(filters); setShowFilters(true); }}>
              Filters{activeFilterCount ? ` (${activeFilterCount})` : ''}
            </Button>
          </Toolbar>
          <DataTable columns={columns} rows={rows} rowKey={t => t._id} loading={loading} onRowClick={setView}
            empty={{ icon: '🧾', title: 'No transactions found', text: search || activeFilterCount || status ? 'Try a different search or clear the filters.' : 'Transactions appear here as customers recharge and book sessions.' }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.totalCount} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); load(1, n); }} />
        </Card>
      </div>

      {view && (
        <Drawer title="Transaction" subtitle={view.reference_id} onClose={() => setView(null)} headerExtra={<StatusTag status={view.status} />}
          footer={view.status === 'pending' ? <>
            <Button variant="danger" loading={busy} onClick={() => decide(view, 'reject')}>Reject</Button>
            <span className="ds-spacer" />
            <Button variant="success" loading={busy} onClick={() => decide(view, 'approve')}>{isPayout(view) ? 'Approve' : 'Check payment'}</Button>
          </> : undefined}>
          <div className="ds-stack">
            <Card>
              <div className="ds-row" style={{ justifyContent: 'space-between' }}>
                <Person name={view.user_name} sub={view.user_email || view.user_phone || undefined} size={48} />
                <div style={{ fontSize: 22 }}>{signed(view)}</div>
              </div>
            </Card>
            <Card title="Details">
              <KV rows={[
                ['Transaction ID', <span key="id" className="ds-mono">{view._id}</span>],
                ['Reference ID', view.reference_id || '—'],
                ['Type', <Tag key="t" tone={typeOf(view.transaction_type).tone}>{typeOf(view.transaction_type).label}</Tag>],
                ['Amount', `₹${Number(view.amount || 0).toLocaleString('en-IN')}`],
                ...gstLines(view),
                ['Payment method', METHODS[view.payment_method || ''] || view.payment_method || '—'],
                ['Gateway reference', view.gateway_transaction_id || '—'],
                ['User type', view.user_type || '—'],
                ['Created', fmtDate(view.created_at, true)],
              ]} />
            </Card>
            <Card title="Description & notes">
              <KV stacked rows={[
                ['Description', view.description || 'No description'],
                ...(view.notes ? [['Notes', view.notes] as [string, string]] : []),
              ]} />
            </Card>
            {(view.bank_details || view.account_details) && (
              <Card title="Payout account">
                <KV rows={[
                  ['Account holder', view.account_details?.account_holder_name || '—'],
                  ['UPI ID', view.account_details?.upi_id || '—'],
                  ['Account number', view.account_details?.account_number || view.bank_details?.account_number || '—'],
                  ['IFSC', view.account_details?.ifsc_code || view.bank_details?.ifsc_code || '—'],
                  ['Bank', view.account_details?.bank_name || view.bank_details?.bank_name || '—'],
                ]} />
              </Card>
            )}
          </div>
        </Drawer>
      )}

      {showFilters && (
        <Modal title="Filter transactions" icon="⚙" onClose={() => setShowFilters(false)}
          footer={<>
            <Button variant="ghost" onClick={() => { setFilters(NO_FILTERS); setShowFilters(false); }}>Clear all</Button>
            <Button onClick={() => { setFilters(draft); setShowFilters(false); }}>Apply filters</Button>
          </>}>
          <div className="ds-form">
            <Field label="Transaction type" full htmlFor="f-type">
              <Select id="f-type" value={draft.type} onChange={e => setDraft({ ...draft, type: e.target.value })}>
                <option value="">All types</option>
                {Object.entries(TYPES).map(([k, v]) => <option key={k} value={k}>{v.label}</option>)}
              </Select>
            </Field>
            <Field label="From date" htmlFor="f-from"><Input id="f-from" type="date" value={draft.dateFrom} onChange={e => setDraft({ ...draft, dateFrom: e.target.value })} /></Field>
            <Field label="To date" htmlFor="f-to"><Input id="f-to" type="date" value={draft.dateTo} onChange={e => setDraft({ ...draft, dateTo: e.target.value })} /></Field>
          </div>
        </Modal>
      )}
    </AdminLayout>
  );
}

const isPayout = (t: { transaction_type: string }) => t.transaction_type === 'withdrawal';

export default function TransactionsPage() {
  return (
    <Suspense fallback={<AdminLayout pageTitle="Transactions"><Spinner label="Loading transactions…" /></AdminLayout>}>
      <TransactionsContent />
    </Suspense>
  );
}
