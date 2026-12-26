'use client';

import { useCallback, useEffect, useState } from 'react';
import { useParams, useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import { gstLines } from '@/lib/gst-text';
import { Card, Button, Tag, StatusTag, Person, KV, Empty, Spinner, DataTable, confirm, toast, fmtDate, type Column } from '@/components/ds';
import { api } from '@/lib/admin-api';
import { ago, fmtMinutes, ratingOf, type SessionKind, type SessionRow } from './_SessionsList';

type Party = { _id?: string; user_id?: string; full_name?: string; phone_number?: string; email_address?: string; wallet_balance?: number; profile_image?: string | null } | null;
type Detail = SessionRow & { gst_rate?: number; gst_amount?: number; gst_mode?: string; updated_at?: string; billing_updated_at?: string | null; end_reason?: string; last_message?: string | null; customer: Party; astrologer: Party };
type Txn = { _id: string; transaction_id?: string; transaction_type: string; amount: number; status?: string; description?: string; created_at?: string };
type Msg = { _id: string; sender_type?: string; type?: string; content?: string; image_url?: string | null; created_at?: string };

const TITLES: Record<SessionKind, string> = { call: 'Call Session', chat: 'Chat Session', video: 'Video Session' };
const rupees = (n?: number | null) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;

function PartyCard({ title, p, fallbackId }: { title: string; p: Party; fallbackId?: string }) {
  return (
    <Card title={title} actions={p?._id ? <Button variant="soft" size="sm" href={`/accounts/edit-user?id=${p._id}`}>Open profile</Button> : undefined}>
      {p?.full_name ? (
        <div className="ds-stack" style={{ gap: 14 }}>
          <Person name={p.full_name} sub={p.user_id} src={p.profile_image} size={48} />
          <KV rows={[['Phone', p.phone_number || '—'], ['Email', p.email_address || '—'], ['Wallet balance', p.wallet_balance !== undefined ? rupees(p.wallet_balance) : '—']]} />
        </div>
      ) : (
        <Empty icon="👤" title="Account not found" text={fallbackId ? `User ${fallbackId} no longer exists.` : 'No user is linked to this session.'} />
      )}
    </Card>
  );
}

export default function SessionDetail({ kind }: { kind: SessionKind }) {
  const params = useParams();
  const router = useRouter();
  const id = String(params?.id ?? '');
  const [s, setS] = useState<Detail | null>(null);
  const [txns, setTxns] = useState<Txn[]>([]);
  const [msgs, setMsgs] = useState<Msg[]>([]);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const r = await api<{ session: Detail; transactions: Txn[]; messages: Msg[] }>(`/api/sessions/${encodeURIComponent(id)}`);
      setS(r.session); setTxns(r.transactions || []); setMsgs(r.messages || []); setError('');
    } catch (e) { setError((e as Error).message); } finally { setLoading(false); }
  }, [id]);
  useEffect(() => { if (id) load(); }, [id, load]);

  const remove = async () => {
    if (!s) return;
    if (!await confirm({ title: 'Delete this session?', text: 'The session record is removed. Wallet transactions are not touched. This cannot be undone.', confirmLabel: 'Delete', danger: true })) return;
    setBusy(true);
    try {
      await api(`/api/sessions/${s._id}`, { method: 'DELETE' });
      toast.ok('Session deleted');
      router.push(`/sessions/${kind}`);
    } catch (e) { toast.err((e as Error).message); setBusy(false); }
  };

  const back = <Button variant="ghost" icon="←" href={`/sessions/${kind}`}>Back to {TITLES[kind].toLowerCase()}s</Button>;

  if (loading) return <AdminLayout pageTitle={`${TITLES[kind]} Details`}><Card><Spinner label="Loading session…" /></Card></AdminLayout>;
  if (error || !s) {
    return (
      <AdminLayout pageTitle={`${TITLES[kind]} Details`}>
        <Card><Empty icon="⚠️" title="Session not available" text={error || `The requested ${kind} session could not be found.`} action={back} /></Card>
      </AdminLayout>
    );
  }

  const rating = ratingOf(s);
  const txnCols: Column<Txn>[] = [
    { key: 'type', header: 'Entry', render: t => <Tag tone={t.transaction_type === 'debit' ? 'danger' : t.transaction_type === 'credit' ? 'success' : 'indigo'}>{t.transaction_type === 'debit' ? 'Customer paid' : t.transaction_type === 'credit' ? 'Astrologer earned' : 'Platform commission'}</Tag> },
    { key: 'amount', header: 'Amount', align: 'right', render: t => <strong>{rupees(t.amount)}</strong> },
    { key: 'status', header: 'Status', render: t => <StatusTag status={t.status} /> },
    { key: 'when', header: 'Date', render: t => fmtDate(t.created_at, true) },
  ];

  return (
    <AdminLayout pageTitle={`${TITLES[kind]} Details`}>
      <div className="ds-stack">
        <div className="ds-row">{back}</div>

        <Card title={<span className="ds-row" style={{ gap: 10 }}>{TITLES[kind]} <StatusTag status={s.status} /></span>}
          subtitle={`Session ${s.session_id || s._id}`}
          actions={<Button variant="danger" size="sm" loading={busy} onClick={remove}>Delete</Button>}>
          <div className="ds-grid-4">
            <KV stacked rows={[['Amount billed', <span key="a" style={{ fontSize: 22, color: 'var(--am-indigo)' }}>{rupees(s.total_amount)}</span>]]} />
            <KV stacked rows={[['Duration', fmtMinutes(s.duration_minutes)]]} />
            <KV stacked rows={[['Rate', s.rate_per_minute ? `₹${s.rate_per_minute}/min` : '—']]} />
            <KV stacked rows={[[kind === 'chat' ? 'Messages' : 'Type', kind === 'chat' ? msgs.length : (s.session_type || kind).replace(/_/g, ' ')]]} />
          </div>
        </Card>

        <div className="ds-grid-2">
          <PartyCard title="Customer" p={s.customer} fallbackId={s.customer?.user_id} />
          <PartyCard title="Astrologer" p={s.astrologer} fallbackId={s.astrologer?.user_id} />

          <Card title="Timing">
            <KV rows={[
              ['Created', fmtDate(s.created_at, true)],
              ['Started', s.start_time ? fmtDate(s.start_time, true) : 'Not started'],
              ['Ended', s.end_time ? fmtDate(s.end_time, true) : '—'],
              ['Duration', fmtMinutes(s.duration_minutes)],
              ...(s.end_reason ? [['End reason', s.end_reason.replace(/_/g, ' ')] as [string, string]] : []),
              ...(kind === 'chat' ? [['Last activity', ago(s.last_message_time)] as [string, string]] : []),
            ]} />
          </Card>

          <Card title="Billing">
            <KV rows={[
              ['Rate per minute', s.rate_per_minute ? `₹${s.rate_per_minute}` : '—'],
              ['Total amount', <span key="t" style={{ color: 'var(--am-success)' }}>{rupees(s.total_amount)}</span>],
              ...gstLines(s),
              ['Last billed', fmtDate(s.billing_updated_at, true)],
              ['Customer rating', rating ? <span key="r" style={{ color: '#F2B50B' }} aria-label={`${rating} of 5 stars`}>{'★'.repeat(rating)} <span className="ds-muted">({rating}/5)</span></span> : (s.status === 'completed' ? 'Not rated' : '—')],
            ]} />
          </Card>
        </div>

        <Card title="Wallet ledger" subtitle="Transactions recorded for this session" flush>
          <DataTable columns={txnCols} rows={txns} rowKey={t => t._id}
            empty={{ icon: '💳', title: 'No transactions', text: 'Nothing has been billed for this session yet.' }} />
        </Card>

        {kind === 'chat' && (
          <Card title="Transcript" subtitle={`${msgs.length} message${msgs.length === 1 ? '' : 's'}`}>
            {msgs.length === 0 ? <Empty icon="💬" title="No messages" text="No messages were exchanged in this chat." /> : (
              <div className="ds-stack" style={{ gap: 8, maxHeight: 560, overflowY: 'auto', padding: 4 }}>
                {msgs.map(msg => {
                  const astro = msg.sender_type === 'astrologer';
                  const who = astro ? s.astrologer?.full_name || 'Astrologer' : s.customer?.full_name || 'Customer';
                  return (
                    <div key={msg._id} style={{ alignSelf: astro ? 'flex-end' : 'flex-start', maxWidth: 'min(75%, 520px)' }}>
                      <div className="ds-muted" style={{ fontSize: 11.5, marginBottom: 2, textAlign: astro ? 'right' : 'left' }}>{who} · {fmtDate(msg.created_at, true)}</div>
                      <div style={{
                        padding: '8px 12px', borderRadius: 14, fontSize: 14, whiteSpace: 'pre-wrap', wordBreak: 'break-word',
                        background: astro ? 'var(--am-indigo)' : 'var(--am-indigo-soft)', color: astro ? '#fff' : 'var(--am-ink)',
                      }}>
                        {/* eslint-disable-next-line @next/next/no-img-element */}
                        {msg.image_url && <a href={msg.image_url} target="_blank" rel="noreferrer"><img src={msg.image_url} alt="Shared image" style={{ maxWidth: '100%', borderRadius: 10, display: 'block' }} /></a>}
                        {msg.content}
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </Card>
        )}
      </div>
    </AdminLayout>
  );
}
