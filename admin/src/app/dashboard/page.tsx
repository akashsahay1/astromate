'use client';

import { useEffect, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, MiniStats, Card, DataTable, Button, Person, StatusTag, Tag, Empty, Spinner, inr, fmtDate, type Column,
} from '@/components/ds';
import { api, qs } from '@/lib/admin-api';
import { useMe } from '@/components/admin/use-me';
import { NAV_GROUPS } from '@/components/admin/nav';
import { MANAGER_MODULES, managerCanOpenPage } from '@/lib/manager-access';

type Stats = {
  totalCustomers: number; totalAstrologers: number; totalPandits: number; totalSessions: number; totalRevenue: number; todaySessions: number; todayRevenue: number;
  pendingApprovals: number; onlineAstrologers: number; newUsersToday: number; pendingOrders: number; sessionsByType: Record<string, number>;
  recentCustomers: Customer[];
};
type Customer = { _id: string; full_name: string; email_address: string; phone_number?: string; account_status: string; created_at: string };
type Session = {
  _id: string; session_id?: string; session_type: string; status: string; customer_name?: string; astrologer_name?: string;
  total_amount?: number; duration_minutes?: number; created_at?: string;
};
type Applicant = { _id: string; full_name: string; email_address: string; profile_image?: string; city?: string; profile_submitted_at?: string; created_at: string };

const n = (v?: number) => (v ?? 0).toLocaleString('en-IN');
const SESSION_ICON: Record<string, string> = { call: '📞', audio_call: '📞', chat: '💬', video: '🎥', video_call: '🎥' };

export default function DashboardPage() {
  const me = useMe();
  if (!me.userType) return <AdminLayout pageTitle="Dashboard"><Spinner /></AdminLayout>;
  return me.access ? <ManagerHome name={me.fullName} department={me.department} access={me.access} /> : <AdminHome />;
}

/** A manager's first screen: just the pages assigned to them (no company totals). */
function ManagerHome({ name, department, access }: { name?: string; department?: string; access: string[] }) {
  const hrefs = NAV_GROUPS.flatMap(g => g.items.flatMap(i => (i.children ? i.children.map(c => c.href) : [i.href!]))).filter(h => h !== '/dashboard');
  const cards = MANAGER_MODULES.filter(m => access.includes(m.id)).map(m => ({ ...m, href: hrefs.find(h => managerCanOpenPage([m.id], h))! }));
  return (
    <AdminLayout pageTitle="Dashboard">
      <div className="ds-stack">
        <Hero title={`Welcome back${name ? `, ${name.split(' ')[0]}` : ''} 👋`} subtitle={department ? `${department} manager` : 'Office manager'} />
        <SectionHeader icon="📂" title="Your pages" subtitle="An administrator chooses which pages you can open" />
        {cards.length === 0 ? (
          <Card><Empty icon="🔐" title="No pages assigned yet" text="Ask an administrator to give you access." /></Card>
        ) : (
          <div className="ds-grid-3">
            {cards.map(m => (
              <Link key={m.id} href={m.href} className="ds-module">
                <span className="ds-module-icon" aria-hidden>{m.icon}</span>
                <span><strong>{m.label}</strong><small>{m.desc}</small></span>
              </Link>
            ))}
          </div>
        )}
      </div>
    </AdminLayout>
  );
}

