'use client';

import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import { gstLines } from '@/lib/gst-text';
import {
  Hero, SectionHeader, MiniStats, Card, Toolbar, SearchBox, Pills, DataTable, Pager, Button, Tag, StatusTag, Person,
  Drawer, Modal, Field, Input, Textarea, KV, Empty, Spinner, confirm, toast, fmtDate, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';
import type { Booking as BookingDoc, BookingStatus, BookingType } from '@/lib/bookings';

type Booking = Omit<BookingDoc, '_id' | 'scheduled_at' | 'assigned_at' | 'created_at' | 'updated_at' | 'status_history' | 'issue' | 'started_at' | 'late_at'> & {
  _id: string; scheduled_at: string; assigned_at?: string; created_at: string; updated_at: string; started_at?: string; late_at?: string;
  issue?: { reason: 'late' | 'no_show' | 'other'; message: string; at: string; status: 'open' | 'refunded' | 'dismissed'; resolved_by?: string };
  status_history?: { status: BookingStatus; at: string; by: string; by_name?: string; note?: string }[];
};
type Counts = Record<'all' | BookingStatus, number>;
type ListRes = { data: { bookings: Booking[]; counts: Counts; pagination: { total: number; totalPages: number } } };
type Assignee = { user_id: string; full_name: string; username?: string; display_id?: string; city?: string; is_online?: boolean };

// Mirrors the rules in src/lib/bookings.ts (the API enforces them; this only decides which buttons show).
const NEXT: Partial<Record<BookingStatus, { to: BookingStatus; label: string }>> = {
  assigned: { to: 'confirmed', label: 'Mark confirmed' },
  confirmed: { to: 'completed', label: 'Mark completed' },
};
const OPEN: BookingStatus[] = ['pending', 'assigned', 'confirmed'];
const TYPE: Record<BookingType, { label: string; icon: string }> = {
  puja: { label: 'Puja', icon: '🕉️' }, mantra: { label: 'Mantra jaap', icon: '🙏' }, consultation: { label: 'Consultation', icon: '🔮' },
};
const NO_COUNTS: Counts = { all: 0, pending: 0, assigned: 0, confirmed: 0, completed: 0, cancelled: 0 };
const rupees = (n?: number) => `₹${Number(n || 0).toLocaleString('en-IN')}`;
const role = (t?: BookingType) => (t === 'consultation' ? 'astrologer' : 'pandit');

export default function BookingsPage() {
  const [rows, setRows] = useState<Booking[]>([]);
  const [counts, setCounts] = useState<Counts>(NO_COUNTS);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(20);
  const [meta, setMeta] = useState({ total: 0, totalPages: 1 });
  const [status, setStatus] = useState<'all' | BookingStatus>('all');
  const [type, setType] = useState<'all' | BookingType>('all');
  const [search, setSearch] = useState('');
  const [from, setFrom] = useState('');
  const [to, setTo] = useState('');
  const [view, setView] = useState<Booking | null>(null);
  const [busy, setBusy] = useState(false);
  const [assign, setAssign] = useState<{ search: string; list: Assignee[] | null; pick: string } | null>(null);
  const [cancel, setCancel] = useState<string | null>(null);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/admin/bookings?${qs({
        page: p, limit: l, status: status === 'all' ? '' : status, booking_type: type === 'all' ? '' : type, search: search.trim(), from_date: from, to_date: to,
      })}`);
      setRows(r.data.bookings);
      setCounts(r.data.counts);
      setMeta({ total: r.data.pagination.total, totalPages: r.data.pagination.totalPages });
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [page, limit, status, type, search, from, to]);

  useEffect(() => { const t = setTimeout(() => { setPage(1); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [status, type, search, from, to]); // eslint-disable-line react-hooks/exhaustive-deps

  // Eligible pandits/astrologers for the open booking (debounced search)
  useEffect(() => {
    if (!assign || !view) return;
    const t = setTimeout(() => {
      api<{ data: Assignee[] }>(`/api/admin/bookings/${view.booking_id}?${qs({ assignees: 1, search: assign.search.trim() })}`)
        .then(r => setAssign(a => (a ? { ...a, list: r.data } : a)))
        .catch(e => { toast.err((e as Error).message); setAssign(a => (a ? { ...a, list: [] } : a)); });
    }, 300);
    return () => clearTimeout(t);
  }, [assign?.search, view?.booking_id, !!assign]); // eslint-disable-line react-hooks/exhaustive-deps

  const act = async (body: Record<string, unknown>, ok: string) => {
    if (!view) return false;
    setBusy(true);
    try {
      const r = await api<{ data: Booking }>(`/api/admin/bookings/${view.booking_id}`, { method: 'PATCH', body });
      setView(r.data); toast.ok(ok); load();
      return true;
    } catch (e) { toast.err((e as Error).message); return false; } finally { setBusy(false); }
  };

  const doAssign = async () => {
    const p = assign?.list?.find(a => a.user_id === assign.pick);
    if (!p || !view) return toast.err(`Choose a ${role(view?.booking_type)}`);
    if (view.assigned_to && view.assigned_to !== p.user_id
      && !await confirm({ title: `Reassign ${view.booking_id}?`, text: `${view.assigned_name} will be replaced by ${p.full_name}.`, confirmLabel: 'Reassign' })) return;
    if (await act({ action: 'assign', assignee_id: p.user_id }, `Assigned to ${p.full_name}`)) setAssign(null);
  };
  const doStatus = async (to: BookingStatus, label: string) => {
    if (!view || !await confirm({ title: `${label} for ${view.booking_id}?`, confirmLabel: label })) return;
    act({ action: 'status', status: to }, `Booking ${to}`);
  };
  const doCancel = async () => {
    if (!cancel?.trim()) return toast.err('Please give a reason');
    if (await act({ action: 'cancel', reason: cancel.trim() }, 'Booking cancelled')) setCancel(null);
  };

  const REPORT = { late: 'Running late', no_show: "Didn't come / didn't start", other: 'Other problem' } as const;
  const doNoShow = async () => {
    if (!view || !await confirm({ title: `Confirm the no-show on ${view.booking_id}?`, text: view.payment_status === 'paid' ? `The booking is cancelled and ${rupees(view.amount)} goes back to the customer's wallet.` : 'The booking is cancelled.', confirmLabel: 'Cancel & refund', danger: true })) return;
    act({ action: 'cancel', reason: `No-show confirmed after customer report (${REPORT[view.issue!.reason]})` }, 'Cancelled and refunded');
  };
  const doDismiss = async () => {
    if (!view || !await confirm({ title: 'Dismiss this report?', text: 'The booking stays as it is and the customer is told the team reviewed it.', confirmLabel: 'Dismiss' })) return;
    act({ action: 'dismiss_issue' }, 'Report dismissed');
  };

  const filtered = status !== 'all' || type !== 'all' || !!search || !!from || !!to;
  const columns: Column<Booking>[] = [
    { key: 'id', header: 'Booking', render: b => <span className="ds-mono">{b.booking_id}</span> },
    { key: 'customer', header: 'Customer', render: b => <Person name={b.customer_name} sub={b.customer_phone} size={32} /> },
    { key: 'service', header: 'Service', render: b => b.service_name },
    { key: 'type', header: 'Type', render: b => <Tag tone={b.booking_type === 'consultation' ? 'info' : 'indigo'}>{TYPE[b.booking_type]?.icon} {TYPE[b.booking_type]?.label ?? b.booking_type}</Tag> },
    { key: 'when', header: 'Scheduled', render: b => fmtDate(b.scheduled_at, true) },
    { key: 'amount', header: 'Amount', align: 'right', render: b => <span>{rupees(b.amount)}<br /><small className="ds-muted">{b.payment_status}</small></span> },
    { key: 'assigned', header: 'Assigned to', render: b => b.assigned_name || <span className="ds-muted">Unassigned</span> },
    { key: 'status', header: 'Status', render: b => <span><StatusTag status={b.status} />{b.issue?.status === 'open' ? <><br /><Tag tone="danger">Reported</Tag></> : b.late_at && !b.started_at && b.status === 'confirmed' ? <><br /><Tag tone="warning">Late</Tag></> : null}</span> },
  ];

  return (
    <AdminLayout pageTitle="Bookings">
      <div className="ds-stack">
        <Hero title="Bookings" subtitle="Puja, mantra jaap and consultation bookings from the app — assign a pandit or astrologer and track each one to completion."
        />

        <SectionHeader icon="📋" title="Booking Management" subtitle={`${meta.total} shown with the current filters`} />

        <MiniStats active={status} onSelect={k => setStatus(k as typeof status)} items={[
          { key: 'all', label: 'All', value: counts.all, icon: '📋' },
          { key: 'pending', label: 'Pending', value: counts.pending, icon: '⏳' },
          { key: 'assigned', label: 'Assigned', value: counts.assigned, icon: '👤' },
          { key: 'confirmed', label: 'Confirmed', value: counts.confirmed, icon: '📅' },
          { key: 'completed', label: 'Completed', value: counts.completed, icon: '✅' },
          { key: 'cancelled', label: 'Cancelled', value: counts.cancelled, icon: '❌' },
        ]} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search booking ID, customer, phone or service" />
            <Pills value={type} onChange={setType} options={[
              { value: 'all', label: 'All' }, { value: 'puja', label: '🕉️ Puja' }, { value: 'mantra', label: '🙏 Mantra' }, { value: 'consultation', label: '🔮 Consultation' },
            ]} />
            <span className="ds-spacer" />
            <label className="ds-row" style={{ gap: 6, fontSize: 13 }}>From
              <Input type="date" value={from} max={to || undefined} onChange={e => setFrom(e.target.value)} aria-label="Scheduled from" style={{ width: 150 }} />
            </label>
            <label className="ds-row" style={{ gap: 6, fontSize: 13 }}>To
              <Input type="date" value={to} min={from || undefined} onChange={e => setTo(e.target.value)} aria-label="Scheduled to" style={{ width: 150 }} />
            </label>
            {(from || to) && <Button variant="ghost" size="sm" onClick={() => { setFrom(''); setTo(''); }}>Clear dates</Button>}
          </Toolbar>
          <DataTable columns={columns} rows={rows} rowKey={b => b.booking_id} loading={loading} onRowClick={setView}
            empty={filtered
              ? { icon: '🔍', title: 'No bookings match', text: 'Try a different search, type, status or date range.' }
              : { icon: '🕉️', title: 'No bookings yet', text: 'Bookings appear here when customers book a puja, mantra jaap or consultation in the Astromate app. You will then assign each one to a pandit or astrologer.' }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.total} pageSize={limit}
            onPage={p => { setPage(p); load(p); }} onPageSize={n => { setLimit(n); setPage(1); load(1, n); }} />
        </Card>
      </div>

      {view && (
        <Drawer title={<span className="ds-mono" style={{ fontSize: 'inherit' }}>{view.booking_id}</span>} subtitle={view.service_name} onClose={() => { setView(null); setAssign(null); setCancel(null); }}
          headerExtra={<StatusTag status={view.status} />}
          footer={OPEN.includes(view.status) ? <>
            <Button variant="danger" disabled={busy} onClick={() => setCancel('')}>Cancel booking</Button>
            <span className="ds-spacer" />
            <Button variant="soft" disabled={busy} onClick={() => setAssign({ search: '', list: null, pick: view.assigned_to || '' })}>
              {view.assigned_to ? 'Reassign' : `Assign ${role(view.booking_type)}`}
            </Button>
            {NEXT[view.status] && <Button loading={busy} onClick={() => doStatus(NEXT[view.status]!.to, NEXT[view.status]!.label)}>{NEXT[view.status]!.label}</Button>}
          </> : undefined}>
          <div className="ds-stack">
            {view.issue && (
              <Card title={view.issue.status === 'open' ? '⚠️ Customer report' : 'Customer report'}>
                <KV rows={[['Problem', REPORT[view.issue.reason]], ['Message', view.issue.message || '—'], ['Reported', fmtDate(view.issue.at, true)],
                  ['Status', view.issue.status === 'open' ? 'Open' : view.issue.status === 'refunded' ? `No-show confirmed, refunded${view.issue.resolved_by ? ` by ${view.issue.resolved_by}` : ''}` : `Dismissed${view.issue.resolved_by ? ` by ${view.issue.resolved_by}` : ''}`]]} />
                {view.issue.status === 'open' && (
                  <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
                    <Button variant="danger" disabled={busy} onClick={doNoShow}>Confirm no-show · cancel &amp; refund</Button>
                    <Button variant="soft" disabled={busy} onClick={doDismiss}>Dismiss</Button>
                  </div>
                )}
              </Card>
            )}
            <Card title="Booking">
              <KV rows={[
                ['Type', `${TYPE[view.booking_type]?.icon ?? ''} ${TYPE[view.booking_type]?.label ?? view.booking_type}`],
                ['Service', view.service_name],
                ['Scheduled for', fmtDate(view.scheduled_at, true)],
                ['Amount', rupees(view.amount)],
                ...gstLines(view),
                ['Payment', <StatusTag key="p" status={view.payment_status} />],
                ['Booked on', fmtDate(view.created_at, true)],
                ...(view.started_at ? [['Started', fmtDate(view.started_at, true)] as [string, string]] : view.late_at ? [['Started', 'Not started (late)'] as [string, string]] : []),
                ...(view.cancel_reason ? [['Cancellation reason', view.cancel_reason] as [string, string]] : []),
              ]} />
            </Card>
            <Card title="Customer">
              <KV rows={[['Name', view.customer_name || '—'], ['Phone', view.customer_phone || '—'], ['User ID', <span key="u" className="ds-mono">{view.customer_id}</span>],
                ['Address', view.address || '—'], ...(view.location ? [['Location', view.location] as [string, string]] : []), ['Notes', view.notes || '—']]} />
            </Card>
            <Card title="Assigned to">
              {view.assigned_to
                ? <KV rows={[['Name', view.assigned_name], ['Role', view.assigned_type === 'astrologer' ? 'Astrologer' : 'Pandit'], ['User ID', <span key="a" className="ds-mono">{view.assigned_to}</span>], ['Assigned on', fmtDate(view.assigned_at, true)]]} />
                : <p className="ds-muted" style={{ margin: 0, fontSize: 13.5 }}>Not assigned yet. {view.booking_type === 'consultation' ? 'Consultations go to an astrologer.' : 'Puja and mantra jaap go to a pandit.'}</p>}
            </Card>
            <Card title="Status history">
              {view.status_history?.length ? (
                <ol style={{ listStyle: 'none', margin: 0, padding: 0, display: 'grid', gap: 12 }}>
                  {[...view.status_history].reverse().map((h, i) => (
                    <li key={i} style={{ display: 'flex', gap: 12, alignItems: 'flex-start' }}>
                      <StatusTag status={h.status} />
                      <div style={{ fontSize: 13 }}>
                        <div>{fmtDate(h.at, true)} · <span className="ds-muted">{h.by_name || h.by}</span></div>
                        {h.note && <div className="ds-muted">{h.note}</div>}
                      </div>
                    </li>
                  ))}
                </ol>
              ) : <p className="ds-muted" style={{ margin: 0 }}>No history recorded.</p>}
            </Card>
          </div>
        </Drawer>
      )}

      {view && assign && (
        <Modal title={`Assign ${view.booking_id}`} icon="👤" large onClose={() => setAssign(null)}
          subtitle={`Active, verified ${view.booking_type === 'consultation' ? 'astrologers' : 'pandits'} · ${view.service_name} on ${fmtDate(view.scheduled_at, true)}`}
          footer={<><Button variant="ghost" onClick={() => setAssign(null)}>Cancel</Button><Button loading={busy} disabled={!assign.pick} onClick={doAssign}>Assign</Button></>}>
          <div className="ds-stack" style={{ gap: 12 }}>
            <SearchBox value={assign.search} onChange={v => setAssign({ ...assign, search: v, list: null })} placeholder="Search name, username or ID" />
            {assign.list === null ? <Spinner /> : assign.list.length === 0 ? (
              <Empty icon="🕉️" title={`No eligible ${view.booking_type === 'consultation' ? 'astrologers' : 'pandits'}`}
                text={assign.search ? 'Try a different search.' : 'Only active, verified accounts can be assigned. Approve one from their profile first.'} />
            ) : (
              <div role="radiogroup" aria-label="Choose who to assign" style={{ display: 'grid', gap: 8, maxHeight: 360, overflowY: 'auto' }}>
                {assign.list.map(a => (
                  <label key={a.user_id} className="ds-card" style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '10px 14px', cursor: 'pointer', borderColor: assign.pick === a.user_id ? 'var(--am-indigo)' : undefined }}>
                    <input type="radio" name="assignee" value={a.user_id} checked={assign.pick === a.user_id} onChange={() => setAssign({ ...assign, pick: a.user_id })} />
                    <Person name={a.full_name} size={32} status={a.is_online ? 'online' : 'offline'}
                      sub={<>{a.display_id && <span className="ds-mono">{a.display_id}</span>}{a.username && <> · @{a.username}</>}{a.city && <> · {a.city}</>}</>} />
                    {view.assigned_to === a.user_id && <Tag tone="gold">Current</Tag>}
                  </label>
                ))}
              </div>
            )}
          </div>
        </Modal>
      )}

      {view && cancel !== null && (
        <Modal title={`Cancel ${view.booking_id}?`} icon="⚠️" onClose={() => setCancel(null)}
          footer={<><Button variant="ghost" onClick={() => setCancel(null)}>Keep booking</Button><Button variant="danger" loading={busy} onClick={doCancel}>Cancel booking</Button></>}>
          <Field label="Reason" required htmlFor="bk-cancel" hint={view.payment_status === 'paid' ? `This booking is paid. ${rupees(view.amount)} goes back to the customer's wallet automatically; don't refund it again.` : 'Saved in the status history.'}>
            <Textarea id="bk-cancel" autoFocus rows={3} value={cancel} maxLength={500} onChange={e => setCancel(e.target.value)} placeholder="e.g. Customer requested cancellation" />
          </Field>
        </Modal>
      )}
    </AdminLayout>
  );
}
