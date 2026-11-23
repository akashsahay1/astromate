'use client';

import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  SectionHeader, MiniStats, Card, Toolbar, SearchBox, DataTable, Pager, Button, Tag, StatusTag, Drawer, Select, KV,
  toast, fmtDate, downloadCsv, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

type Note = { _id: string; type: string; title: string; body: string; user_id: string; delivery_status: string; created_at: string; is_read: boolean };
type ListRes = { data: { notifications: Note[]; pagination: { totalPages: number; totalCount: number } } };
type Status = '' | 'delivered' | 'pending' | 'failed';

// Values of NotificationType (src/lib/notifications.ts)
const TYPES = ['promotional', 'system_maintenance', 'chat_message', 'call_request', 'call_accepted', 'call_rejected', 'payment_success', 'payment_failed',
  'order_placed', 'order_shipped', 'order_delivered', 'astrologer_approved', 'astrologer_rejected', 'wallet_recharged', 'withdrawal_processed',
  'session_started', 'session_ended'];
const label = (t: string) => (t || 'general').replace(/_/g, ' ').toLowerCase().replace(/^\w/, c => c.toUpperCase());

export default function NotificationHistoryPage() {
  const [rows, setRows] = useState<Note[]>([]);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(50);
  const [meta, setMeta] = useState({ totalPages: 1, totalCount: 0 });
  const [search, setSearch] = useState('');
  const [type, setType] = useState('');
  const [status, setStatus] = useState<Status>('');
  const [counts, setCounts] = useState({ all: 0, delivered: 0, pending: 0, failed: 0 });
  const [view, setView] = useState<Note | null>(null);

  const params = useCallback((p: number, l: number) => qs({ page: p, limit: l, search: search.trim(), type, status }), [search, type, status]);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/notifications/admin/history?${params(p, l)}`);
      setRows(r.data.notifications || []);
      setMeta({ totalPages: r.data.pagination.totalPages || 1, totalCount: r.data.pagination.totalCount });
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [page, limit, params]);

  useEffect(() => {
    const count = async (s: string) => (await api<ListRes>(`/api/notifications/admin/history?${qs({ limit: 1, status: s })}`)).data.pagination.totalCount;
    Promise.all([count(''), count('delivered'), count('pending'), count('failed')])
      .then(([all, delivered, pending, failed]) => setCounts({ all, delivered, pending, failed })).catch(() => {});
  }, []);
  useEffect(() => { const t = setTimeout(() => { setPage(1); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, type, status]); // eslint-disable-line react-hooks/exhaustive-deps

  const go = (p: number) => { setPage(p); load(p); };

  const exportCsv = async () => {
    try {
      const r = await api<ListRes>(`/api/notifications/admin/history?${params(1, 1000)}`);
      downloadCsv(`notifications-${new Date().toISOString().slice(0, 10)}.csv`, ['Date', 'Type', 'Title', 'Message', 'User', 'Status', 'Read'],
        r.data.notifications.map(n => [fmtDate(n.created_at, true), n.type, n.title, n.body, n.user_id, n.delivery_status, n.is_read ? 'yes' : 'no']));
    } catch (e) { toast.err((e as Error).message); }
  };

  const columns: Column<Note>[] = [
    { key: 'date', header: 'Date', render: n => fmtDate(n.created_at, true) },
    { key: 'type', header: 'Type', render: n => <Tag tone={n.type === 'promotional' ? 'gold' : n.type === 'system_maintenance' ? 'warning' : 'indigo'}>{label(n.type)}</Tag> },
    { key: 'title', header: 'Title', render: n => <strong style={{ color: 'var(--am-ink)' }}>{n.title || '—'}</strong> },
    { key: 'body', header: 'Message', render: n => <span className="ds-muted">{n.body.length > 100 ? `${n.body.slice(0, 100)}…` : n.body}</span> },
    { key: 'status', header: 'Delivery', render: n => <StatusTag status={n.delivery_status} /> },
    { key: 'read', header: 'Read', render: n => <Tag tone={n.is_read ? 'success' : 'neutral'}>{n.is_read ? 'Read' : 'Unread'}</Tag> },
  ];

  return (
    <AdminLayout pageTitle="Notification History">
      <div className="ds-stack">
        <SectionHeader icon="🕘" title="Notification History" subtitle={`${meta.totalCount} shown with the current filters`}
          actions={<>
            <Button variant="ghost" icon="⬇" onClick={exportCsv}>Excel</Button>
            <Button variant="gold" icon="📣" href="/notifications/send">Send notification</Button>
          </>} />

        <MiniStats active={status || 'all'} onSelect={k => setStatus(k === 'all' ? '' : k as Status)} items={[
          { key: 'all', label: 'All', value: counts.all.toLocaleString('en-IN'), icon: '🔔' },
          { key: 'delivered', label: 'Delivered', value: counts.delivered.toLocaleString('en-IN'), icon: '✅' },
          { key: 'pending', label: 'Pending', value: counts.pending.toLocaleString('en-IN'), icon: '⏳' },
          { key: 'failed', label: 'Failed', value: counts.failed.toLocaleString('en-IN'), icon: '⛔' },
        ]} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search title or message" />
            <Select aria-label="Notification type" value={type} onChange={e => setType(e.target.value)} style={{ width: 'auto', minWidth: 180 }}>
              <option value="">All types</option>
              {TYPES.map(t => <option key={t} value={t}>{label(t)}</option>)}
            </Select>
          </Toolbar>
          <DataTable columns={columns} rows={rows} rowKey={n => String(n._id)} loading={loading} onRowClick={setView}
            empty={{ icon: '🔔', title: 'No notifications found', text: search || type || status ? 'Try a different search or filter.' : 'Sent notifications appear here.' }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.totalCount} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); load(1, n); }} />
        </Card>
      </div>

      {view && (
        <Drawer title={view.title || 'Notification'} subtitle={fmtDate(view.created_at, true)} onClose={() => setView(null)}
          headerExtra={<StatusTag status={view.delivery_status} />}>
          <div className="ds-stack">
            <Card title="Message"><p style={{ margin: 0, whiteSpace: 'pre-wrap', fontSize: 14, color: 'var(--am-ink-2)' }}>{view.body || '—'}</p></Card>
            <Card title="Details">
              <KV rows={[['Type', label(view.type)], ['Recipient', <span key="u" className="ds-mono">{view.user_id || '—'}</span>],
                ['Delivery', view.delivery_status || 'pending'], ['Read', view.is_read ? 'Yes' : 'No'], ['Sent', fmtDate(view.created_at, true)]]} />
            </Card>
          </div>
        </Drawer>
      )}
    </AdminLayout>
  );
}
