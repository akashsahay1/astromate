'use client';

// Full-screen astrologer / pandit profile, laid out like Arvind's design: top bar, Overview / Payouts /
// Sessions / Login tabs, then profile + contact (left), KPIs + tab content (middle), earnings + bank + personal (right).
import { useEffect, useState } from 'react';
import { Avatar, Button, Card, DataTable, KV, StatusTag, Tabs, Tag, fmtDate, inr, type Column } from '@/components/ds';
import { api } from '@/lib/admin-api';
import { PanditDetails } from '../pandits/_registration';

type Work = { kind: string; ref: string; title: string; customer: string; where: string; at: string; amount: number; earned?: number | null; minutes?: number | null; status: string };
type Payout = { id: string; amount: number; status: string; method?: string; note?: string; at: string; done?: string | null };
type Login = { at: string; ok: boolean; ip?: string; device?: string; method?: string };
type Profile = { kpis: { jobs: number; earned: number; paid: number; balance: number; requested: number }; work: Work[]; payouts: Payout[]; logins: Login[]; lastLogin?: string | null };
type Tab = 'overview' | 'payouts' | 'sessions' | 'login';

const list = (v: unknown) => (Array.isArray(v) ? v.map(String) : String(v || '').split(',')).map(s => s.trim()).filter(Boolean);
const str = (v: unknown) => (v === undefined || v === null || v === '' ? '—' : String(v));
const mask = (v: unknown) => { const s = String(v || ''); return s.length > 4 ? '•••• ' + s.slice(-4) : str(s); };

