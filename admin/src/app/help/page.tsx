'use client';

import { useEffect, useState } from 'react';
import Link from 'next/link';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, Card, Tabs, SearchBox, Button, Tag, StatusTag, Field, Input, Textarea, Empty, Spinner, toast, fmtDate,
} from '@/components/ds';
import { api } from '@/lib/admin-api';

// Answers describe this admin panel as built (see src/components/admin/nav.ts). Keep them in sync when pages change.
const FAQS: { q: string; a: string; href?: string }[] = [
  { q: 'How do I approve or reject an astrologer?', href: '/accounts/astrologers',
    a: 'Go to Astrologers and use the "Awaiting approval" card to see new applications. Click a row, then "Open full profile & review". On the Edit user page press Approve, or Reject and choose a reason — the reason is saved on their profile.' },
  { q: 'How do I approve a pandit?', href: '/pandits',
    a: 'Pandits are reviewed the same way as astrologers: open the pandit from Pandits, go to their full profile (Edit user) and press Approve or Reject. Only active, verified pandits can be assigned to puja and mantra bookings.' },
  { q: 'How do I handle a puja, mantra or consultation booking?', href: '/bookings',
    a: 'Open Bookings and click the booking. Use "Assign pandit" (puja and mantra jaap) or "Assign astrologer" (consultation) and pick from the list of active, verified accounts. Then use "Mark confirmed" and, once done, "Mark completed". "Cancel booking" asks for a reason. Every change is recorded in the booking\'s status history with your name.' },
  { q: 'How do I refund a merchandise order?', href: '/orders/complete',
    a: 'Go to Merchandise → Completed Orders (or Pending Orders / Order History), click the order and press Refund in the drawer. Enter the amount (up to the order total) and notes, then confirm. The refund is made through Razorpay, so it is only offered for paid orders that have a Razorpay payment ID.' },
  { q: 'How do I send a push notification?', href: '/notifications/send',
    a: 'Go to Settings → Send Notification. Choose the audience (customers, astrologers or everyone), the type, a title and the message — the page shows how many active accounts it will reach. Sent notifications are listed in Settings → Notification History.' },
  { q: 'How do I export data to Excel / CSV?',
    a: 'Pages with an "Excel" button (Astrologers, Users, Products, Money → Transactions, Wallets, Commissions, Notification History) download a CSV of the rows matching your current search and filters. CSV files open directly in Excel or Google Sheets.' },
  { q: 'Where do I set the Razorpay keys?', href: '/settings/general',
    a: 'Settings → General (administrators only). Choose Test or Live, then enter the Razorpay Key ID and Key Secret. The page warns if a key does not match the chosen environment. The same page holds the app version, default commission rate, GST and minimum payout.' },
  { q: 'What are the IDs like AST001 and the usernames?',
    a: 'Every account gets a permanent system ID: AST… for astrologers, PND… for pandits, USR… for customers, MGR… for managers, ADM… for administrators. It cannot be edited. Astrologers and pandits also get a short username shown in the app (3–15 letters, numbers, dot or underscore, starting with a letter); you can change it on their Edit user page. Bookings use their own IDs: BK001, BK002…' },
  { q: 'How do I suspend or ban a user?', href: '/accounts/customers',
    a: 'Open the user (Users, Astrologers or Pandits), choose "Edit full profile" and change Account status to Inactive or Banned, then save. To change several at once, tick their rows in the list and use "Update status".' },
  { q: 'What can managers not do?',
    a: 'Managers can use most of the panel, but Settings → General, Settings → Admins and File Cleanup are for administrators only. Managers are added from Managers → Add Manager; administrators from Settings → Admins.' },
  { q: 'How do I change the skills and languages astrologers can pick?', href: '/settings/astrologers',
    a: 'Settings → Astrologer Options has a Languages and a Skills tab. Add, rename or delete entries; these are the choices astrologers see when completing their profile.' },
  { q: 'Where do I see wallet balances, payments and commissions?', href: '/finance/transactions',
    a: 'Under Money: Transactions lists every wallet recharge, session payment, refund and payout; Wallets shows each customer\'s and astrologer\'s balance (with a link to their transactions); Commissions shows the split of completed session revenue between astrologers and the platform.' },
];

