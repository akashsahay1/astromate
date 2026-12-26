'use client';

// Shared list + detail drawer for /orders/pending, /orders/complete and /orders/history.
import { useCallback, useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, MiniStats, Card, Toolbar, SearchBox, Tabs, DataTable, Pager, Button, StatusTag, Person, Tag,
  Drawer, Modal, Field, Select, Input, Textarea, KV, confirm, toast, fmtDate, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

export type OrderType = 'pending' | 'complete' | 'history';

type OrderItem = { product_id: string; product_name?: string; quantity: number; price_at_time?: number; price?: number; total_price?: number; product_image?: string | null;
  seller_id?: string | null; seller_name?: string; fulfilment_status?: string; tracking_number?: string | null; courier?: string | null };
type Address = { full_name?: string; phone_number?: string; address_line_1?: string; address_line_2?: string; city?: string; state?: string; postal_code?: string; country?: string };
export type Order = {
  _id: string; order_number: string; items: OrderItem[]; total_amount: number; subtotal?: number; shipping_cost?: number; tax_amount?: number; gst_rate?: number; gst_mode?: string;
  status: string; payment_status: string; payment_method?: string; shipping_address?: Address; tracking_number?: string; notes?: string;
  razorpay_order_id?: string; payment_id?: string; refund_id?: string; refund_amount?: number; refund_status?: string; refunded_at?: string; refund_notes?: string;
  cancelled_at?: string; cancellation_reason?: string; created_at: string; updated_at?: string; shipped_at?: string; delivered_at?: string;
  user_info?: { name?: string; email?: string | null; phone?: string | null } | null;
};
type ListRes = { data: { orders: Order[]; total: number; page: number; totalPages: number } };
type Filters = { from_date: string; to_date: string; amount_min: string; amount_max: string; customer: string };

const STATUSES = ['pending', 'confirmed', 'processing', 'shipped', 'delivered', 'cancelled'];
const PAYMENT_STATUSES = ['pending', 'paid', 'failed', 'refunded'];
const cap = (s: string) => s.replace(/_/g, ' ').replace(/^\w/, c => c.toUpperCase());
const day = (d: Date) => d.toISOString().slice(0, 10);
// Pending + complete open on the last 30 days (as before); history has no dates so the API returns orders older than 30 days.
const defaults = (type: OrderType): Filters => ({
  from_date: type === 'history' ? '' : day(new Date(Date.now() - 30 * 864e5)), to_date: type === 'history' ? '' : day(new Date()),
  amount_min: '', amount_max: '', customer: '',
});
const rs = (n?: number | null) => `₹${Number(n ?? 0).toLocaleString('en-IN')}`;
const itemPrice = (i: OrderItem) => Number(i.price_at_time ?? i.price ?? 0);
const addressLines = (a?: Address) => a ? [a.full_name, a.phone_number, a.address_line_1, a.address_line_2, [a.city, a.state, a.postal_code].filter(Boolean).join(', '), a.country || 'India'].filter(Boolean) as string[] : [];

const META: Record<OrderType, { title: string; subtitle: string; empty: string }> = {
  pending: { title: 'Pending Orders', subtitle: 'Orders whose payment is pending or failed — validate Razorpay payments and move them to complete.', empty: 'No pending or failed-payment orders in this range.' },
  complete: { title: 'Complete Orders', subtitle: 'Paid orders from the last 30 days — confirm, ship, deliver or refund.', empty: 'No paid orders in this range.' },
  history: { title: 'Order History', subtitle: 'Every order older than 30 days. Pick dates in Filters to look at a specific period.', empty: 'No orders older than 30 days yet.' },
};

function printOrder(o: Order) {
  const w = window.open('', '_blank', 'width=800,height=900');
  if (!w) return toast.err('Allow pop-ups to print the order');
  const esc = (v: unknown) => String(v ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c] as string));
  const rows = o.items.map(i => `<tr><td>${esc(i.product_name || 'Product')}</td><td>${i.quantity}</td><td>₹${itemPrice(i).toLocaleString('en-IN')}</td><td>₹${(itemPrice(i) * i.quantity).toLocaleString('en-IN')}</td></tr>`).join('');
  w.document.write(`<!doctype html><title>Order ${esc(o.order_number)}</title><style>body{font:14px system-ui,sans-serif;padding:32px;color:#111}table{width:100%;border-collapse:collapse;margin:16px 0}td,th{border-bottom:1px solid #ddd;padding:8px;text-align:left}h1{font-size:20px}.r{text-align:right}</style>
<h1>Astromate — Order ${esc(o.order_number)}</h1><p>${esc(new Date(o.created_at).toLocaleString('en-IN'))} · Status: ${esc(o.status)} · Payment: ${esc(o.payment_status)} (${esc(o.payment_method)})</p>
<p><b>Customer:</b> ${esc(o.user_info?.name || '')} ${esc(o.user_info?.email || '')} ${esc(o.user_info?.phone || '')}</p>
<p><b>Ship to:</b><br>${addressLines(o.shipping_address).map(esc).join('<br>')}</p>
<table><tr><th>Product</th><th>Qty</th><th>Price</th><th>Total</th></tr>${rows}</table>
<p class="r">Subtotal ₹${Number(o.subtotal ?? 0).toLocaleString('en-IN')}<br>Shipping ₹${Number(o.shipping_cost ?? 0).toLocaleString('en-IN')}<br>${o.gst_mode === 'exclusive' ? `GST (${o.gst_rate}%) ₹${Number(o.tax_amount ?? 0).toLocaleString('en-IN')}<br>` : ''}<b>Total ₹${o.total_amount.toLocaleString('en-IN')}</b>${o.gst_mode === 'wallet' ? '<br>GST paid at wallet recharge' : o.gst_mode ? '' : `<br>Includes GST (${Number(o.gst_rate ?? 18)}%) ₹${Number(o.tax_amount ?? 0).toLocaleString('en-IN')}`}</p>
${o.tracking_number ? `<p>Tracking: ${esc(o.tracking_number)}</p>` : ''}${o.notes ? `<p>Notes: ${esc(o.notes)}</p>` : ''}`);
  w.document.close();
  w.focus();
  w.print();
}

