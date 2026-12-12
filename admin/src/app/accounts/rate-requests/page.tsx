'use client';

// Rate change requests: approved astrologers can't edit their rates; they send a request from the app
// and the team approves (rates change at once) or rejects with a reason, one at a time or in bulk.
import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import { Button, Card, DataTable, Person, SectionHeader, Tabs, Toolbar, askReason, confirm, fmtDate, toast, type Column } from '@/components/ds';
import { api } from '@/lib/admin-api';

type Rates = { chat: number; call: number; video: number };
type Req = {
  id: string; astrologer_id: string; astrologer_name: string; current: Rates; requested: Rates; message: string;
  status: 'pending' | 'approved' | 'rejected' | 'withdrawn'; reject_reason: string | null; created_at: string; decided_at: string | null;
  experience_years: number; rating: number; sessions: number;
};
type Status = 'pending' | 'approved' | 'rejected';

const KEYS = [['chat', 'Chat'], ['call', 'Voice'], ['video', 'Video']] as const;

function Change({ from, to }: { from: number; to: number }) {
  const p = from ? Math.round(((to - from) / from) * 100) : 0;
  const big = p > 100;
  const note = to === from ? 'no change' : `${p > 0 ? '+' : '−'}${Math.abs(p)}%${big ? ' · large jump' : ''}`;
  const color = to === from ? 'var(--am-mute)' : big ? 'var(--am-danger)' : p > 0 ? 'var(--am-lavender-ink)' : 'var(--am-success)';
  return (
    <div style={{ whiteSpace: 'nowrap' }}>
      <span style={{ color: 'var(--am-mute)' }}>₹{from}</span> → <strong>₹{to}</strong>
      <div style={{ fontSize: 11.5, color, fontWeight: big ? 600 : 400 }}>{note}</div>
    </div>
  );
}

export default function RateRequestsPage() {
  const [status, setStatus] = useState<Status>('pending');
  const [rows, setRows] = useState<Req[]>([]);
  const [pending, setPending] = useState(0);
  const [loading, setLoading] = useState(true);
  const [selected, setSelected] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const d = await api<{ requests: Req[]; pending: number }>(`/api/admin/rate-requests?status=${status}`);
      setRows(d.requests);
      setPending(d.pending);
    } catch (e) {
      toast.err(e instanceof Error ? e.message : 'Could not load requests');
    } finally {
      setLoading(false);
      setSelected([]);
    }
  }, [status]);
  useEffect(() => { load(); }, [load]);

  async function decideOn(ids: string[], decision: 'approve' | 'reject') {
    const who = ids.length === 1 ? rows.find(r => r.id === ids[0])?.astrologer_name ?? 'this astrologer' : `${ids.length} astrologers`;
    let reason = '';
    if (decision === 'approve') {
      if (!(await confirm({ title: `Approve new rates for ${who}?`, text: 'Their rates change straight away and they get a notification.', confirmLabel: 'Approve' }))) return;
    } else {
      const r = await askReason({ title: `Reject request${ids.length > 1 ? 's' : ''} from ${who}?`, reasonLabel: ids.length > 1 ? 'Reason (sent to each astrologer)' : 'Reason (sent to the astrologer)', confirmLabel: 'Reject', danger: true });
      if (!r) return;
      reason = r;
    }
    setBusy(true);
    try {
      const d = await api<{ decided: number }>('/api/admin/rate-requests', { method: 'POST', body: { ids, decision, reason } });
      toast.ok(`${d.decided} request${d.decided === 1 ? '' : 's'} ${decision === 'approve' ? 'approved' : 'rejected'}`);
      load();
    } catch (e) {
      toast.err(e instanceof Error ? e.message : 'Could not save');
    } finally {
      setBusy(false);
    }
  }

  const columns: Column<Req>[] = [
    {
      key: 'who', header: 'Astrologer', render: r => (
        <Person name={r.astrologer_name} sub={`${r.experience_years} yrs · ${r.rating ? `${Number(r.rating).toFixed(1)}★` : 'New'} · ${r.sessions} sessions`} />
      ),
    },
    ...KEYS.map(([k, label]) => ({ key: k, header: `${label} /min`, render: (r: Req) => <Change from={r.current[k]} to={r.requested[k]} /> })),
    { key: 'message', header: 'Their message', width: '28%', render: r => <span style={{ lineHeight: 1.45 }}>{r.message}</span> },
    {
      key: 'when', header: status === 'pending' ? 'Sent' : 'Decided', render: r => (
        <span style={{ color: 'var(--am-mute)', whiteSpace: 'nowrap' }}>{fmtDate(status === 'pending' ? r.created_at : r.decided_at, true)}</span>
      ),
    },
    status === 'pending'
      ? {
          key: 'act', header: 'Action', align: 'right', render: r => (
            <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end' }}>
              <Button variant="ghost" size="sm" disabled={busy} onClick={() => decideOn([r.id], 'reject')}>Reject</Button>
              <Button variant="success" size="sm" disabled={busy} onClick={() => decideOn([r.id], 'approve')}>Approve</Button>
            </div>
          ),
        }
      : { key: 'reason', header: status === 'rejected' ? 'Reason' : '', render: r => <span style={{ color: 'var(--am-mute)' }}>{r.reject_reason ?? ''}</span> },
  ];

  return (
    <AdminLayout pageTitle="Rate requests">
      <div className="ds-stack">
        <SectionHeader icon="₹" title="Rate change requests"
          subtitle="Approved astrologers can't edit their rates. Approving applies the new rates at once; rejecting sends your reason." />
        <Card flush>
          <Toolbar>
            <Tabs value={status} onChange={v => setStatus(v)} tabs={[
              { value: 'pending', label: `Pending${pending ? ` · ${pending}` : ''}` },
              { value: 'approved', label: 'Approved' },
              { value: 'rejected', label: 'Rejected' },
            ]} />
          </Toolbar>
          {selected.length > 0 && (
            <div className="ds-toolbar" style={{ background: 'var(--am-ink)', color: '#fff' }}>
              <strong>{selected.length} request{selected.length === 1 ? '' : 's'} selected</strong>
              <span className="ds-spacer" />
              <Button variant="ghost" size="sm" onClick={() => setSelected([])} style={{ color: '#fff' }}>Clear</Button>
              <Button variant="danger" size="sm" loading={busy} onClick={() => decideOn(selected, 'reject')}>Reject selected</Button>
              <Button variant="success" size="sm" loading={busy} onClick={() => decideOn(selected, 'approve')}>Approve selected</Button>
            </div>
          )}
          <DataTable columns={columns} rows={rows} rowKey={r => r.id} loading={loading}
            selectable={status === 'pending'} selected={selected} onSelect={setSelected}
            empty={{ icon: '₹', title: status === 'pending' ? 'No pending requests' : `No ${status} requests`, text: status === 'pending' ? 'New requests from astrologers show up here and arrive by email.' : undefined }} />
        </Card>
      </div>
    </AdminLayout>
  );
}