function AdminHome() {
  const router = useRouter();
  const [stats, setStats] = useState<Stats | null>(null);
  const [sessions, setSessions] = useState<Session[] | null>(null);
  const [applicants, setApplicants] = useState<Applicant[] | null>(null);
  const me = (useMe().fullName || '').split(' ')[0];
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    api<Stats>('/api/dashboard/stats').then(setStats).catch(() => setFailed(true));
    api<{ data: { sessions: Session[] } }>(`/api/sessions?${qs({ limit: 8 })}`).then(r => setSessions(r.data.sessions)).catch(() => setSessions([]));
    // astrologers, pandits and sellers share the approval queue: newest 5 across all
    Promise.all(['astrologer', 'pandit', 'merch'].map(type => api<{ data: { users: Applicant[] } }>(`/api/users?${qs({ type, verificationStatus: 'review', limit: 5 })}`)))
      .then(rs => setApplicants(rs.flatMap(r => r.data.users).sort((a, b) => (b.profile_submitted_at || b.created_at).localeCompare(a.profile_submitted_at || a.created_at)).slice(0, 5)))
      .catch(() => setApplicants([]));
  }, []);

  const s = stats;
  const v = (x: React.ReactNode) => (s ? x : failed ? '—' : '…');
  const t = s?.sessionsByType || {};
  const go = (href: string) => router.push(href);

  const customerCols: Column<Customer>[] = [
    { key: 'name', header: 'Customer', render: c => <Person name={c.full_name} sub={c.email_address || c.phone_number} /> },
    { key: 'phone', header: 'Phone', render: c => c.phone_number || '—' },
    { key: 'status', header: 'Status', render: c => <StatusTag status={c.account_status} /> },
    { key: 'joined', header: 'Joined', render: c => fmtDate(c.created_at) },
  ];
  const sessionCols: Column<Session>[] = [
    { key: 'type', header: 'Type', render: x => <span title={x.session_type}>{SESSION_ICON[x.session_type] ?? '•'} {x.session_type?.replace('_', ' ')}</span> },
    { key: 'who', header: 'Customer → Astrologer', render: x => <span>{x.customer_name || '—'} <span className="ds-muted">→</span> {x.astrologer_name || '—'}</span> },
    { key: 'amount', header: 'Amount', align: 'right', render: x => `₹${n(x.total_amount)}` },
    { key: 'status', header: 'Status', render: x => <StatusTag status={x.status} /> },
    { key: 'date', header: 'When', render: x => fmtDate(x.created_at, true) },
  ];
  const sessionHref = (x: Session) => `/sessions/${x.session_type === 'chat' ? 'chat' : x.session_type?.startsWith('video') ? 'video' : 'call'}`;

  return (
    <AdminLayout pageTitle="Dashboard">
      <div className="ds-stack">
        <Hero
          title={`Welcome back${me ? `, ${me}` : ''} 👋`}
          subtitle="Here's what's happening on Astromate today."
          stats={[
            { label: 'Revenue today', value: v(inr(s?.todayRevenue)), icon: '💰' },
            { label: 'Sessions today', value: v(n(s?.todaySessions)), icon: '🔮' },
            { label: 'New registrations today', value: v(n(s?.newUsersToday)), icon: '🆕' },
            { label: 'Astrologers online now', value: v(n(s?.onlineAstrologers)), icon: '🟢' },
          ]}
        />

        <SectionHeader icon="📊" title="Platform overview" subtitle="All-time totals · click a card to open it" />
        <MiniStats onSelect={go} items={[
          { key: '/accounts/astrologers', label: 'Total astrologers', value: v(n(s?.totalAstrologers)), icon: '♉', note: s ? `${n(s.onlineAstrologers)} online now · ${n(s.totalPandits)} pandits` : undefined },
          { key: '/accounts/customers', label: 'Total customers', value: v(n(s?.totalCustomers)), icon: '👥' },
          { key: '/accounts/astrologers', label: 'Awaiting approval', value: v(n(s?.pendingApprovals)), icon: '⏳', note: 'Astrologers, pandits & sellers' },
          { key: '/orders/pending', label: 'Open orders', value: v(n(s?.pendingOrders)), icon: '📦', note: 'Pending / confirmed' },
          { key: '/finance/transactions', label: 'Session revenue', value: v(inr(s?.totalRevenue)), icon: '💰' },
        ]} />

        <SectionHeader icon="🔮" title="Sessions" subtitle="Completed sessions by type" />
        <MiniStats onSelect={go} items={[
          { key: '/sessions/call', label: 'Completed sessions', value: v(n(s?.totalSessions)), icon: '✅' },
          { key: '/sessions/call', label: 'Voice calls', value: v(n((t.call || 0) + (t.audio_call || 0))), icon: '📞' },
          { key: '/sessions/chat', label: 'Chats', value: v(n(t.chat)), icon: '💬' },
          { key: '/sessions/video', label: 'Video calls', value: v(n((t.video || 0) + (t.video_call || 0))), icon: '🎥' },
        ]} />

        <div className="ds-row" style={{ alignItems: 'stretch', gap: 20 }}>
          <div style={{ flex: '2 1 480px', minWidth: 0 }}>
            <Card flush title="Recent sessions" actions={<Button variant="ghost" size="sm" href="/sessions/call">See all →</Button>}>
              <DataTable columns={sessionCols} rows={sessions || []} rowKey={x => x._id} loading={!sessions} onRowClick={x => go(sessionHref(x))}
                empty={{ icon: '🔮', title: 'No sessions yet', text: 'Calls, chats and video sessions appear here.' }} />
            </Card>
          </div>
          <div style={{ flex: '1 1 300px', minWidth: 0 }}>
            <Card title="Pending approvals" subtitle={s ? `${n(s.pendingApprovals)} astrologer, pandit & seller applications` : undefined}
              actions={<Button variant="gold" size="sm" href="/accounts/astrologers">Review</Button>}>
              {!applicants ? <Spinner /> : applicants.length === 0 ? (
                <Empty icon="✅" title="All caught up" text="No astrologer, pandit or seller applications are waiting." />
              ) : (
                <div className="ds-stack" style={{ gap: 12 }}>
                  {applicants.map(a => (
                    <div key={a._id} className="ds-row" style={{ justifyContent: 'space-between', flexWrap: 'nowrap' }}>
                      <Person name={a.full_name} sub={a.city || a.email_address} src={a.profile_image} />
                      <Tag tone="warning">{fmtDate(a.profile_submitted_at || a.created_at)}</Tag>
                    </div>
                  ))}
                </div>
              )}
            </Card>
          </div>
        </div>

        <Card flush title="Recent customers" actions={<Button variant="ghost" size="sm" href="/accounts/customers">See all →</Button>}>
          <DataTable columns={customerCols} rows={s?.recentCustomers || []} rowKey={c => c._id} loading={!s && !failed}
            empty={{ icon: '👥', title: 'No customers yet' }} />
        </Card>
      </div>
    </AdminLayout>
  );
}
