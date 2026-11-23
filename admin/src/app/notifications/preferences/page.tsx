'use client';

import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import { SectionHeader, Card, Toolbar, SearchBox, Pills, DataTable, Pager, Tag, Person, Toggle, toast, type Column } from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

const PREFS = [
  ['push_enabled', 'Push'], ['email_enabled', 'Email'], ['chat_notifications', 'Chat'], ['call_notifications', 'Calls'],
  ['payment_notifications', 'Payments'], ['order_notifications', 'Orders'], ['promotional_notifications', 'Promotional'], ['system_notifications', 'System'],
] as const;
type PrefKey = typeof PREFS[number][0];
type User = { _id: string; full_name: string; email_address: string; user_type: string; profile_image?: string; notification_preferences?: Partial<Record<PrefKey, boolean>> };
type ListRes = { data: User[]; pagination: { totalPages: number; totalCount: number } };
type Who = '' | 'customer' | 'astrologer';

export default function NotificationPreferencesPage() {
  const [rows, setRows] = useState<User[]>([]);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(20);
  const [meta, setMeta] = useState({ totalPages: 1, totalCount: 0 });
  const [search, setSearch] = useState('');
  const [who, setWho] = useState<Who>('');
  const [updating, setUpdating] = useState<string | null>(null);

  const load = useCallback(async (p = page, l = limit) => {
    setLoading(true);
    try {
      const r = await api<ListRes>(`/api/notifications/preferences?${qs({ scope: 'users', page: p, limit: l, type: who, search: search.trim() })}`);
      setRows(r.data);
      setMeta({ totalPages: r.pagination.totalPages || 1, totalCount: r.pagination.totalCount });
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [page, limit, who, search]);

  useEffect(() => { const t = setTimeout(() => { setPage(1); load(1); }, search ? 350 : 0); return () => clearTimeout(t); }, [search, who]); // eslint-disable-line react-hooks/exhaustive-deps

  const go = (p: number) => { setPage(p); load(p); };

  const update = async (u: User, key: PrefKey, value: boolean) => {
    setUpdating(u._id);
    try {
      await api('/api/notifications/preferences', { method: 'PUT', body: { user_id: u._id, preferences: { [key]: value } } });
      setRows(rs => rs.map(r => r._id === u._id ? { ...r, notification_preferences: { ...r.notification_preferences, [key]: value } } : r));
      toast.ok('Preference updated');
    } catch (e) { toast.err((e as Error).message); } finally { setUpdating(null); }
  };

  const columns: Column<User>[] = [
    { key: 'user', header: 'User', render: u => <Person name={u.full_name} sub={u.email_address} src={u.profile_image} /> },
    { key: 'type', header: 'Type', render: u => <Tag tone={u.user_type === 'customer' ? 'indigo' : 'gold'}>{u.user_type === 'customer' ? 'Customer' : 'Astrologer'}</Tag> },
    ...PREFS.map(([key, name]): Column<User> => ({
      key, header: name, align: 'center',
      render: u => (
        <Toggle checked={u.notification_preferences?.[key] ?? true} disabled={updating === u._id}
          onChange={v => update(u, key, v)} label={<span className="ds-sr">{name} notifications for {u.full_name}</span>} />
      ),
    })),
  ];

  return (
    <AdminLayout pageTitle="Notification Preferences">
      <div className="ds-stack">
        <SectionHeader icon="🔔" title="User Notification Preferences" subtitle={`${meta.totalCount} users · changes save instantly`} />
        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder="Search name or email" />
            <Pills value={who} onChange={setWho} options={[{ value: '', label: 'All users' }, { value: 'customer', label: 'Customers' }, { value: 'astrologer', label: 'Astrologers' }]} />
          </Toolbar>
          <DataTable columns={columns} rows={rows} rowKey={u => u._id} loading={loading}
            empty={{ icon: '🔔', title: 'No users found', text: search ? 'Try a different search.' : undefined }} />
          <Pager page={page} totalPages={meta.totalPages} total={meta.totalCount} pageSize={limit} onPage={go}
            onPageSize={n => { setLimit(n); setPage(1); load(1, n); }} />
        </Card>
      </div>
    </AdminLayout>
  );
}
