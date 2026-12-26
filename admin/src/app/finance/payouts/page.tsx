'use client';

// Money → Payouts (the client's design: AdminPanel.jsx "Payouts"): what each astrologer, pandit and seller earned,
// was paid and is still owed, and their payout requests. Approving means the money was sent by hand (bank / UPI).
import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, Card, Toolbar, SearchBox, Pills, DataTable, Button, Tag, Person, Drawer, Modal, Field, Textarea, KV,
  confirm, askReason, toast, inr, fmtDate, downloadCsv, type Column, type Tone,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

type Req = { _id: string; reference_id?: string; amount: number; method: string; account: Record<string, string>; note: string; created_at: string; on_hold: boolean; hold_note: string };
type Row = {
  user_id: string; display_id?: string; name: string; owner: string; role: 'astrologer' | 'pandit' | 'merch'; photo: string | null; status: string;
  jobs: number; gross: number; fee: number; net: number; paid: number; balance: number; available: number; rate: number;
  upi_id: string; bank: { holder: string; number: string; bank: string; ifsc: string } | null; request: Req | null;
};
type Summary = { paidThisMonth: number; paidPeople: number; requested: number; requests: number; onHold: number; dues: number; commissionThisMonth: number;
  rates: { astrologer: number; pandit: number; merch: number; minimumPayout: number } };
const ROLE: Record<Row['role'], { label: string; tone: Tone; jobs: string }> = {
  astrologer: { label: 'Astrologer', tone: 'indigo', jobs: 'Sessions & bookings' }, pandit: { label: 'Pandit', tone: 'gold', jobs: 'Pujas' }, merch: { label: 'Seller', tone: 'success', jobs: 'Items delivered' },
};
// His withdrawal reject reasons (AdminPanel.jsx REJECT_REASONS_WD); "Other" asks for the text
const REJECT_REASONS = ['Insufficient balance', 'Suspicious activity', 'Bank details mismatch', 'Daily limit exceeded', 'Account under review', 'Other'];
const methodLabel = (r: Req) => r.method === 'upi' ? `UPI · ${r.account.upi_id || ''}` : `Bank · ${r.account.bank_name || ''} ••••${String(r.account.account_number || '').slice(-4)}`;

