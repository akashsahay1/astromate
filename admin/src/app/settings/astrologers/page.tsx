'use client';

import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import { SectionHeader, Card, Tabs, DataTable, Button, Input, Toggle, StatusTag, confirm, toast, fmtDate, type Column } from '@/components/ds';
import { api } from '@/lib/admin-api';

type Option = { _id: string; category: 'languages' | 'skills'; name: string; isActive: boolean; createdAt: string };
type Cat = Option['category'];
const NOUN: Record<Cat, string> = { languages: 'Language', skills: 'Skill' };

export default function AstrologerOptionsPage() {
  const [items, setItems] = useState<Option[]>([]);
  const [loading, setLoading] = useState(true);
  const [tab, setTab] = useState<Cat>('languages');
  const [newName, setNewName] = useState('');
  const [adding, setAdding] = useState(false);
  const [editing, setEditing] = useState<{ id: string; name: string } | null>(null);
  const [busy, setBusy] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const r = await api<{ data: Option[] }>('/api/astrologer-options');
      setItems(r.data || []);
    } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, []);
  useEffect(() => { load(); }, [load]);

  const list = items.filter(i => i.category === tab);
  const count = (c: Cat) => items.filter(i => i.category === c).length;

  const add = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!newName.trim()) return toast.err(`${NOUN[tab]} name is required`);
    setAdding(true);
    try {
      await api('/api/astrologer-options', { body: { category: tab, name: newName.trim() } });
      toast.ok(`${NOUN[tab]} added`);
      setNewName(''); load();
    } catch (err) { toast.err((err as Error).message); } finally { setAdding(false); }
  };

  const update = async (item: Option, name: string, isActive: boolean) => {
    if (!name.trim()) return toast.err(`${NOUN[tab]} name is required`);
    setBusy(item._id);
    try {
      await api(`/api/astrologer-options/${item._id}`, { method: 'PUT', body: { name: name.trim(), isActive } });
      toast.ok(isActive !== item.isActive ? `${item.name} ${isActive ? 'activated' : 'deactivated'}` : `${NOUN[tab]} renamed`);
      setEditing(null); load();
    } catch (err) { toast.err((err as Error).message); } finally { setBusy(null); }
  };

  const remove = async (item: Option) => {
    if (!await confirm({ title: `Delete ${item.name}?`, text: `Astrologers can no longer pick this ${NOUN[tab].toLowerCase()}. This cannot be undone.`, confirmLabel: 'Delete', danger: true })) return;
    setBusy(item._id);
    try {
      await api(`/api/astrologer-options/${item._id}`, { method: 'DELETE' });
      toast.ok(`${NOUN[tab]} deleted`); load();
    } catch (err) { toast.err((err as Error).message); } finally { setBusy(null); }
  };

  const columns: Column<Option>[] = [
    {
      key: 'name', header: 'Name', render: i => editing?.id === i._id ? (
        <Input autoFocus aria-label={`New name for ${i.name}`} value={editing.name} onChange={e => setEditing({ id: i._id, name: e.target.value })}
          onKeyDown={e => { if (e.key === 'Enter') update(i, editing.name, i.isActive); if (e.key === 'Escape') setEditing(null); }} style={{ maxWidth: 320 }} />
      ) : <strong style={{ color: 'var(--am-ink)' }}>{i.name}</strong>,
    },
    { key: 'status', header: 'Status', render: i => <StatusTag status={i.isActive ? 'active' : 'inactive'} /> },
    { key: 'created', header: 'Created', render: i => fmtDate(i.createdAt) },
    {
      key: 'actions', header: 'Actions', align: 'right', render: i => (
        <span className="ds-row" style={{ justifyContent: 'flex-end', gap: 6 }}>
          {editing?.id === i._id ? <>
            <Button size="sm" variant="success" loading={busy === i._id} onClick={() => update(i, editing.name, i.isActive)}>Save</Button>
            <Button size="sm" variant="ghost" onClick={() => setEditing(null)}>Cancel</Button>
          </> : <>
            <Toggle checked={i.isActive} disabled={busy === i._id} onChange={v => update(i, i.name, v)} label={<span className="ds-sr">{i.isActive ? 'Deactivate' : 'Activate'} {i.name}</span>} />
            <Button size="sm" variant="soft" onClick={() => setEditing({ id: i._id, name: i.name })}>Edit</Button>
            <Button size="sm" variant="danger" disabled={busy === i._id} onClick={() => remove(i)}>Delete</Button>
          </>}
        </span>
      ),
    },
  ];

  return (
    <AdminLayout pageTitle="Astrologer Settings">
      <div className="ds-stack">
        <SectionHeader icon="♉" title="Astrologer Options" subtitle="Languages and skills astrologers can choose on their profile." />
        <Card flush>
          <div style={{ padding: '0 16px' }}>
            <Tabs value={tab} onChange={t => { setTab(t); setEditing(null); setNewName(''); }} tabs={[
              { value: 'languages', label: `Languages (${count('languages')})` },
              { value: 'skills', label: `Skills (${count('skills')})` },
            ]} />
          </div>
          <form className="ds-toolbar" onSubmit={add}>
            <label className="ds-sr" htmlFor="opt-new">New {NOUN[tab].toLowerCase()} name</label>
            <Input id="opt-new" value={newName} onChange={e => setNewName(e.target.value)} placeholder={`Add a ${NOUN[tab].toLowerCase()}, e.g. ${tab === 'languages' ? 'Marathi' : 'Numerology'}`} style={{ flex: 1, minWidth: 200 }} />
            <Button type="submit" variant="gold" icon="+" loading={adding} disabled={!newName.trim()}>Add {NOUN[tab]}</Button>
          </form>
          <DataTable columns={columns} rows={list} rowKey={i => i._id} loading={loading}
            empty={{ icon: tab === 'languages' ? '🗣' : '✨', title: `No ${tab} yet`, text: 'Add one above.' }} />
        </Card>
      </div>
    </AdminLayout>
  );
}
