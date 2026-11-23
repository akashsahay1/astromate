'use client';

// App performance & error monitoring (data: /api/reports/summary, /api/reports/errors).
import { useCallback, useEffect, useState } from 'react';
import { BarChart, Bar, XAxis, YAxis, Tooltip, ResponsiveContainer, CartesianGrid } from 'recharts';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, MiniStats, Card, DataTable, Pager, Button, Tag, Drawer, KV, Empty, Spinner,
  toast, fmtDate, type Column, type Tone,
} from '@/components/ds';
import { api } from '@/lib/admin-api';

type Summary = {
  errors: {
    total_errors: number; unresolved_errors: number; critical_errors: number; errors_today: number;
    top_error_types: { error_type: string; count: number; percentage: number }[];
    error_trends: { date: string; count: number }[];
  };
  performance: { avg_response_time: number; error_rate: number; peak_users: number; current_active_users: number; app_crashes_today: number; api_calls_today: number };
  realtime: { total_customers: number; total_astrologers: number; online_customers: number; online_astrologers: number; active_sessions: number; active_calls: number };
  generated_at: string;
};
type AppError = {
  _id: string; user_id?: string; user_type?: string; error_type: string; error_message: string; severity: string;
  platform?: string; screen_name?: string; resolved: boolean; created_at: string; technical_details?: string; stack_trace?: string;
  user_agent?: string; app_version?: string; context?: string; resolved_by?: string; resolved_at?: string; resolution_notes?: string;
};
type ErrorsRes = { data: { errors: AppError[]; total: number; totalPages: number } };

const SEVERITY_TONE: Record<string, Tone> = { critical: 'danger', high: 'warning', medium: 'info', low: 'success' };
const TYPE_TONE: Record<string, Tone> = { network: 'warning', authentication: 'info', payment: 'danger', crash: 'danger', server: 'danger' };
const n = (v?: number) => (v ?? 0).toLocaleString('en-IN');
const PAGE = 20;
const ResolvedTag = ({ resolved }: { resolved: boolean }) => <Tag tone={resolved ? 'success' : 'warning'} dot>{resolved ? 'Resolved' : 'Pending'}</Tag>;

