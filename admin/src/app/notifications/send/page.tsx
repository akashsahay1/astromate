'use client';

import { useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import { SectionHeader, Card, Button, Field, Select, Input, Textarea, Tag, toast } from '@/components/ds';
import { api, qs } from '@/lib/admin-api';

type Audience = '' | 'customer' | 'astrologer' | 'all';
// Only these two types are accepted by POST /api/notifications for admin broadcasts (NotificationType enum).
const TYPES = [{ value: 'promotional', label: 'Promotional' }, { value: 'system_maintenance', label: 'System maintenance' }];
const EMPTY = { audience: '' as Audience, type: 'promotional', title: '', body: '' };
type SendRes = { data?: { total_targets: number; successful_deliveries: number; failed_deliveries: number } };

export default function SendNotificationPage() {
  const [form, setForm] = useState(EMPTY);
  const [sending, setSending] = useState(false);
  const [reach, setReach] = useState<{ customer: number; astrologer: number } | null>(null);

  // Active recipients per audience (the API sends to active accounts only)
  useEffect(() => {
    const count = async (type: string) =>
      (await api<{ data: { pagination: { totalCount: number } } }>(`/api/users?${qs({ type, accountStatus: 'active', limit: 1 })}`)).data.pagination.totalCount;
    Promise.all([count('customer'), count('astrologer')]).then(([customer, astrologer]) => setReach({ customer, astrologer })).catch(() => {});
  }, []);

  const recipients = !reach || !form.audience ? null
    : form.audience === 'all' ? reach.customer + reach.astrologer : reach[form.audience];

  const send = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!form.title.trim() || !form.body.trim()) return toast.err('Please fill in title and message');
    if (!form.audience) return toast.err('Please choose who should receive it');
    setSending(true);
    try {
      const r = await api<SendRes>('/api/notifications', {
        body: { target_user_type: form.audience, target_user_ids: [], notification: { type: form.type, title: form.title.trim(), body: form.body.trim(), data: {} } },
      });
      const d = r.data;
      toast.ok(d ? `Sent to ${d.successful_deliveries} of ${d.total_targets} users` : 'Notification sent');
      setForm(EMPTY);
    } catch (err) { toast.err((err as Error).message); } finally { setSending(false); }
  };

  return (
    <AdminLayout pageTitle="Send Notification">
      <div className="ds-stack">
        <SectionHeader icon="📣" title="Send Notification" subtitle="Push a message to customers, astrologers or everyone."
          actions={<Button variant="ghost" icon="🕘" href="/notifications/history">History</Button>} />

        <div className="ds-row" style={{ alignItems: 'flex-start', gap: 20 }}>
          <div style={{ flex: '2 1 420px', minWidth: 0 }}>
            <Card title="Notification details">
              <form className="ds-form" onSubmit={send}>
                <Field label="Audience" required htmlFor="n-aud" hint={recipients !== null ? `Reaches ${recipients.toLocaleString('en-IN')} active accounts` : undefined}>
                  <Select id="n-aud" value={form.audience} onChange={e => setForm({ ...form, audience: e.target.value as Audience })}>
                    <option value="">Choose audience…</option>
                    <option value="customer">All customers</option>
                    <option value="astrologer">All astrologers</option>
                    <option value="all">All users</option>
                  </Select>
                </Field>
                <Field label="Type" htmlFor="n-type">
                  <Select id="n-type" value={form.type} onChange={e => setForm({ ...form, type: e.target.value })}>
                    {TYPES.map(t => <option key={t.value} value={t.value}>{t.label}</option>)}
                  </Select>
                </Field>
                <Field label="Title" required full htmlFor="n-title" hint={`${form.title.length}/50 recommended`}>
                  <Input id="n-title" value={form.title} maxLength={120} placeholder="e.g. Diwali offer: 20% extra on recharge" onChange={e => setForm({ ...form, title: e.target.value })} />
                </Field>
                <Field label="Message" required full htmlFor="n-body">
                  <Textarea id="n-body" rows={4} value={form.body} placeholder="What should users know?" onChange={e => setForm({ ...form, body: e.target.value })} />
                </Field>
                <div className="is-full ds-row" style={{ justifyContent: 'flex-end' }}>
                  <Button variant="ghost" onClick={() => setForm(EMPTY)} disabled={sending}>Clear</Button>
                  <Button type="submit" variant="gold" icon="➤" loading={sending}>Send notification</Button>
                </div>
              </form>
            </Card>
          </div>

          <div className="ds-stack" style={{ flex: '1 1 260px', minWidth: 0 }}>
            <Card title="Preview">
              <div style={{ padding: 14, borderRadius: 14, background: 'var(--am-indigo-soft)' }}>
                <div className="ds-row" style={{ justifyContent: 'space-between', marginBottom: 6 }}>
                  <strong style={{ color: 'var(--am-indigo)', fontSize: 13 }}>Astromate</strong>
                  <Tag tone={form.type === 'promotional' ? 'gold' : 'warning'}>{TYPES.find(t => t.value === form.type)?.label}</Tag>
                </div>
                <div style={{ fontWeight: 700, color: 'var(--am-ink)' }}>{form.title || 'Notification title'}</div>
                <div className="ds-muted" style={{ fontSize: 13, whiteSpace: 'pre-wrap' }}>{form.body || 'Your message appears here.'}</div>
              </div>
            </Card>
            <Card title="Tips">
              <ul style={{ margin: 0, paddingLeft: 18, fontSize: 13, color: 'var(--am-ink-2)', display: 'grid', gap: 6 }}>
                <li>Keep titles under 50 characters for best display.</li>
                <li>Messages should be clear and actionable.</li>
                <li>Test with a small group before sending to all users.</li>
                <li>Users can turn promotional notifications off.</li>
              </ul>
            </Card>
          </div>
        </div>
      </div>
    </AdminLayout>
  );
}