export default function PayoutsPage() {
  const [rows, setRows] = useState<Row[]>([]);
  const [summary, setSummary] = useState<Summary | null>(null);
  const [loading, setLoading] = useState(true);
  // ?search= lets the Astrologers / Pandits tables open this page on one person
  const [search, setSearch] = useState('');
  useEffect(() => { const q = new URLSearchParams(window.location.search).get('search'); if (q) setSearch(q); }, []);
  const [role, setRole] = useState<'' | Row['role']>('');
  const [view, setView] = useState<'' | 'requested' | 'hold'>('');
  const [open, setOpen] = useState<Row | null>(null);
  const [reject, setReject] = useState<{ row: Row; reason: string; other: string } | null>(null);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const r = await api<{ data: { rows: Row[]; summary: Summary } }>(`/api/finance/payouts?${qs({ role, view, search: search.trim() })}`);
      setRows(r.data.rows); setSummary(r.data.summary);
      setOpen(o => o && (r.data.rows.find(x => x.user_id === o.user_id) ?? null));
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [role, view, search]);
  useEffect(() => { const t = setTimeout(load, search ? 350 : 0); return () => clearTimeout(t); }, [load, search]);

  const decide = async (row: Row, body: Record<string, string>, done: string) => {
    setBusy(true);
    try {
      await api(`/api/finance/transactions/${row.request!._id}`, { method: 'PATCH', body });
      toast.ok(done); setReject(null); load();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(false); }
  };
  const approve = async (row: Row) => {
    const r = row.request!;
    if (!await confirm({ title: `Approve ${inr(r.amount)} for ${row.name}?`, confirmLabel: 'Approve payout',
      text: `Send the money first to ${methodLabel(r)}. Approving takes it off their balance and tells them it was sent. This cannot be undone.` })) return;
    decide(row, { status: 'completed', admin_action: 'approve', admin_notes: 'Payout sent' }, 'Payout approved');
  };
  const hold = async (row: Row) => {
    if (row.request!.on_hold) return decide(row, { status: 'pending', admin_action: 'unhold' }, 'Hold removed');
    const note = await askReason({ title: `Hold ${row.name}'s payout for review?`, reasonLabel: 'Why (for the team)', confirmLabel: 'Hold on review',
      text: 'It stays pending and the money stays reserved until you approve or reject it.' });
    if (note) decide(row, { status: 'pending', admin_action: 'hold', admin_notes: note }, 'Payout put on hold');
  };
  const doReject = () => {
    if (!reject) return;
    const why = reject.reason === 'Other' ? reject.other.trim() : reject.reason;
    if (why.length < 5) return toast.err('Write the reason (at least 5 characters). They will see it.');
    decide(reject.row, { status: 'failed', admin_action: 'reject', admin_notes: why }, 'Payout rejected, the amount is back in their balance');
  };

  const exportCsv = () => downloadCsv(`payouts-${new Date().toISOString().slice(0, 10)}.csv`,
    ['ID', 'Name', 'Type', 'Jobs', 'Gross', 'Platform fee', 'Net earned', 'Paid', 'Balance', 'Requested', 'Requested on', 'Status'],
    rows.map(r => [r.display_id || r.user_id, r.name, ROLE[r.role].label, r.jobs, r.gross, r.fee, r.net, r.paid, r.available, r.request?.amount ?? '',
      r.request ? fmtDate(r.request.created_at, true) : '', r.request ? (r.request.on_hold ? 'On hold' : 'Requested') : 'Up to date']));

  const statusTag = (r: Row) => r.request
    ? <Tag tone={r.request.on_hold ? 'neutral' : 'warning'} dot>{r.request.on_hold ? 'On hold' : 'Requested'}</Tag>
    : <Tag tone="success">Up to date</Tag>;
  const columns: Column<Row>[] = [
    { key: 'id', header: 'ID', render: r => <span className="ds-mono">{r.display_id || '—'}</span> },
    { key: 'who', header: 'Name', render: r => <Person name={r.name} src={r.photo} sub={ROLE[r.role].label} /> },
    { key: 'jobs', header: 'Jobs', align: 'center', render: r => r.jobs },
    { key: 'gross', header: 'Gross', align: 'right', render: r => <strong>{inr(r.gross)}</strong> },
    { key: 'fee', header: 'Platform Fee', align: 'right', render: r => <span style={{ color: 'var(--am-gold-ink, #A35200)' }}>{inr(r.fee)}</span> },
    { key: 'net', header: 'Net Payout', align: 'right', render: r => <strong>{inr(r.net)}</strong> },
    { key: 'paid', header: 'Paid', align: 'right', render: r => inr(r.paid) },
    { key: 'pending', header: 'Pending', align: 'right', render: r => <strong style={{ color: r.available > 0 ? '#dc2626' : undefined }}>{inr(r.available)}</strong> },
    { key: 'status', header: 'Status', render: statusTag },
    { key: 'act', header: '', render: r => r.request && !r.request.on_hold
      ? <span onClick={e => e.stopPropagation()}><Button size="sm" variant="gold" disabled={busy} onClick={() => approve(r)}>Pay {inr(r.request.amount)}</Button></span> : null },
  ];

  const s = summary;
  return (
    <AdminLayout pageTitle="Payouts">
      <div className="ds-stack">
        <Hero title="Payouts" kicker="Money" subtitle="Earnings of astrologers, pandits and sellers, what has been paid out, and payout requests to send."
          stats={[
            { label: 'Paid this month', value: inr(s?.paidThisMonth), icon: '🏦', note: s ? `${s.paidPeople} people` : undefined },
            { label: 'Payout requests', value: inr(s?.requested), icon: '⏳', note: s ? `${s.requests} waiting${s.onHold ? ` · ${s.onHold} on hold` : ''}` : undefined, warn: !!s?.requests },
            { label: 'Pending dues', value: inr(s?.dues), icon: '👛', note: 'Balances not yet withdrawn' },
            { label: 'Platform commission', value: inr(s?.commissionThisMonth), icon: '💼',
              note: s ? `This month · ${s.rates.astrologer}% / ${s.rates.pandit}% / ${s.rates.merch}%` : undefined },
          ]} />

        <SectionHeader icon="🏦" title="Payout Summary" subtitle={s ? `Minimum withdrawal ${inr(s.rates.minimumPayout)} · rates and minimum are in Settings → General` : undefined}
          actions={<Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search name, ID, email or phone" />
            <Pills value={view} onChange={setView} options={[{ value: '', label: 'Everyone' }, { value: 'requested', label: 'Requested' }, { value: 'hold', label: 'On hold' }]} />
            <Pills value={role} onChange={setRole} options={[{ value: '', label: 'All' }, { value: 'astrologer', label: 'Astrologers' }, { value: 'pandit', label: 'Pandits' }, { value: 'merch', label: 'Sellers' }]} />
          </Toolbar>
          <DataTable columns={columns} rows={rows} rowKey={r => r.user_id} loading={loading} onRowClick={setOpen}
            empty={{ icon: '🏦', title: view ? 'No payout requests' : 'No earnings yet', text: 'People appear here once they have earned money or asked for a payout.' }} />
        </Card>
      </div>

      {open && (
        <Drawer title="Payout Details" subtitle={open.display_id || open.user_id} onClose={() => setOpen(null)} headerExtra={statusTag(open)}
          footer={open.request ? <>
            <Button variant="danger" disabled={busy} onClick={() => setReject({ row: open, reason: '', other: '' })}>Reject</Button>
            <Button variant="ghost" disabled={busy} onClick={() => hold(open)}>{open.request.on_hold ? 'Remove hold' : 'Hold on Review'}</Button>
            <span className="ds-spacer" />
            <Button variant="success" loading={busy} onClick={() => approve(open)}>Approve Payout {inr(open.request.amount)}</Button>
          </> : <Button variant="ghost" href={`/finance/transactions?user_id=${encodeURIComponent(open.user_id)}`}>View transactions</Button>}>
          <div className="ds-stack">
            <Card>
              <div className="ds-row" style={{ justifyContent: 'space-between' }}>
                <Person name={open.name} sub={`${ROLE[open.role].label}${open.role === 'merch' && open.owner !== open.name ? ` · ${open.owner}` : ''}`} src={open.photo} size={48} />
                <Tag tone={ROLE[open.role].tone}>{open.rate}% platform fee</Tag>
              </div>
            </Card>
            <Card title="Earnings">
              <KV rows={[[ROLE[open.role].jobs, open.jobs], ['Gross earnings', inr(open.gross)], ['Platform fee', inr(open.fee)], ['Net earnings', inr(open.net)],
                ['Amount paid', inr(open.paid)], ['Balance', inr(open.balance)], ['Available to withdraw', <strong key="a">{inr(open.available)}</strong>]]} />
            </Card>
            {open.request && (
              <Card title="Payout request">
                <KV rows={[
                  ['Amount', <strong key="m">{inr(open.request.amount)}</strong>], ['Reference', open.request.reference_id || '—'], ['Requested', fmtDate(open.request.created_at, true)],
                  ['Send to', open.request.method === 'upi' ? 'UPI' : 'Bank transfer'],
                  ...(open.request.method === 'upi' ? [['UPI ID', open.request.account.upi_id || '—'] as [string, string]] : [
                    ['Account holder', open.request.account.account_holder_name || '—'], ['Account number', open.request.account.account_number || '—'],
                    ['IFSC', open.request.account.ifsc_code || '—'], ['Bank', open.request.account.bank_name || '—']] as [string, string][]),
                  ...(open.request.note ? [['Their note', open.request.note] as [string, string]] : []),
                  ...(open.request.on_hold ? [['On hold', open.request.hold_note || 'Yes'] as [string, string]] : []),
                ]} />
              </Card>
            )}
            {!open.request && (
              <Card title="Payout account">
                <KV rows={[['UPI ID', open.upi_id || '—'], ['Bank', open.bank ? `${open.bank.bank} ••••${open.bank.number.slice(-4)}` : '—'], ['IFSC', open.bank?.ifsc || '—']]} />
                <p className="ds-hint" style={{ margin: '10px 0 0' }}>Payouts start from a request in their app or panel.</p>
              </Card>
            )}
          </div>
        </Drawer>
      )}

      {reject && (
        <Modal title="Reject Request" subtitle={`${reject.row.name} · ${inr(reject.row.request?.amount)}`} icon="❌" onClose={() => setReject(null)}
          footer={<>
            <Button variant="ghost" onClick={() => setReject(null)}>Cancel</Button>
            <Button variant="danger" loading={busy} disabled={!reject.reason} onClick={doReject}>Reject</Button>
          </>}>
          <Field label="Reason for rejecting (they will see it)" required full>
            <div className="ds-radio-list" role="radiogroup">
              {REJECT_REASONS.map(r => (
                <label key={r} className={reject.reason === r ? 'is-on' : undefined}>
                  <input type="radio" name="reject-reason" checked={reject.reason === r} onChange={() => setReject({ ...reject, reason: r })} /> {r}
                </label>
              ))}
            </div>
          </Field>
          {reject.reason === 'Other' && (
            <Field label="Reason" htmlFor="rj-other" full>
              <Textarea id="rj-other" rows={3} value={reject.other} onChange={e => setReject({ ...reject, other: e.target.value })} placeholder="Write the reason…" />
            </Field>
          )}
          <p className="ds-hint">The amount goes back to their balance and they can ask again.</p>
        </Modal>
      )}
    </AdminLayout>
  );
}