export default function ReportsPage() {
  const [data, setData] = useState<Summary | null>(null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [logs, setLogs] = useState<AppError[]>([]);
  const [logsLoading, setLogsLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [logMeta, setLogMeta] = useState({ total: 0, totalPages: 1 });
  const [view, setView] = useState<AppError | null>(null);
  const [resolving, setResolving] = useState<string | null>(null);

  const loadSummary = useCallback(async () => {
    setLoading(true);
    try { setData((await api<{ data: Summary }>('/api/reports/summary')).data); setError(''); }
    catch (e) { setError((e as Error).message); }
    finally { setLoading(false); }
  }, []);

  const loadLogs = useCallback(async (p: number) => {
    setLogsLoading(true);
    try {
      const r = await api<ErrorsRes>(`/api/reports/errors?page=${p}&limit=${PAGE}`);
      setLogs(r.data.errors);
      setLogMeta({ total: r.data.total, totalPages: r.data.totalPages || 1 });
    } catch (e) { toast.err((e as Error).message); }
    finally { setLogsLoading(false); }
  }, []);

  const refreshAll = useCallback(() => { loadSummary(); loadLogs(page); }, [loadSummary, loadLogs, page]);

  useEffect(() => { loadSummary(); }, [loadSummary]);
  useEffect(() => { loadLogs(page); }, [loadLogs, page]);
  // Auto-refresh every 30 seconds (as before).
  useEffect(() => { const t = setInterval(refreshAll, 30000); return () => clearInterval(t); }, [refreshAll]);

  const resolve = async (e: AppError) => {
    setResolving(e._id);
    try {
      await api('/api/reports/errors', { method: 'PATCH', body: { error_id: e._id, action: 'resolve', resolved_by: 'admin', notes: 'Resolved from admin panel' } });
      toast.ok('Error marked as resolved');
      if (view?._id === e._id) setView({ ...e, resolved: true });
      refreshAll();
    } catch (err) { toast.err((err as Error).message); }
    finally { setResolving(null); }
  };

  const r = data?.realtime;
  const p = data?.performance;
  const er = data?.errors;

  const columns: Column<AppError>[] = [
    { key: 'time', header: 'Time', render: e => <span style={{ whiteSpace: 'nowrap' }}>{fmtDate(e.created_at, true)}</span> },
    { key: 'type', header: 'Type', render: e => <Tag tone={TYPE_TONE[e.error_type] ?? 'neutral'}>{e.error_type}</Tag> },
    { key: 'sev', header: 'Severity', render: e => <Tag tone={SEVERITY_TONE[e.severity] ?? 'neutral'} dot>{e.severity}</Tag> },
    { key: 'msg', header: 'Message', render: e => <span title={e.error_message} style={{ display: 'block', maxWidth: 340, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{e.error_message}</span> },
    { key: 'where', header: 'Platform · Screen', render: e => <span className="ds-muted">{e.platform || 'web'} · {e.screen_name || '—'}</span> },
    { key: 'user', header: 'User', render: e => <span className="ds-muted" title={e.user_id}>{e.user_type || '—'}{e.user_id ? ` · ${e.user_id.slice(0, 8)}…` : ''}</span> },
    { key: 'status', header: 'Status', render: e => <ResolvedTag resolved={e.resolved} /> },
    { key: 'act', header: '', align: 'right', render: e => (e.resolved ? null : (
      <span onClick={ev => ev.stopPropagation()}>
        <Button variant="success" size="sm" loading={resolving === e._id} onClick={() => resolve(e)}>Resolve</Button>
      </span>
    )) },
  ];

  if (error && !data) {
    return (
      <AdminLayout pageTitle="Reports">
        <Card><Empty icon="⚠️" title="Could not load reports" text={error} action={<Button onClick={loadSummary}>Retry</Button>} /></Card>
      </AdminLayout>
    );
  }

  return (
    <AdminLayout pageTitle="Reports">
      <div className="ds-stack">
        <Hero
          title="App Performance & Error Reports"
          subtitle="Real-time monitoring of users, sessions, app performance and reported errors. Auto-refreshes every 30 seconds."
          kicker={data ? `Live · updated ${new Date(data.generated_at).toLocaleTimeString('en-IN')}` : 'Live · loading…'}
          stats={[
            { label: 'Total customers', value: r ? n(r.total_customers) : '—', icon: '👥', note: r ? `${n(r.online_customers)} online` : undefined },
            { label: 'Total astrologers', value: r ? n(r.total_astrologers) : '—', icon: '♉', note: r ? `${n(r.online_astrologers)} online` : undefined },
            { label: 'Active sessions', value: r ? n(r.active_sessions) : '—', icon: '💬' },
            { label: 'Active calls', value: r ? n(r.active_calls) : '—', icon: '📞' },
          ]}
        />

        <SectionHeader icon="📈" title="App health" subtitle="Performance metrics reported by the apps today and over the last 24 hours"
          actions={<Button variant="ghost" icon="↻" loading={loading} onClick={refreshAll}>Refresh all data</Button>} />

        <MiniStats items={[
          { label: 'API calls today', value: p ? n(p.api_calls_today) : '—', icon: '🔁' },
          { label: 'Active users now', value: p ? n(p.current_active_users) : '—', icon: '🟢' },
          { label: 'Peak users (24h)', value: p ? n(p.peak_users) : '—', icon: '📊' },
          { label: 'Avg response time', value: p ? `${p.avg_response_time} ms` : '—', icon: '⏱' },
          { label: 'Error rate', value: p ? `${p.error_rate}%` : '—', icon: '％' },
          { label: 'App crashes today', value: p ? n(p.app_crashes_today) : '—', icon: '💥' },
        ]} />

        <SectionHeader icon="🐞" title="Errors" subtitle="Errors reported by the mobile apps and website" />
        <MiniStats items={[
          { label: 'Total errors', value: er ? n(er.total_errors) : '—', icon: '⚠️' },
          { label: 'Unresolved', value: er ? n(er.unresolved_errors) : '—', icon: '⏳' },
          { label: 'Critical', value: er ? n(er.critical_errors) : '—', icon: '⛔' },
          { label: 'Errors today', value: er ? n(er.errors_today) : '—', icon: '📅' },
        ]} />

        <div className="ds-grid-2">
          <Card title="Error trend" subtitle="Errors per day, last 7 days">
            {!er ? <Spinner /> : er.error_trends.length === 0 ? <Empty icon="📉" title="No errors in the last 7 days" /> : (
              <div style={{ width: '100%', height: 240 }}>
                <ResponsiveContainer>
                  <BarChart data={er.error_trends.map(t => ({ ...t, label: fmtDate(t.date).slice(0, 6) }))} margin={{ top: 8, right: 8, left: -16, bottom: 0 }}>
                    <CartesianGrid vertical={false} stroke="#e7e6f3" />
                    <XAxis dataKey="label" tickLine={false} axisLine={false} fontSize={12} />
                    <YAxis allowDecimals={false} tickLine={false} axisLine={false} fontSize={12} />
                    <Tooltip cursor={{ fill: 'rgba(175,171,218,.25)' }} formatter={(v: number) => [v, 'Errors']} />
                    <Bar dataKey="count" fill="#312e81" radius={[6, 6, 0, 0]} maxBarSize={36} />
                  </BarChart>
                </ResponsiveContainer>
              </div>
            )}
          </Card>
          <Card title="Top error types" flush>
            <DataTable rows={er?.top_error_types ?? []} rowKey={t => t.error_type} loading={!er}
              empty={{ icon: '✅', title: 'No error data available' }}
              columns={[
                { key: 'type', header: 'Error type', render: t => <Tag tone={TYPE_TONE[t.error_type] ?? 'neutral'}>{t.error_type}</Tag> },
                { key: 'count', header: 'Count', align: 'right', render: t => n(t.count) },
                { key: 'pct', header: 'Share', render: t => (
                  <span className="ds-row" style={{ gap: 8, flexWrap: 'nowrap' }}>
                    <span style={{ flex: 1, minWidth: 60, height: 6, borderRadius: 3, background: 'var(--am-indigo-soft)' }} aria-hidden>
                      <span style={{ display: 'block', height: '100%', width: `${Math.min(100, t.percentage)}%`, borderRadius: 3, background: '#F2B50B' }} />
                    </span>
                    <span className="ds-mono">{t.percentage}%</span>
                  </span>
                ) },
              ]} />
          </Card>
        </div>

        <Card title="Error log" subtitle="Most recent first — click a row for full details" flush
          actions={<Button variant="ghost" size="sm" icon="↻" loading={logsLoading} onClick={() => loadLogs(page)}>Refresh logs</Button>}>
          <DataTable columns={columns} rows={logs} rowKey={e => e._id} loading={logsLoading} onRowClick={setView}
            empty={{ icon: '📭', title: 'No error logs found', text: 'Errors reported by the apps will appear here.' }} />
          <Pager page={page} totalPages={logMeta.totalPages} total={logMeta.total} onPage={setPage} />
        </Card>
      </div>

      {view && (
        <Drawer title="Error details" subtitle={fmtDate(view.created_at, true)} onClose={() => setView(null)}
          headerExtra={<ResolvedTag resolved={view.resolved} />}
          footer={view.resolved ? undefined : <><span className="ds-spacer" /><Button variant="success" loading={resolving === view._id} onClick={() => resolve(view)}>Mark as resolved</Button></>}>
          <div className="ds-stack">
            <Card>
              <div className="ds-row" style={{ marginBottom: 10 }}>
                <Tag tone={TYPE_TONE[view.error_type] ?? 'neutral'}>{view.error_type}</Tag>
                <Tag tone={SEVERITY_TONE[view.severity] ?? 'neutral'} dot>{view.severity}</Tag>
              </div>
              <p style={{ margin: 0, fontSize: 14.5, color: 'var(--am-ink)', whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>{view.error_message}</p>
            </Card>
            <Card title="Context">
              <KV rows={[
                ['Platform', view.platform || 'web'], ['Screen', view.screen_name || '—'], ['App version', view.app_version || '—'],
                ['User', view.user_id ? `${view.user_type || 'user'} · ${view.user_id}` : '—'], ['Context', view.context || '—'],
                ...(view.resolved ? [['Resolved', `${fmtDate(view.resolved_at, true)}${view.resolved_by ? ` by ${view.resolved_by}` : ''}`] as [string, string]] : []),
                ...(view.resolution_notes ? [['Notes', view.resolution_notes] as [string, string]] : []),
              ]} />
            </Card>
            {(view.technical_details || view.stack_trace || view.user_agent) && (
              <Card title="Technical details">
                {[view.technical_details, view.stack_trace, view.user_agent].filter(Boolean).map((t, i) => (
                  <pre key={i} className="ds-mono" style={{ margin: i ? '10px 0 0' : 0, fontSize: 12, whiteSpace: 'pre-wrap', wordBreak: 'break-word', background: 'var(--am-page)', padding: 10, borderRadius: 8, maxHeight: 280, overflow: 'auto' }}>{t}</pre>
                ))}
              </Card>
            )}
          </div>
        </Drawer>
      )}
    </AdminLayout>
  );
}
