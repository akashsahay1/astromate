'use client';

// Managers: create office accounts and choose which pages each one can open (client design: AdminPanel.jsx AdminManagers).
import { Suspense, useCallback, useEffect, useState } from 'react';
import { useSearchParams } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import { Hero, SectionHeader, MiniStats, Card, Button, Tag, Avatar, Modal, Field, Input, Select, KV, Empty, Spinner, askReason, toast, fmtDate, downloadCsv } from '@/components/ds';
import { api } from '@/lib/admin-api';
import { MANAGER_MODULES, cleanAccess } from '@/lib/manager-access';
import { PERIODS } from '@/lib/periods';

type Manager = {
  _id: string; display_id?: string; full_name: string; email_address: string; phone_number?: string; department?: string;
  account_status: string; manager_access?: string[]; created_at: string; created_by_name?: string; last_login?: string | null;
};
type Login = { name: string; email: string; department: string; access: string[]; password?: string; manager?: Manager }; // password only right after creating: we store it scrambled
type Form = { id: string; full_name: string; email_address: string; phone_number: string; department: string; account_status: string; password: string; confirm: string; access: string[] };
const ALL = MANAGER_MODULES.map(m => m.id);
const BLANK: Form = { id: '', full_name: '', email_address: '', phone_number: '', department: '', account_status: 'active', password: '', confirm: '', access: ALL }; // his form ticks every module for a new manager
const toForm = (m: Manager): Form => ({
  ...BLANK, id: m._id, full_name: m.full_name || '', email_address: m.email_address || '', phone_number: m.phone_number || '', department: m.department || '',
  account_status: m.account_status === 'active' ? 'active' : 'inactive', access: cleanAccess(m.manager_access),
});

// Phone box keeps 10 digits; a pasted +91 / 0 prefix is dropped
const tenDigits = (v: string) => { const d = v.replace(/\D/g, ''); return (d.length === 12 && d.startsWith('91') ? d.slice(2) : d.length === 11 && d.startsWith('0') ? d.slice(1) : d).slice(0, 10); };
const CHARS = 'ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789@#!';
const makePassword = () => Array.from(crypto.getRandomValues(new Uint32Array(12)), n => CHARS[n % CHARS.length]).join('');

function validate(f: Form): Record<string, string> {
  const e: Record<string, string> = {};
  if (!f.full_name.trim()) e.full_name = 'Full name is required';
  if (!/^\S+@\S+\.\S+$/.test(f.email_address.trim())) e.email_address = 'Enter a valid email address';
  if (f.phone_number && !/^\d{10}$/.test(f.phone_number)) e.phone_number = 'Enter a 10-digit phone number';
  if (!f.department.trim()) e.department = 'Department is required';
  if ((!f.id || f.password) && f.password.length < 8) e.password = 'At least 8 characters';
  if (f.password !== f.confirm) e.confirm = 'Passwords do not match';
  if (!f.access.length) e.access = 'Choose at least one page';
  return e;
}