export default function ExpertProfile({ user, role, missing, deciding, onClose, onEdit, onDecide, onDelete, onToggleActive }: {
  user: Record<string, unknown>; role: 'astrologer' | 'pandit'; missing: string[]; deciding: boolean;
  onClose: () => void; onEdit: () => void; onDecide: (d: 'approve' | 'reject') => void; onDelete: () => void; onToggleActive: () => void;
}) {
  const isPandit = role === 'pandit';
  const [tab, setTab] = useState<Tab>('overview');
  const [p, setP] = useState<Profile | null>(null);
  const id = String(user._id);
  useEffect(() => { api<Profile>(`/api/admin/experts/${id}/profile`).then(setP).catch(() => setP(null)); }, [id]);
  useEffect(() => {
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && onClose();
    window.addEventListener('keydown', esc); return () => window.removeEventListener('keydown', esc);
  }, [onClose]);

  const name = String(user.full_name || '');
  const skills = list(user.skills);
  const verified = user.verification_status === 'verified';
  const active = user.account_status === 'active';
  const bank = (user.bank_details || {}) as Record<string, unknown>;
  const k = p?.kpis;
  const jobWord = isPandit ? 'Pujas' : 'Sessions';
  const done = (p?.work || []).filter(w => w.status === 'completed');

  const workCols: Column<Work>[] = [
    { key: 'at', header: 'Date', render: w => <span style={{ whiteSpace: 'nowrap' }}>{fmtDate(w.at)}</span> },
    { key: 'title', header: isPandit ? 'Puja/Service' : 'Type', render: w => <strong>{w.title || w.kind}</strong> },
    { key: 'customer', header: 'User', render: w => w.customer || '—' },
    ...(isPandit ? [{ key: 'where', header: 'Location', render: (w: Work) => <span className="ds-muted">{w.where || '—'}</span> }]
      : [{ key: 'min', header: 'Duration', render: (w: Work) => (w.minutes != null ? `${w.minutes} min` : '—') }]),
    { key: 'status', header: 'Status', render: w => <StatusTag status={w.status} /> },
    { key: 'amount', header: 'Amount', align: 'right', render: w => <strong>{inr(w.amount)}</strong> },
  ];
  const sessionCols: Column<Work>[] = [
    { key: 'title', header: 'Service', render: w => <strong>{w.title || w.kind}</strong> },
    { key: 'customer', header: 'User', render: w => w.customer || '—' },
    { key: 'at', header: 'Date', render: w => <span style={{ whiteSpace: 'nowrap' }}>{fmtDate(w.at, true)}</span> },
    { key: 'kind', header: 'Type', render: w => w.kind },
    { key: 'amount', header: 'Amount', render: w => <strong>{inr(w.amount)}</strong> },
    { key: 'status', header: 'Status', render: w => <StatusTag status={w.status} /> },
  ];
  const loginCols: Column<Login>[] = [
    { key: 'd', header: 'Date', render: l => fmtDate(l.at) },
    { key: 't', header: 'Time', render: l => new Date(l.at).toLocaleTimeString('en-IN', { hour: '2-digit', minute: '2-digit' }) },
    { key: 'dev', header: 'Device', render: l => l.device || '—' },
    { key: 'ip', header: 'IP Address', render: l => <span className="ds-mono">{l.ip || '—'}</span> },
    { key: 'how', header: 'Method', render: l => <span className="ds-muted">{l.method || '—'}</span> },
    { key: 's', header: 'Status', render: l => <Tag tone={l.ok ? 'success' : 'danger'}>{l.ok ? 'Success' : 'Wrong password'}</Tag> },
  ];
  const payCols: Column<Payout>[] = [
    { key: 'at', header: 'Requested', render: x => fmtDate(x.at) },
    { key: 'amount', header: 'Amount', render: x => <strong>{inr(x.amount)}</strong> },
    { key: 'm', header: 'To', render: x => (x.method === 'bank_transfer' ? 'Bank' : x.method === 'upi' ? 'UPI' : str(x.method)) },
    { key: 's', header: 'Status', render: x => (x.status === 'on_hold' ? <Tag tone="warning">On hold</Tag> : <StatusTag status={x.status} />) },
    { key: 'done', header: 'Settled', render: x => fmtDate(x.done) },
    { key: 'n', header: 'Note', render: x => <span className="ds-muted">{x.note || '—'}</span> },
  ];

  return (
    <div className="ds-full" role="dialog" aria-label={`${name} profile`}>
      <div className="ds-full-bar">
        <Button variant="ghost" size="sm" onClick={onClose} aria-label="Back">←</Button>
        <div style={{ flex: 1, minWidth: 180 }}>
          <h2>{name}</h2>
          <p>{str(user.display_id || user.user_id)} · {skills[0] || (isPandit ? 'Pandit' : 'Astrologer')}</p>
        </div>
        <StatusTag status={verified ? String(user.account_status) : String(user.verification_status)} />
        {!verified && <>
          <Button variant="ghost" size="sm" loading={deciding} onClick={() => onDecide('reject')}>Reject…</Button>
          <Button size="sm" loading={deciding} disabled={missing.length > 0} title={missing.length ? 'The application is incomplete' : undefined} onClick={() => onDecide('approve')}>Approve</Button>
        </>}
        <Button variant="soft" size="sm" onClick={onEdit}>✏️ Edit</Button>
        <Button variant="ghost" size="sm" onClick={onClose} aria-label="Close">✕</Button>
      </div>
      <div className="ds-full-tabs">
        <Tabs value={tab} onChange={setTab} tabs={[
          { value: 'overview', label: '📋 Overview' }, { value: 'payouts', label: '💰 Payouts' },
          { value: 'sessions', label: isPandit ? '📿 Sessions' : '📅 Sessions' }, { value: 'login', label: '🔐 Login' },
        ]} />
      </div>

      <div className="ds-full-grid">
        {/* Left: profile, contact, bio */}
        <div>
          <Card className="ds-profile-card">
            <div style={{ display: 'flex', justifyContent: 'center' }}><Avatar name={name} src={user.profile_image as string} size={90} status={user.is_online ? 'online' : 'offline'} /></div>
            <h3>{name}</h3>
            <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--am-indigo)' }}>{skills.slice(0, 2).join(', ') || '—'}</div>
            <div className="ds-muted" style={{ fontSize: 11, margin: '2px 0 8px' }}>ID: {str(user.display_id || user.user_id)}</div>
            <div className="ds-row" style={{ justifyContent: 'center', flexWrap: 'wrap', gap: 6, marginBottom: 14 }}>
              <Tag tone="gold">⭐ {Number(user.rating) > 0 ? Number(user.rating).toFixed(1) : 'No ratings'}</Tag>
              <Tag>{isPandit ? '📿' : '📅'} {k?.jobs ?? 0} {jobWord}</Tag>
            </div>
            <div className="ds-stack" style={{ gap: 8 }}>
              <Button block onClick={onEdit}>✏️ Edit Profile</Button>
              {verified && <Button block variant={active ? 'danger' : 'soft'} onClick={onToggleActive}>{active ? '🚫 Suspend' : '✅ Activate'}</Button>}
              <Button block variant="ghost" size="sm" onClick={onDelete}>Delete account…</Button>
            </div>
          </Card>
          <Card title="Contact Info">
            <KV stacked rows={[
              ['📞 Phone', str(user.phone_number)], ['✉️ Email', str(user.email_address)],
              ['📍 City', [user.city, user.state].filter(Boolean).join(', ') || '—'], ['🌐 Languages', list(user.languages).join(', ') || '—'],
              ['🕰 Experience', user.experience_years ? `${user.experience_years} years` : '—'],
              ...(!isPandit ? [['⚧️ Gender', str(user.gender)], ['🎂 Date of Birth', fmtDate(user.date_of_birth as string)]] as [string, string][] : []),
              ['Joined', fmtDate(user.created_at as string)],
            ]} />
          </Card>
          <Card title={isPandit ? '📜 Parichay' : '📜 About'}>
            <p style={{ margin: 0, fontSize: 12.5, lineHeight: 1.7, color: 'var(--am-ink-2)', whiteSpace: 'pre-wrap' }}>{str(user.bio)}</p>
          </Card>
        </div>

        {/* Middle: KPIs + tab */}
        <div>
          <div className="ds-kpis">
            {[
              { i: isPandit ? '📿' : '📅', v: (k?.jobs ?? 0).toLocaleString('en-IN'), l: `Total ${jobWord}`, s: 'All time, completed' },
              { i: '💰', v: inr(k?.earned), l: 'Total Earnings', s: 'After platform fee' },
              { i: '✅', v: inr(k?.paid), l: 'Paid Out', s: 'Disbursed' },
              { i: '⏳', v: inr(k?.balance), l: 'Pending', s: k?.requested ? `${inr(k.requested)} requested` : 'Awaiting payout' },
            ].map(x => <div key={x.l} className="ds-kpi"><i aria-hidden>{x.i}</i><strong>{x.v}</strong><span>{x.l}</span><small>{x.s}</small></div>)}
          </div>

          {tab === 'overview' && <>
            {!verified && (
              <Card title={missing.length ? 'Application incomplete' : 'Ready for review'}>
                {missing.length
                  ? <><p style={{ margin: '0 0 8px', fontSize: 13.5 }}>The applicant still has to add these in the app. You can reject with a note, but not approve yet:</p>
                      <div className="ds-row" style={{ flexWrap: 'wrap', gap: 6 }}>{missing.map(m => <Tag key={m} tone="danger">{m}</Tag>)}</div></>
                  : <p style={{ margin: 0, fontSize: 13.5 }}>Everything needed is filled in, including bank details and PAN card. Check the details, then approve or reject.</p>}
              </Card>
            )}
            <Card flush title={isPandit ? '🗓 Attendance Report' : '🗓 Recent Work'} subtitle={`${done.length} completed of the last ${p?.work.length ?? 0}`}>
              <DataTable columns={workCols} rows={(p?.work || []).slice(0, 15)} rowKey={w => w.ref} loading={!p}
                empty={{ icon: isPandit ? '📿' : '📅', title: `No ${jobWord.toLowerCase()} yet`, text: isPandit ? 'Pujas and jaaps assigned to this pandit show here.' : 'Consultations and plan bookings show here.' }} />
            </Card>
            {isPandit && <PanditDetails user={user} />}
          </>}
          {tab === 'sessions' && (
            <Card flush title={isPandit ? '📿 Session History' : '📅 Session History'}>
              <DataTable columns={sessionCols} rows={p?.work || []} rowKey={w => w.ref} loading={!p} empty={{ icon: '📅', title: 'No sessions yet' }} />
            </Card>
          )}
          {tab === 'payouts' && (
            <Card flush title="💰 Payout History" actions={<Button size="sm" variant="gold" href={`/finance/payouts?search=${encodeURIComponent(String(user.display_id || name))}`}>Open in Payouts</Button>}>
              <DataTable columns={payCols} rows={p?.payouts || []} rowKey={x => x.id || x.at} loading={!p}
                empty={{ icon: '💰', title: 'No payout requests yet', text: `They ask for a payout from their ${isPandit ? 'pandit' : 'astrologer'} panel; you approve it in Money → Payouts.` }} />
            </Card>
          )}
          {tab === 'login' && (
            <Card flush title="🔐 Login History" subtitle={p?.lastLogin ? `Last login ${fmtDate(p.lastLogin, true)}` : undefined}>
              <DataTable columns={loginCols} rows={p?.logins || []} rowKey={l => l.at + (l.ip || '')} loading={!p}
                empty={{ icon: '🔐', title: 'No sign-ins recorded yet', text: 'Sign-ins are recorded from 18 Dec 2026 onwards.' }} />
            </Card>
          )}
        </div>

        {/* Right: earnings, bank, personal */}
        <div>
          <div className="ds-earn-card">
            <small>Total earned</small>
            <strong>{inr(k?.earned)}</strong>
            <div className="ds-earn-row">
              <div><span>Total {jobWord}</span>{(k?.jobs ?? 0).toLocaleString('en-IN')}</div>
              <div><span>Avg/{isPandit ? 'Puja' : 'Session'}</span>{k?.jobs ? inr(k.earned / k.jobs) : '—'}</div>
            </div>
          </div>
          <Card title="🏦 Bank Details" actions={<Button size="sm" variant="ghost" onClick={onEdit}>Edit</Button>}>
            <KV rows={[
              ['Account Holder', str(bank.account_holder_name)], ['Account Number', mask(bank.account_number)],
              ['IFSC Code', <span key="i" className="ds-mono">{str(bank.ifsc_code)}</span>], ['Bank', str(bank.bank_name)],
              ['UPI ID', <span key="u" className="ds-mono">{str(user.upi_id)}</span>],
            ]} />
          </Card>
          <Card title="👤 Personal Details">
            <KV rows={[
              ['Full name', str(user.full_name)], ...(isPandit ? [['Username', user.username ? `@${user.username}` : '—']] as [string, string][] : []),
              ['PAN card', user.pan_card_id ? 'Uploaded' : 'Not uploaded'], ['Experience', user.experience_years ? `${user.experience_years} years` : '—'],
              ...(!isPandit ? [['Rates /min', `💬 ₹${user.chat_rate ?? 0} · 📞 ₹${user.call_rate ?? 0} · 🎥 ₹${user.video_rate ?? 0}`]] as [string, string][] : []),
              ['Platform fee', isPandit ? (user.platform_fee_pct != null ? `${user.platform_fee_pct}%` : 'Default') : `${(user.commission_percentage as { call?: number } | undefined)?.call ?? 'Default'}${(user.commission_percentage as { call?: number } | undefined)?.call != null ? '%' : ''}`],
            ]} />
          </Card>
        </div>
      </div>
    </div>
  );
}