const GUIDES: { icon: string; title: string; text: string; tag: string; href: string }[] = [
  { icon: '♉', title: 'Review new astrologers', text: 'Awaiting approval → full profile → Approve or Reject with a reason.', tag: 'Users', href: '/accounts/astrologers' },
  { icon: '📋', title: 'Assign bookings', text: 'Give each puja, mantra or consultation booking to a verified pandit or astrologer.', tag: 'Bookings', href: '/bookings' },
  { icon: '🛍', title: 'Process merchandise orders', text: 'Validate payments, update status and tracking, print or refund orders.', tag: 'Orders', href: '/orders/pending' },
  { icon: '🔔', title: 'Send a notification', text: 'Push a message to customers, astrologers or everyone.', tag: 'Settings', href: '/notifications/send' },
  { icon: '💰', title: 'Track money', text: 'Transactions, wallet balances and astrologer commissions, exportable to Excel.', tag: 'Finance', href: '/finance/transactions' },
  { icon: '⚙', title: 'Payment & app settings', text: 'Razorpay keys, app version, commission rate, GST and minimum payout.', tag: 'Settings', href: '/settings/general' },
];

type Ticket = { _id: string; subject: string; description: string; priority: string; status: string; emailed?: boolean; created_at: string };
const PRIORITY = [{ v: 'low', label: '🟢 Low' }, { v: 'medium', label: '🟡 Medium' }, { v: 'high', label: '🔴 High' }];
type TabKey = 'faq' | 'guides' | 'ticket';