export default function OrdersList({ type }: { type: OrderType }) {
  const router = useRouter();
  const meta = META[type];
  const [rows, setRows] = useState<Order[]>([]);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(20);
  const [list, setList] = useState({ total: 0, totalPages: 1 });
  const [search, setSearch] = useState('');
  const [status, setStatus] = useState('all');
  const [filters, setFilters] = useState<Filters>(() => defaults(type));
  const [draft, setDraft] = useState<Filters>(filters);
  const [showFilters, setShowFilters] = useState(false);
  const [counts, setCounts] = useState<Record<string, number>>({});
  const [tabCounts, setTabCounts] = useState<Record<OrderType, number>>({ pending: 0, complete: 0, history: 0 });
  const [selected, setSelected] = useState<string[]>([]);
  const [bulkStatus, setBulkStatus] = useState<string | null>(null);
  const [view, setView] = useState<Order | null>(null);
  const [edit, setEdit] = useState<{ status: string; payment_status: string; tracking_number: string } | null>(null);
  const [refund, setRefund] = useState<{ amount: string; notes: string } | null>(null);
  const [validation, setValidation] = useState<{ ok: boolean; message: string } | null>(null);
  const [busy, setBusy] = useState('');

  const params = useCallback((extra: Record<string, string | number>) => qs({ type, search: search.trim(), ...filters, ...extra }), [type, search, filters]);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/admin/orders?${params({ page: p, limit: l, status: status === 'all' ? '' : status })}`);
      setRows(r.data.orders);
      setList({ total: r.data.total, totalPages: r.data.totalPages || 1 });
      setView(v => (v ? r.data.orders.find(o => o._id === v._id) ?? v : v));
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [page, limit, params, status]);

  // Real counts: one 1-row query per status (same filters), plus the three tab totals on their default ranges.
  const loadCounts = useCallback(async () => {
    const count = async (q: string) => (await api<ListRes>(`/api/admin/orders?${q}`)).data.total;
    try {
      const n = await Promise.all(['', ...STATUSES].map(s => count(params({ limit: 1, status: s }))));
      setCounts(Object.fromEntries(['all', ...STATUSES].map((s, i) => [s, n[i]])));
      const t = await Promise.all((['pending', 'complete', 'history'] as OrderType[]).map(k => count(qs({ type: k, limit: 1, ...defaults(k) }))));
      setTabCounts({ pending: t[0], complete: t[1], history: t[2] });
    } catch { /* hero keeps last numbers */ }
  }, [params]);

  useEffect(() => { const t = setTimeout(() => { setPage(1); setSelected([]); load(1); loadCounts(); }, search ? 400 : 0); return () => clearTimeout(t); }, [search, filters, status]); // eslint-disable-line react-hooks/exhaustive-deps

  const refresh = () => { load(); loadCounts(); };
  const go = (p: number) => { setPage(p); load(p); };
  const activeFilters = (Object.keys(filters) as (keyof Filters)[]).filter(k => filters[k] !== defaults(type)[k]).length;

  const update = async (o: Order, body: Record<string, string>, ok: string) => {
    setBusy('update');
    try {
      await api('/api/admin/orders', { method: 'PUT', body: { order_id: o._id, ...body } });
      toast.ok(ok); setEdit(null); refresh();
      return true;
    } catch (e) { toast.err((e as Error).message); return false; } finally { setBusy(''); }
  };

  const setOrderStatus = async (o: Order, s: string) => {
    if (!await confirm({ title: `Mark ${o.order_number} as ${cap(s)}?`, text: 'The customer and admin are emailed about the status change.', confirmLabel: `Mark ${cap(s)}`, danger: s === 'cancelled' })) return;
    update(o, { status: s }, `Order marked ${cap(s)}`);
  };

  const validatePayment = async (o: Order) => {
    setBusy('validate'); setValidation(null);
    try {
      const r = await api<{ message: string; data: { is_valid: boolean } }>('/api/admin/orders/validate-payment', { body: { order_id: o._id } });
      setValidation({ ok: r.data.is_valid, message: r.message });
      if (r.data.is_valid) refresh();
    } catch (e) { setValidation({ ok: false, message: (e as Error).message }); } finally { setBusy(''); }
  };

  const moveToComplete = async (o: Order) => {
    if (!await confirm({ title: `Move ${o.order_number} to complete?`, text: 'It is marked confirmed + paid and confirmation emails go to the admin and the customer.', confirmLabel: 'Move to complete' })) return;
    if (await update(o, { status: 'confirmed', payment_status: 'paid' }, 'Order moved to complete — confirmation emails sent')) { setView(null); setValidation(null); }
  };

  const remove = async (o: Order) => {
    if (!await confirm({ title: `Delete order ${o.order_number}?`, text: 'The order and its payment transaction record are removed. This cannot be undone.', confirmLabel: 'Delete', danger: true })) return;
    setBusy('delete');
    try {
      await api('/api/admin/orders', { method: 'DELETE', body: { order_id: o._id } });
      toast.ok('Order deleted'); setView(null); refresh();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };

  const doRefund = async () => {
    if (!view || !refund) return;
    const amount = parseFloat(refund.amount);
    if (!(amount > 0) || amount > view.total_amount) return toast.err(`Enter an amount between ₹0.01 and ₹${view.total_amount}`);
    const notes = refund.notes.trim() || 'Manual refund from admin panel';
    if (!await confirm({ title: `Refund ₹${amount} for ${view.order_number}?`, text: <>Razorpay payment {view.payment_id} is refunded.<br />Notes: {notes}</>, confirmLabel: 'Process refund', danger: true })) return;
    setBusy('refund');
    try {
      const r = await api<{ data: { refund_id: string; refund_amount: number; status: string } }>('/api/payments/razorpay/refund', { body: { orderId: view._id, refundAmount: amount, notes } });
      toast.ok(`Refund ${r.data.refund_id} · ₹${r.data.refund_amount} · ${r.data.status}`);
      setRefund(null); refresh();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };

  const applyBulk = async () => {
    if (!bulkStatus) return toast.err('Choose a status');
    setBusy('bulk');
    try {
      const r = await api<{ updated_count: number }>('/api/admin/orders/bulk-update', { body: { order_ids: selected, status: bulkStatus } });
      toast.ok(`${r.updated_count} orders marked ${cap(bulkStatus)}`);
      setBulkStatus(null); setSelected([]); refresh();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };

  // Server-side CSV of every order matching the current filters (opens in Excel).
  const exportCsv = async () => {
    setBusy('export');
    try {
      const res = await fetch(`/api/admin/orders/export?${params({ format: 'csv', status: status === 'all' ? '' : status })}`);
      if (!res.ok) throw new Error((await res.json().catch(() => null))?.message || 'Export failed');
      const url = URL.createObjectURL(await res.blob());
      Object.assign(document.createElement('a'), { href: url, download: `${type}-orders-${day(new Date())}.csv` }).click();
      URL.revokeObjectURL(url);
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };

  const columns: Column<Order>[] = [
    { key: 'no', header: 'Order', render: o => <div><strong className="ds-mono" style={{ color: 'var(--am-ink)' }}>{o.order_number}</strong>{o.payment_id && <div className="ds-muted ds-mono">Pay {o.payment_id}</div>}{o.tracking_number && <div className="ds-muted ds-mono">Track {o.tracking_number}</div>}</div> },
    { key: 'customer', header: 'Customer', render: o => <Person name={o.user_info?.name || o.shipping_address?.full_name || 'Unknown user'} sub={o.user_info?.email || o.user_info?.phone || o.shipping_address?.phone_number} /> },
    { key: 'items', header: 'Items', render: o => <span>{o.items.length} item{o.items.length === 1 ? '' : 's'}</span> },
    { key: 'amount', header: 'Amount', align: 'right', render: o => <strong>{rs(o.total_amount)}</strong> },
    { key: 'status', header: 'Status', render: o => <StatusTag status={o.status} /> },
    { key: 'pay', header: 'Payment', render: o => <StatusTag status={o.payment_status} /> },
    { key: 'date', header: 'Date', render: o => <div>{fmtDate(o.created_at)}<div className="ds-muted" style={{ fontSize: 12 }}>{new Date(o.created_at).toLocaleTimeString('en-IN', { hour: '2-digit', minute: '2-digit' })}</div></div> },
  ];

  const canRefund = (o: Order) => o.payment_status === 'paid' && !!o.payment_id;
  const canValidate = (o: Order) => o.payment_method === 'razorpay' && o.payment_status !== 'paid';

  return (
    <AdminLayout pageTitle={meta.title}>
      <div className="ds-stack">
        <Hero title="Orders" subtitle="Merchandise orders from the app and website." kicker="Merchandise orders"
          stats={[
            { label: 'Pending payment', value: tabCounts.pending, icon: '⏳', note: tabCounts.pending ? 'Last 30 days' : undefined, warn: !!tabCounts.pending },
            { label: 'Paid · last 30 days', value: tabCounts.complete, icon: '✅' },
            { label: 'Older than 30 days', value: tabCounts.history, icon: '🗄' },
          ]} />

        <Tabs value={type} onChange={t => router.push(`/orders/${t}`)} tabs={[
          { value: 'pending', label: `Pending (${tabCounts.pending})` },
          { value: 'complete', label: `Complete (${tabCounts.complete})` },
          { value: 'history', label: `History (${tabCounts.history})` },
        ]} />

        <SectionHeader icon="📦" title={meta.title} subtitle={meta.subtitle}
          actions={<Button variant="ghost" icon="⬇" loading={busy === 'export'} onClick={exportCsv}>Excel</Button>} />

        <MiniStats active={status} onSelect={setStatus} items={[
          { key: 'all', label: 'All', value: counts.all ?? '—', icon: '📦' },
          ...STATUSES.filter(s => type === 'pending' || s !== 'pending' || counts.pending).map(s => ({ key: s, label: cap(s), value: counts[s] ?? '—' })),
        ]} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search order number, name, phone or product" />
            <Button variant="ghost" icon="⚙" onClick={() => { setDraft(filters); setShowFilters(true); }}>Filters{activeFilters ? ` (${activeFilters})` : ''}</Button>
          </Toolbar>
          {selected.length > 0 && (
            <div className="ds-toolbar" style={{ background: 'var(--am-indigo-soft)', borderTop: '1px solid var(--am-line)' }}>
              <strong style={{ color: 'var(--am-indigo)' }}>{selected.length} selected</strong>
              <span className="ds-spacer" />
              <Button variant="soft" size="sm" onClick={() => setBulkStatus('')}>Update status</Button>
              <Button variant="ghost" size="sm" onClick={() => setSelected([])}>Clear</Button>
            </div>
          )}
          <DataTable columns={columns} rows={rows} rowKey={o => o._id} loading={loading} onRowClick={o => { setView(o); setValidation(null); }}
            selectable selected={selected} onSelect={setSelected}
            empty={{ icon: '📦', title: 'No orders found', text: search || activeFilters || status !== 'all' ? 'Try a different search or reset the filters.' : meta.empty }} />
          <Pager page={page} totalPages={list.totalPages} total={list.total} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); load(1, n); }} />
        </Card>
      </div>

      {view && (
        <Drawer title={view.order_number} subtitle={new Date(view.created_at).toLocaleString('en-IN')} width="wide" onClose={() => { setView(null); setValidation(null); }}
          headerExtra={<><StatusTag status={view.status} /><StatusTag status={view.payment_status} /></>}
          footer={<>
            {type === 'pending' && <Button variant="danger" loading={busy === 'delete'} onClick={() => remove(view)}>Delete</Button>}
            <span className="ds-spacer" />
            <Button variant="ghost" icon="🖨" onClick={() => printOrder(view)}>Print</Button>
            {canRefund(view) && <Button variant="ghost" icon="↩" onClick={() => setRefund({ amount: String(view.total_amount), notes: '' })}>Refund</Button>}
            <Button variant="soft" onClick={() => setEdit({ status: view.status, payment_status: view.payment_status, tracking_number: view.tracking_number || '' })}>Edit order</Button>
          </>}>
          <div className="ds-stack">
            {canValidate(view) && (
              <Card title="Razorpay payment" subtitle="Check whether the customer actually paid before moving the order.">
                <div className="ds-row">
                  <Button variant="soft" loading={busy === 'validate'} onClick={() => validatePayment(view)}>Validate payment</Button>
                  {validation?.ok && <Button variant="success" loading={busy === 'update'} onClick={() => moveToComplete(view)}>Move to complete</Button>}
                </div>
                {validation && <p role="status" style={{ margin: '12px 0 0' }}><Tag tone={validation.ok ? 'success' : 'warning'}>{validation.ok ? 'Paid' : 'Not paid'}</Tag> {validation.message}</p>}
              </Card>
            )}

            <Card title="Order status" subtitle="Each change emails the customer and the admin.">
              <div className="ds-row">
                {STATUSES.filter(s => s !== view.status && s !== 'pending').map(s => (
                  <Button key={s} size="sm" variant={s === 'cancelled' ? 'danger' : 'ghost'} loading={busy === 'update'} onClick={() => setOrderStatus(view, s)}>{cap(s)}</Button>
                ))}
              </div>
            </Card>

            <div className="ds-grid-2">
              <Card title="Customer">
                <Person name={view.user_info?.name || 'Unknown user'} sub={[view.user_info?.email, view.user_info?.phone].filter(Boolean).join(' · ') || undefined} size={44} />
              </Card>
              <Card title="Shipping address">
                <div style={{ fontSize: 13.5, lineHeight: 1.6, color: 'var(--am-ink-2)' }}>{addressLines(view.shipping_address).map((l, i) => <div key={i}>{l}</div>)}</div>
              </Card>
            </div>

            <Card title={`Items (${view.items.length})`} flush>
              <DataTable rowKey={i => `${i.product_id}-${view.items.indexOf(i)}`} rows={view.items} columns={[
                { key: 'p', header: 'Product', render: i => (
                  <span className="ds-row" style={{ flexWrap: 'nowrap' }}>
                    {/* eslint-disable-next-line @next/next/no-img-element -- media can live on any host */}
                    {i.product_image ? <img src={i.product_image} alt="" width={40} height={40} style={{ objectFit: 'cover', borderRadius: 8 }} /> : <span aria-hidden style={{ fontSize: 24 }}>🪔</span>}
                    {i.product_name || 'Unknown product'}
                  </span>) },
                { key: 's', header: 'Seller', render: i => (i.seller_id
                  ? <div><div>{i.seller_name || i.seller_id}</div>
                    <div className="ds-row" style={{ gap: 6, marginTop: 4 }}><StatusTag status={i.fulfilment_status || 'pending'} />
                      {i.tracking_number && <span className="ds-muted ds-mono" style={{ fontSize: 12 }}>{[i.courier, i.tracking_number].filter(Boolean).join(' · ')}</span>}</div></div>
                  : <Tag tone="neutral">Platform</Tag>) },
                { key: 'q', header: 'Qty', align: 'center', render: i => i.quantity },
                { key: 'pr', header: 'Price', align: 'right', render: i => rs(itemPrice(i)) },
                { key: 't', header: 'Total', align: 'right', render: i => rs(itemPrice(i) * i.quantity) },
              ]} />
            </Card>

            <div className="ds-grid-2">
              <Card title="Payment">
                <KV rows={[
                  ['Subtotal', rs(view.subtotal)],
                  ['Shipping', rs(view.shipping_cost)],
                  ...(view.gst_mode === 'exclusive' ? [[`GST (${view.gst_rate}%)`, rs(view.tax_amount)] as [string, string]] : []),
                  ['Total', <span key="t" style={{ color: 'var(--am-indigo)' }}>₹{view.total_amount.toLocaleString('en-IN')}</span>],
                  ...(view.gst_mode === 'wallet' ? [['GST', 'Paid at wallet recharge'] as [string, string]]
                    : view.gst_mode ? [] : [[`Includes GST (${view.gst_rate ?? 18}%)`, rs(view.tax_amount)] as [string, string]]),
                  ['Method', view.payment_method ? cap(view.payment_method) : '—'],
                  ['Razorpay order', view.razorpay_order_id || '—'],
                  ['Payment ID', view.payment_id || '—'],
                  ['Tracking', view.tracking_number || '—'],
                  ['Shipped', fmtDate(view.shipped_at, true)],
                  ['Delivered', fmtDate(view.delivered_at, true)],
                ]} />
              </Card>
              <Card title="Refund">
                {view.payment_status === 'refunded' || view.refund_id ? (
                  <KV rows={[
                    ['Refund ID', view.refund_id || '—'], ['Amount', view.refund_amount != null ? rs(view.refund_amount) : '—'], ['Original amount', rs(view.total_amount)],
                    ['Status', view.refund_status || '—'], ['Refunded at', fmtDate(view.refunded_at, true)], ['Notes', view.refund_notes || '—'],
                  ]} />
                ) : <p className="ds-muted" style={{ margin: 0 }}>Not refunded.</p>}
              </Card>
            </div>

            {view.status === 'cancelled' && view.cancellation_reason && (
              <Card title="Cancellation"><KV rows={[['Cancelled at', fmtDate(view.cancelled_at, true)], ['Reason', view.cancellation_reason]]} /></Card>
            )}
            {view.notes && <Card title="Notes"><p style={{ margin: 0, whiteSpace: 'pre-wrap' }}>{view.notes}</p></Card>}
          </div>
        </Drawer>
      )}

      {view && edit && (
        <Modal title={`Edit ${view.order_number}`} subtitle={`${view.user_info?.name || 'Unknown user'} · ₹${view.total_amount.toLocaleString('en-IN')} · ${view.payment_method || ''}`} icon="✏️" onClose={() => setEdit(null)}
          footer={<><Button variant="ghost" onClick={() => setEdit(null)}>Cancel</Button>
            <Button loading={busy === 'update'} onClick={() => update(view, { status: edit.status, payment_status: edit.payment_status, ...(edit.tracking_number.trim() && { tracking_number: edit.tracking_number.trim() }) }, 'Order updated')}>Save changes</Button></>}>
          <div className="ds-form">
            <Field label="Order status" htmlFor="o-status">
              <Select id="o-status" value={edit.status} onChange={e => setEdit({ ...edit, status: e.target.value })}>{STATUSES.map(s => <option key={s} value={s}>{cap(s)}</option>)}</Select>
            </Field>
            <Field label="Payment status" htmlFor="o-pay">
              <Select id="o-pay" value={edit.payment_status} onChange={e => setEdit({ ...edit, payment_status: e.target.value })}>
                {[...new Set([edit.payment_status, ...PAYMENT_STATUSES])].map(s => <option key={s} value={s}>{cap(s)}</option>)}
              </Select>
            </Field>
            <Field label="Tracking number" htmlFor="o-track" full>
              <Input id="o-track" value={edit.tracking_number} placeholder="Optional" onChange={e => setEdit({ ...edit, tracking_number: e.target.value })} />
            </Field>
          </div>
        </Modal>
      )}

      {view && refund && (
        <Modal title={`Refund ${view.order_number}`} subtitle={`Maximum refundable ₹${view.total_amount.toLocaleString('en-IN')}`} icon="↩" onClose={() => setRefund(null)}
          footer={<><Button variant="ghost" onClick={() => setRefund(null)}>Cancel</Button><Button variant="danger" loading={busy === 'refund'} onClick={doRefund}>Continue</Button></>}>
          <div className="ds-form">
            <Field label="Refund amount (₹)" htmlFor="r-amt" required full>
              <Input id="r-amt" type="number" min="0.01" max={view.total_amount} step="0.01" value={refund.amount} onChange={e => setRefund({ ...refund, amount: e.target.value })} />
            </Field>
            <Field label="Reason / notes" htmlFor="r-notes" full>
              <Textarea id="r-notes" value={refund.notes} placeholder="Manual refund from admin panel…" onChange={e => setRefund({ ...refund, notes: e.target.value })} />
            </Field>
          </div>
        </Modal>
      )}

      {bulkStatus !== null && (
        <Modal title={`Update ${selected.length} orders`} icon="✏️" onClose={() => setBulkStatus(null)}
          footer={<><Button variant="ghost" onClick={() => setBulkStatus(null)}>Cancel</Button><Button loading={busy === 'bulk'} disabled={!bulkStatus} onClick={applyBulk}>Update status</Button></>}>
          <Field label="New status" htmlFor="b-status">
            <Select id="b-status" value={bulkStatus} onChange={e => setBulkStatus(e.target.value)}>
              <option value="">Choose…</option>{STATUSES.filter(s => s !== 'pending').map(s => <option key={s} value={s}>{cap(s)}</option>)}
            </Select>
          </Field>
        </Modal>
      )}

      {showFilters && (
        <Modal title={`Filter ${meta.title.toLowerCase()}`} icon="⚙" onClose={() => setShowFilters(false)}
          footer={<>
            <Button variant="ghost" onClick={() => { setSearch(''); setStatus('all'); setFilters(defaults(type)); setShowFilters(false); }}>Reset all</Button>
            <Button onClick={() => { setFilters(draft); setShowFilters(false); }}>Apply filters</Button>
          </>}>
          <div className="ds-form">
            <Field label="From date" htmlFor="f-from"><Input id="f-from" type="date" value={draft.from_date} onChange={e => setDraft({ ...draft, from_date: e.target.value })} /></Field>
            <Field label="To date" htmlFor="f-to"><Input id="f-to" type="date" value={draft.to_date} onChange={e => setDraft({ ...draft, to_date: e.target.value })} /></Field>
            <Field label="Customer" htmlFor="f-cust" full><Input id="f-cust" value={draft.customer} placeholder="Name, email or phone" onChange={e => setDraft({ ...draft, customer: e.target.value })} /></Field>
            <Field label="Min amount (₹)" htmlFor="f-min"><Input id="f-min" type="number" min="0" value={draft.amount_min} placeholder="0" onChange={e => setDraft({ ...draft, amount_min: e.target.value })} /></Field>
            <Field label="Max amount (₹)" htmlFor="f-max"><Input id="f-max" type="number" min="0" value={draft.amount_max} placeholder="No limit" onChange={e => setDraft({ ...draft, amount_max: e.target.value })} /></Field>
          </div>
          <p className="ds-hint" style={{ marginTop: 12 }}>
            {type === 'history' ? 'Without dates this shows orders older than 30 days.' : 'Opens on the last 30 days — widen the dates to see older orders.'}
          </p>
        </Modal>
      )}
    </AdminLayout>
  );
}