function Managers() {
  const editId = useSearchParams()?.get('edit');
  const [rows, setRows] = useState<Manager[] | null>(null);
  const [form, setForm] = useState<Form | null>(null);
  const [created, setCreated] = useState<Login | null>(null);
  const [busy, setBusy] = useState('');
  const [period, setPeriod] = useState<string>(PERIODS[0]);
  const [banner, setBanner] = useState<{ label: string; value: number; note: string; icon: string }[] | null>(null);
  useEffect(() => { api<{ banner: typeof banner }>(`/api/admin/managers/stats?period=${encodeURIComponent(period)}`).then(d => setBanner(d.banner)).catch(() => {}); }, [period, rows]);

  const load = useCallback(async () => {
    // ponytail: one page of 200; add paging if the office ever has more managers than that
    try { return (await api<{ data: { users: Manager[] } }>('/api/users?type=manager&limit=200')).data.users; }
    catch (e) { toast.err((e as Error).message); return []; }
  }, []);
  const refresh = async () => setRows(await load());
  useEffect(() => {
    load().then(list => {
      setRows(list);
      const m = editId && list.find(x => x._id === editId);
      if (m) setForm(toForm(m));
    });
  }, [load, editId]);

  const setStatus = async (m: Manager) => {
    const next = m.account_status === 'active' ? 'inactive' : 'active';
    setBusy(m._id);
    try {
      await api('/api/users/bulk-update', { method: 'PATCH', body: { userIds: [m._id], updates: { account_status: next } } });
      toast.ok(next === 'active' ? `${m.full_name} can log in again` : `${m.full_name} is suspended and signed out`);
      await refresh();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };
  const remove = async (m: Manager) => {
    const reason = await askReason({
      title: `Delete ${m.full_name}?`, text: 'The account is removed permanently and they can no longer log in. This cannot be undone.',
      reasonLabel: 'Reason for deleting (sent to them by email)', confirmLabel: 'Delete', danger: true,
    });
    if (!reason) return;
    setBusy(m._id);
    try { await api(`/api/users/${m._id}`, { method: 'DELETE', body: { reason } }); toast.ok('Manager deleted'); await refresh(); }
    catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };

  if (form) return <ManagerForm initial={form} onClose={() => setForm(null)}
    onSaved={c => { setForm(null); if (c) setCreated(c); else toast.ok('Manager updated'); refresh(); }} />;

  const list = rows || [];
  const active = list.filter(m => m.account_status === 'active').length;
  return (
    <div className="ds-stack">
      <Hero title="Managers" subtitle="Office accounts that see only the pages you give them." periods={[...PERIODS]} period={period} onPeriod={setPeriod}
        stats={(banner || []).map(b => ({ label: b.label, icon: b.icon, value: b.value.toLocaleString('en-IN'), note: b.note }))} />
      <SectionHeader icon="🏢" title="Manager accounts" subtitle="Manage login IDs and page access for office managers"
        actions={<>
          <Button variant="ghost" icon="⬇" onClick={() => downloadCsv(`managers-${new Date().toISOString().slice(0, 10)}.csv`,
            ['ID', 'Name', 'Email', 'Phone', 'Department', 'Status', 'Pages', 'Created'],
            list.map(m => [m.display_id, m.full_name, m.email_address, m.phone_number, m.department, m.account_status, cleanAccess(m.manager_access).join(', '), fmtDate(m.created_at)]))}>Excel</Button>
          <Button variant="gold" icon="+" onClick={() => setForm(BLANK)}>Create new manager</Button>
        </>} />
      <MiniStats items={[
        { label: 'Total managers', value: list.length, icon: '🏢' }, { label: 'Active', value: active, icon: '✅' }, { label: 'Suspended', value: list.length - active, icon: '⏸' },
      ]} />

      {!rows ? <Spinner /> : !list.length ? (
        <Card><Empty icon="🏢" title="No managers yet" text="Create the first one and choose the pages they can open."
          action={<Button variant="gold" icon="+" onClick={() => setForm(BLANK)}>Create new manager</Button>} /></Card>
      ) : list.map(m => {
        const access = cleanAccess(m.manager_access);
        const on = m.account_status === 'active';
        return (
          <Card key={m._id}>
            <div className="ds-row" style={{ gap: 14 }}>
              <Avatar name={m.full_name} size={52} />
              <div style={{ flex: '1 1 260px', minWidth: 0 }}>
                <div className="ds-row"><strong style={{ fontSize: 15 }}>{m.full_name}</strong><Tag tone={on ? 'success' : 'danger'} dot>{on ? 'Active' : 'Suspended'}</Tag></div>
                <div className="ds-muted" style={{ fontSize: 12.5, marginTop: 4, overflowWrap: 'anywhere' }}>
                  {[m.email_address, m.phone_number, m.department].filter(Boolean).join(' · ')}
                </div>
              </div>
              <Button variant="ghost" size="sm" icon="🔐" onClick={() => setCreated({ name: m.full_name, email: m.email_address, department: m.department || '—', access, manager: m })}>Credentials</Button>
              <Button variant="ghost" size="sm" icon="✏️" onClick={() => setForm(toForm(m))}>Edit</Button>
              <Button variant={on ? 'danger' : 'success'} size="sm" loading={busy === m._id} onClick={() => setStatus(m)}>{on ? '⏸ Suspend' : '✅ Activate'}</Button>
              <Button variant="danger" size="sm" disabled={busy === m._id} onClick={() => remove(m)}>Delete</Button>
            </div>
            <div style={{ marginTop: 14, paddingTop: 14, borderTop: '1px solid var(--am-line)' }}>
              <div className="ds-label" style={{ marginBottom: 8 }}>Module access ({access.length}/{ALL.length})</div>
              <div className="ds-row" style={{ gap: 6 }}>
                {MANAGER_MODULES.map(x => access.includes(x.id)
                  ? <Tag key={x.id}>{x.icon} {x.label}</Tag>
                  : <span key={x.id} className="ds-chip-off"><Tag tone="neutral">{x.icon} {x.label}</Tag></span>)}
              </div>
              <div className="ds-hint" style={{ marginTop: 12 }}>
                {[m.display_id, `Created ${fmtDate(m.created_at)}${m.created_by_name ? ` by ${m.created_by_name}` : ''}`, m.last_login ? `Last login ${fmtDate(m.last_login, true)}` : 'Never logged in'].filter(Boolean).join(' · ')}
              </div>
            </div>
          </Card>
        );
      })}

      {created && (
        <Modal title={created.password ? 'Manager Account Created!' : 'Login details'} icon="🔐" onClose={() => setCreated(null)}
          subtitle={created.password ? "Share these credentials with the manager. The password can't be shown again." : 'For security the password is never shown again. Set a new one if they forgot it.'}
          footer={<>
            <Button variant="ghost" onClick={() => setCreated(null)}>Close</Button>
            {created.manager ? <Button onClick={() => { setForm(toForm(created.manager!)); setCreated(null); }}>Set new password</Button> : (
              <Button onClick={() => navigator.clipboard.writeText(`Astromate manager login\n${window.location.origin}/login\nEmail: ${created.email}\nPassword: ${created.password}`)
                .then(() => { setCreated(null); toast.ok('Login details copied'); }, () => toast.err('Could not copy. Please select and copy the details.'))}>Copy details</Button>
            )}
          </>}>
          <KV rows={[['Name', created.name], ['Login page', `${window.location.origin}/login`], ['Email', created.email], ['Password', created.password ? <code key="p">{created.password}</code> : '••••••••'],
            ['Department', created.department], ['Modules', <span key="m" className="ds-row" style={{ gap: 4 }}>{MANAGER_MODULES.filter(x => created.access.includes(x.id)).map(x => <Tag key={x.id}>{x.icon} {x.label}</Tag>)}</span>]]} />
        </Modal>
      )}
    </div>
  );
}

function ManagerForm({ initial, onClose, onSaved }: {
  initial: Form; onClose: () => void; onSaved: (created?: Login) => void;
}) {
  const [f, setF] = useState(initial);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [show, setShow] = useState({ password: false, confirm: false });
  const [busy, setBusy] = useState(false);
  const set = (p: Partial<Form>) => setF(x => ({ ...x, ...p }));
  const isNew = !f.id;

  const save = async (ev: React.FormEvent) => {
    ev.preventDefault();
    const e = validate(f);
    setErrors(e);
    if (Object.keys(e).length) return toast.err(Object.values(e)[0]);
    setBusy(true);
    const email = f.email_address.trim().toLowerCase();
    const body = {
      user_type: 'manager', full_name: f.full_name.trim(), email_address: email, phone_number: f.phone_number.trim(), department: f.department.trim(),
      account_status: f.account_status, manager_access: f.access, ...(f.password && { password: f.password }),
    };
    try {
      await api(isNew ? '/api/users/create' : `/api/users/${f.id}`, { method: isNew ? 'POST' : 'PUT', body });
      onSaved(isNew ? { name: body.full_name, email, department: body.department, access: f.access, password: f.password } : undefined);
    } catch (err) { toast.err((err as Error).message); setBusy(false); }
  };
  const field = (k: 'full_name' | 'email_address' | 'phone_number' | 'department', label: string, placeholder: string, type = 'text') => (
    <Field label={label} htmlFor={`m-${k}`} required={k !== 'phone_number'} error={errors[k]}>
      <Input id={`m-${k}`} type={type} value={f[k]} invalid={!!errors[k]} placeholder={placeholder} autoComplete="off" inputMode={k === 'phone_number' ? 'numeric' : undefined}
        onChange={e => set({ [k]: k === 'phone_number' ? tenDigits(e.target.value) : e.target.value })} />
    </Field>
  );

  const passField = (k: 'password' | 'confirm', label: string, placeholder: string) => (
    <Field label={label} htmlFor={`m-${k}`} required={isNew} error={errors[k]}>
      <div style={{ position: 'relative' }}>
        <Input id={`m-${k}`} type={show[k] ? 'text' : 'password'} value={f[k]} invalid={!!errors[k]} placeholder={placeholder} autoComplete="new-password" style={{ paddingRight: 42 }} onChange={e => set({ [k]: e.target.value })} />
        <button type="button" aria-label={show[k] ? 'Hide password' : 'Show password'} aria-pressed={show[k]} onClick={() => setShow(x => ({ ...x, [k]: !x[k] }))}
          style={{ position: 'absolute', right: 8, top: '50%', transform: 'translateY(-50%)', border: 0, background: 'none', cursor: 'pointer', fontSize: 15 }}>{show[k] ? '🙈' : '👁️'}</button>
      </div>
    </Field>
  );

  // Layout follows the client's form: details + login on the left, module access on the right
  return (
    <form className="ds-stack" onSubmit={save} noValidate>
      <div className="ds-row">
        <Button variant="ghost" onClick={onClose}>← Back</Button>
        <h3 style={{ margin: 0, fontSize: 18, fontWeight: 800 }}>{isNew ? 'Create new manager' : 'Edit manager'}</h3>
        <span className="ds-spacer" />
        <Button type="submit" variant="gold" icon="💾" loading={busy}>{isNew ? 'Create Account' : 'Update Manager'}</Button>
      </div>

      <div className="ds-grid-2" style={{ alignItems: 'start' }}>
        <div className="ds-stack" style={{ gap: 16 }}>
          <Card title="👤 Personal Details">
            <div className="ds-stack" style={{ gap: 12 }}>
              {field('full_name', 'Full Name', 'e.g. Rajiv Kapoor')}
              {field('email_address', 'Email ID', 'manager@astromate.in', 'email')}
              {field('phone_number', 'Phone (10 digits)', '9876543210', 'tel')}
              {field('department', 'Department', 'e.g. Operations / Sales')}
              <Field label="Status" htmlFor="m-status">
                <Select id="m-status" value={f.account_status} onChange={e => set({ account_status: e.target.value })}>
                  <option value="active">✅ Active</option><option value="inactive">⏸ Suspended</option>
                </Select>
              </Field>
            </div>
          </Card>
          <Card title="🔐 Login Credentials" subtitle={isNew ? undefined : 'Leave blank to keep the existing password'}
            actions={<>
              <Button variant="ghost" size="sm" onClick={() => { const pw = makePassword(); set({ password: pw, confirm: pw }); setShow({ password: true, confirm: true }); }}>⚡ Auto Generate</Button>
            </>}>
            <div className="ds-stack" style={{ gap: 12 }}>
              {passField('password', isNew ? 'Password' : 'New Password (optional)', 'Min 8 characters')}
              {passField('confirm', 'Confirm Password', 'Re-enter password')}
            </div>
          </Card>
        </div>

        <Card title="📂 Module Access" subtitle="Select which sections this manager can access"
          actions={<>
            <Button variant="ghost" size="sm" onClick={() => set({ access: ALL })}>All</Button>
            <Button variant="danger" size="sm" onClick={() => set({ access: [] })}>None</Button>
          </>}>
          {errors.access && <p className="ds-error" role="alert" style={{ margin: '0 0 10px' }}>{errors.access}</p>}
          <div className="ds-access" role="group" aria-label="Module access">
            {MANAGER_MODULES.map(m => {
              const on = f.access.includes(m.id);
              return (
                <label key={m.id}>
                  <input type="checkbox" checked={on} onChange={() => set({ access: on ? f.access.filter(x => x !== m.id) : [...f.access, m.id] })} />
                  <span aria-hidden style={{ fontSize: 18 }}>{m.icon}</span>
                  <span style={{ flex: 1 }}><strong>{m.label}</strong><small>{m.desc}</small></span>
                  {on && <Tag>ACCESS</Tag>}
                </label>
              );
            })}
          </div>
        </Card>
      </div>
    </form>
  );
}

export default function ManagersPage() {
  return <AdminLayout pageTitle="Managers"><Suspense><Managers /></Suspense></AdminLayout>;
}