export default function HelpCenterPage() {
  const [tab, setTab] = useState<TabKey>('faq');
  const [search, setSearch] = useState('');
  const [tickets, setTickets] = useState<Ticket[] | null>(null);
  const [form, setForm] = useState({ subject: '', description: '', priority: 'medium' });
  const [errors, setErrors] = useState<{ subject?: string; description?: string }>({});
  const [sending, setSending] = useState(false);

  const loadTickets = () => api<{ data: Ticket[] }>('/api/admin/support-tickets').then(r => setTickets(r.data)).catch(e => { setTickets([]); toast.err((e as Error).message); });
  useEffect(() => { loadTickets(); }, []);

  const q = search.trim().toLowerCase();
  const match = (...s: string[]) => !q || s.some(x => x.toLowerCase().includes(q));
  const faqs = FAQS.filter(f => match(f.q, f.a));
  const guides = GUIDES.filter(g => match(g.title, g.text, g.tag));
  const openTickets = tickets?.filter(t => t.status !== 'closed' && t.status !== 'resolved').length ?? 0;

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    const errs = { subject: form.subject.trim() ? undefined : 'Subject is required', description: form.description.trim() ? undefined : 'Please describe the issue' };
    setErrors(errs);
    if (errs.subject || errs.description) return;
    setSending(true);
    try {
      const r = await api<{ data: Ticket; message: string }>('/api/admin/support-tickets', { body: form });
      if (r.data.emailed) toast.ok(r.message); else toast.err(r.message);
      setForm({ subject: '', description: '', priority: 'medium' });
      loadTickets();
    } catch (err) { toast.err((err as Error).message); } finally { setSending(false); }
  };

  return (
    <AdminLayout pageTitle="Help Center">
      <div className="ds-stack">
        <Hero title="👋 How can we help you?" subtitle="Search how the admin panel works, follow a guide, or raise a ticket with platform support." kicker="Help Center"
          stats={[
            { label: 'FAQ answers', value: FAQS.length, icon: '❓' },
            { label: 'Guides', value: GUIDES.length, icon: '📖' },
            { label: 'Your open tickets', value: tickets ? openTickets : '—', icon: '🎫' },
            { label: 'Tickets raised', value: tickets ? tickets.length : '—', icon: '🗂' },
          ]} />

        <Card>
          <div className="ds-row">
            <SearchBox value={search} onChange={v => { setSearch(v); if (tab === 'ticket') setTab('faq'); }} placeholder="Search FAQs and guides, e.g. refund, Razorpay, username" />
            {q && <span className="ds-muted" style={{ fontSize: 13 }}>{faqs.length} FAQ{faqs.length === 1 ? '' : 's'} · {guides.length} guide{guides.length === 1 ? '' : 's'}</span>}
          </div>
        </Card>

        <Tabs value={tab} onChange={setTab} tabs={[
          { value: 'faq', label: `❓ FAQs (${faqs.length})` }, { value: 'guides', label: `📖 Guides (${guides.length})` }, { value: 'ticket', label: '🎫 Raise a ticket' },
        ]} />

        {tab === 'faq' && (faqs.length === 0 ? (
          <Card><Empty icon="🤔" title={`No results for “${search}”`} text="Try different keywords, or raise a support ticket."
            action={<Button variant="soft" onClick={() => setTab('ticket')}>Raise a ticket</Button>} /></Card>
        ) : (
          <div className="ds-stack" style={{ gap: 8 }}>
            {faqs.map(f => (
              <details key={f.q} className="ds-card" style={{ padding: 0 }} open={!!q && faqs.length <= 3}>
                <summary style={{ padding: '16px 20px', cursor: 'pointer', fontWeight: 600, color: 'var(--am-indigo)', fontSize: 14 }}>{f.q}</summary>
                <div style={{ padding: '0 20px 16px', fontSize: 13.5, lineHeight: 1.7, color: 'var(--am-ink-2)' }}>
                  <p style={{ margin: 0 }}>{f.a}</p>
                  {f.href && <Link href={f.href} style={{ display: 'inline-block', marginTop: 8, fontWeight: 600, color: 'var(--am-indigo)' }}>Open this page →</Link>}
                </div>
              </details>
            ))}
          </div>
        ))}

        {tab === 'guides' && (guides.length === 0 ? (
          <Card><Empty icon="📖" title={`No guides match “${search}”`} text="Clear the search to see all guides." /></Card>
        ) : (
          <div className="ds-grid-3">
            {guides.map(g => (
              <Link key={g.title} href={g.href} className="ds-mini-item" style={{ textDecoration: 'none', display: 'block' }} aria-label={`${g.title}: ${g.text}`}>
                <div style={{ fontSize: 24, marginBottom: 8 }} aria-hidden>{g.icon}</div>
                <strong style={{ display: 'block', fontSize: 14, marginBottom: 4 }}>{g.title}</strong>
                <p style={{ margin: '0 0 10px', fontSize: 12.5 }}>{g.text}</p>
                <Tag tone="neutral">{g.tag}</Tag>
              </Link>
            ))}
          </div>
        ))}

        {tab === 'ticket' && (
          <div className="ds-grid-2">
            <Card title="Raise a support ticket" subtitle="Describe the problem and platform support will get back to you by email.">
              <form className="ds-stack" style={{ gap: 14 }} onSubmit={submit} noValidate>
                <Field label="Subject" required htmlFor="t-subject" error={errors.subject}>
                  <Input id="t-subject" value={form.subject} maxLength={150} invalid={!!errors.subject} placeholder="e.g. Refund button not showing for an order"
                    onChange={e => setForm({ ...form, subject: e.target.value })} />
                </Field>
                <Field label="Priority">
                  <div className="ds-chips" role="radiogroup" aria-label="Priority">
                    {PRIORITY.map(p => (
                      <button key={p.v} type="button" role="radio" aria-checked={form.priority === p.v} className={`ds-chip${form.priority === p.v ? ' is-on' : ''}`}
                        onClick={() => setForm({ ...form, priority: p.v })}>{p.label}</button>
                    ))}
                  </div>
                </Field>
                <Field label="Description" required htmlFor="t-desc" error={errors.description} hint={`${form.description.length}/5000`}>
                  <Textarea id="t-desc" rows={6} maxLength={5000} value={form.description} invalid={!!errors.description}
                    placeholder="What happened, on which page, and what you expected" onChange={e => setForm({ ...form, description: e.target.value })} />
                </Field>
                <div><Button type="submit" variant="gold" loading={sending}>Submit ticket</Button></div>
              </form>
            </Card>
            <Card title="Your tickets" subtitle="Tickets you have raised, newest first" flush>
              {tickets === null ? <Spinner /> : tickets.length === 0 ? (
                <Empty icon="🎫" title="No tickets yet" text="Tickets you raise appear here with their status." />
              ) : (
                <ul style={{ listStyle: 'none', margin: 0, padding: 0 }}>
                  {tickets.map(t => (
                    <li key={t._id} style={{ padding: '12px 20px', borderTop: '1px solid var(--am-line)' }}>
                      <div className="ds-row" style={{ justifyContent: 'space-between' }}>
                        <strong style={{ fontSize: 13.5 }}>{t.subject}</strong>
                        <StatusTag status={t.status} />
                      </div>
                      <div className="ds-muted" style={{ fontSize: 12, marginTop: 4 }}>
                        {fmtDate(t.created_at, true)} · {t.priority} priority{t.emailed === false && ' · support email not sent'}
                      </div>
                    </li>
                  ))}
                </ul>
              )}
            </Card>
          </div>
        )}
      </div>
    </AdminLayout>
  );
}
