'use client';

import { use, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import Image from 'next/image';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Hero, SectionHeader, Card, Toolbar, SearchBox, Pills, DataTable, Button, Tag, Tile, Drawer, Field, Input, Textarea, Select, Toggle,
  Empty, Spinner, confirm, toast, inr, fmtDate, type Column,
} from '@/components/ds';
import { api } from '@/lib/admin-api';
import { sectionBySlug, type ContentField, type ContentSection } from '@/lib/site-content-config';

type Row = Record<string, unknown> & { id: string };
type Point = { heading: string; text: string };
const str = (v: unknown) => (v === undefined || v === null ? '' : String(v));

function isOn(s: ContentSection, r: Row) {
  return s.statusKey === 'is_active' ? r.is_active === true : r.status === s.statusValues![0];
}

export default function ContentPage({ params }: { params: Promise<{ section: string }> }) {
  const { section: slug } = use(params);
  const s = sectionBySlug(slug);
  if (!s) return <AdminLayout pageTitle="Not found"><Empty icon="🔎" title="This section does not exist" /></AdminLayout>;
  return <ContentManager s={s} />;
}

function ContentManager({ s }: { s: ContentSection }) {
  const [rows, setRows] = useState<Row[]>([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState('');
  const [filter, setFilter] = useState<'all' | 'on' | 'off'>('all');
  const [edit, setEdit] = useState<Row | null>(null); // {id:''} = new
  const base = `/api/admin/site/${s.table}`;

  const load = useCallback(async () => {
    setLoading(true);
    try { setRows((await api<{ data: Row[] }>(base)).data); } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, [base]);
  useEffect(() => { load(); }, [load]);

  const shown = useMemo(() => rows.filter(r =>
    (filter === 'all' || (filter === 'on') === isOn(s, r)) &&
    (!search.trim() || s.fields.some(f => str(r[f.key]).toLowerCase().includes(search.trim().toLowerCase())))), [rows, filter, search, s]);
  const onCount = rows.filter(r => isOn(s, r)).length;
  const [onLabel, offLabel] = s.statusKey === 'is_active' ? ['Shown', 'Hidden'] : s.statusValues!.map(v => v[0].toUpperCase() + v.slice(1));

  const toggle = async (r: Row) => {
    const body = s.statusKey === 'is_active' ? { is_active: !isOn(s, r) } : { status: isOn(s, r) ? s.statusValues![1] : s.statusValues![0] };
    try { await api(`${base}/${r.id}`, { method: 'PUT', body }); toast.ok(isOn(s, r) ? `${s.singular} hidden from the website` : `${s.singular} is live`); load(); }
    catch (e) { toast.err((e as Error).message); }
  };
  const remove = async (r: Row) => {
    if (!(await confirm({ title: `Delete “${str(r[s.titleKey]) || str(r[s.titleKey.replace(/_en$/, '')])}”?`, text: 'It disappears from the website and app. This cannot be undone.', danger: true, confirmLabel: 'Delete' }))) return;
    try { await api(`${base}/${r.id}`, { method: 'DELETE' }); toast.ok(`${s.singular} deleted`); setEdit(null); load(); } catch (e) { toast.err((e as Error).message); }
  };

  const title = (r: Row) => str(r[s.titleKey]) || str(r[s.titleKey.replace(/_en$/, '')]) || 'Untitled';
  const sub = (r: Row) => (s.subKey ? str(r[s.subKey]) || str(r[s.subKey.replace(/_en$/, '')]) : '');
  const prices = rows.map(r => Number(r[s.priceKey || ''] || 0)).filter(Boolean);

  const columns: Column<Row>[] = [
    ...(s.sortKey ? [{ key: 'order', header: '#', width: 50, render: (r: Row) => str(r[s.sortKey!]) }] : []),
    { key: 'title', header: s.singular, render: r => <div><strong style={{ color: 'var(--am-ink)' }}>{title(r)}</strong><div className="ds-muted" style={{ fontSize: 12 }}>{str(r[s.titleKey.replace(/_en$/, '')]) !== title(r) ? str(r[s.titleKey.replace(/_en$/, '')]) : sub(r)}</div></div> },
    ...(s.subKey ? [{ key: 'sub', header: s.fields.find(f => f.key === s.subKey)?.label.replace(/ \(English\)/, '') || '', render: (r: Row) => sub(r) || '—' }] : []),
    { key: 'status', header: 'Status', render: r => <Tag tone={isOn(s, r) ? 'success' : 'neutral'} dot>{isOn(s, r) ? onLabel : offLabel}</Tag> },
    { key: 'updated', header: 'Updated', render: r => fmtDate(str(r.updated_at)) },
    { key: 'act', header: '', align: 'right', render: r => <span onClick={e => e.stopPropagation()}><Button size="sm" variant="ghost" onClick={() => toggle(r)}>{isOn(s, r) ? 'Hide' : 'Show'}</Button></span> },
  ];

  return (
    <AdminLayout pageTitle={s.title}>
      <div className="ds-stack">
        <Hero title={s.title} subtitle={s.subtitle} kicker="Website & app content"
          stats={[
            { label: `Total ${s.singular.toLowerCase()}s`, value: rows.length, icon: s.icon },
            { label: onLabel, value: onCount, icon: '✅' },
            { label: offLabel, value: rows.length - onCount, icon: '⏸' },
            s.priceKey
              ? { label: 'Price range', value: prices.length ? `${inr(Math.min(...prices))} – ${inr(Math.max(...prices))}` : '—', icon: '💰' }
              : { label: 'Last updated', value: rows.length ? fmtDate(rows.map(r => str(r.updated_at)).sort().at(-1)) : '—', icon: '🕒' },
          ]} />

        <SectionHeader icon={s.icon} title={`${s.title} Management`} subtitle={`Changes appear on the website and app within a minute`}
          actions={<Button variant="gold" icon="+" onClick={() => setEdit({ id: '' })}>Add {s.singular}</Button>} />

        <Card flush>
          <Toolbar>
            <SearchBox value={search} onChange={setSearch} placeholder={`Search ${s.title.toLowerCase()}`} />
            <Pills value={filter} onChange={setFilter} options={[
              { value: 'all', label: 'All', count: rows.length }, { value: 'on', label: onLabel, count: onCount }, { value: 'off', label: offLabel, count: rows.length - onCount }]} />
          </Toolbar>
          {s.imageKey ? (
            <div style={{ padding: '4px 16px 16px' }}>
              {loading ? <Spinner /> : shown.length === 0 ? <Empty icon={s.icon} title={`No ${s.title.toLowerCase()} found`} text={search ? 'Try a different search.' : `Add the first ${s.singular.toLowerCase()}.`} /> : (
                <div className="ds-tiles">
                  {shown.map(r => (
                    <Tile key={r.id} image={str(r[s.imageKey!]) || null} title={title(r)}
                      badge={<Tag tone={isOn(s, r) ? 'success' : 'neutral'}>{isOn(s, r) ? onLabel : offLabel}</Tag>}
                      actions={<>
                        <Button size="sm" variant="soft" onClick={() => setEdit(r)}>Edit</Button>
                        <Button size="sm" variant="ghost" onClick={() => toggle(r)}>{isOn(s, r) ? 'Hide' : 'Show'}</Button>
                        <span className="ds-spacer" />
                        <Button size="sm" variant="icon" aria-label={`Delete ${title(r)}`} onClick={() => remove(r)}>🗑</Button>
                      </>}>
                      {sub(r) && <span className="ds-muted" style={{ fontSize: 12 }}>{sub(r)}</span>}
                      {s.priceKey && <strong style={{ color: 'var(--am-indigo)' }}>{inr(Number(r[s.priceKey] || 0))}
                        {Number(r.original_price) > Number(r[s.priceKey]) && <s className="ds-muted" style={{ fontWeight: 400, fontSize: 12, marginLeft: 6 }}>{inr(Number(r.original_price))}</s>}</strong>}
                      {s.table === 'blog_posts' && <span className="ds-muted" style={{ fontSize: 12 }}>{str(r.views || 0)} views · {fmtDate(str(r.created_at))}</span>}
                    </Tile>
                  ))}
                </div>
              )}
            </div>
          ) : (
            <DataTable columns={columns} rows={shown} rowKey={r => r.id} loading={loading} onRowClick={setEdit}
              empty={{ icon: s.icon, title: `No ${s.title.toLowerCase()} found`, text: search ? 'Try a different search.' : `Add the first ${s.singular.toLowerCase()}.` }} />
          )}
        </Card>
      </div>

      {edit && <EditDrawer s={s} row={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); load(); }} onDelete={() => remove(edit)} />}
    </AdminLayout>
  );
}

function EditDrawer({ s, row, onClose, onSaved, onDelete }: { s: ContentSection; row: Row; onClose: () => void; onSaved: () => void; onDelete: () => void }) {
  const isNew = !row.id;
  const [form, setForm] = useState<Record<string, unknown>>(() => {
    const init: Record<string, unknown> = {};
    for (const f of s.fields) init[f.key] = row[f.key] ?? (f.type === 'points' ? [] : f.type === 'active' ? true : f.type === 'status' ? s.statusValues![0] : f.type === 'number' ? '' : '');
    if (isNew && s.sortKey) init[s.sortKey] = '';
    return init;
  });
  const [saving, setSaving] = useState(false);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const set = (k: string, v: unknown) => setForm(f => ({ ...f, [k]: v }));

  const save = async () => {
    const errs: Record<string, string> = {};
    for (const f of s.fields) if (f.required && !str(form[f.key]).trim()) errs[f.key] = 'Required';
    setErrors(errs);
    if (Object.keys(errs).length) return toast.err('Fill in the required fields');
    setSaving(true);
    try {
      await api(isNew ? `/api/admin/site/${s.table}` : `/api/admin/site/${s.table}/${row.id}`, { method: isNew ? 'POST' : 'PUT', body: form });
      toast.ok(isNew ? `${s.singular} added` : `${s.singular} saved`);
      onSaved();
    } catch (e) { toast.err((e as Error).message); } finally { setSaving(false); }
  };

  return (
    <Drawer width="wide" title={isNew ? `Add ${s.singular.toLowerCase()}` : str(row[s.titleKey]) || `Edit ${s.singular.toLowerCase()}`}
      subtitle={isNew ? s.title : `Last updated ${fmtDate(str(row.updated_at), true)}`} onClose={onClose}
      footer={<>
        {!isNew && <Button variant="danger" onClick={onDelete}>Delete</Button>}
        <span className="ds-spacer" />
        <Button variant="ghost" onClick={onClose}>Cancel</Button>
        <Button loading={saving} onClick={save}>{isNew ? `Add ${s.singular.toLowerCase()}` : 'Save changes'}</Button>
      </>}>
      <Card>
        <div className="ds-form">
          {s.fields.map(f => <FieldInput key={f.key} f={f} s={s} value={form[f.key]} error={errors[f.key]} onChange={v => set(f.key, v)} />)}
          {!isNew && (s.readonly || []).map(k => (
            <Field key={k} label={k.replace(/_/g, ' ').replace(/^\w/, c => c.toUpperCase())} hint="Counted automatically"><Input value={str(row[k] ?? 0)} disabled /></Field>
          ))}
        </div>
      </Card>
    </Drawer>
  );
}

function FieldInput({ f, s, value, error, onChange }: { f: ContentField; s: ContentSection; value: unknown; error?: string; onChange: (v: unknown) => void }) {
  const id = `f-${f.key}`;
  if (f.type === 'points') return <Field label={f.label} full><PointsEditor value={(value as Point[]) || []} onChange={onChange} /></Field>;
  if (f.type === 'image') return <Field label={f.label} full htmlFor={id}><ImageField id={id} value={str(value)} onChange={onChange} /></Field>;
  if (f.type === 'active') return <Field label={f.label}><Toggle checked={value === true} onChange={onChange} label={value ? 'Shown' : 'Hidden'} /></Field>;
  if (f.type === 'status') return (
    <Field label={f.label} htmlFor={id}>
      <Select id={id} value={str(value)} onChange={e => onChange(e.target.value)}>
        {s.statusValues!.map(v => <option key={v} value={v}>{v[0].toUpperCase() + v.slice(1)}</option>)}
      </Select>
    </Field>
  );
  if (f.type === 'color') return (
    <Field label={f.label} htmlFor={id}>
      <div className="ds-row" style={{ flexWrap: 'nowrap' }}>
        <input type="color" aria-label={f.label} value={/^#[0-9a-f]{6}$/i.test(str(value)) ? str(value) : '#DB0007'} onChange={e => onChange(e.target.value)} style={{ width: 46, height: 42, border: '1px solid var(--am-line)', borderRadius: 10, padding: 3, background: '#fff' }} />
        <Input id={id} value={str(value)} onChange={e => onChange(e.target.value)} placeholder="#DB0007" />
      </div>
    </Field>
  );
  return (
    <Field label={f.label} required={f.required} hint={f.hint} error={error} full={f.full} htmlFor={id}>
      {f.type === 'textarea'
        ? <Textarea id={id} value={str(value)} invalid={!!error} rows={f.key.startsWith('body') ? 10 : 4} onChange={e => onChange(e.target.value)} />
        : <Input id={id} type={f.type === 'number' ? 'number' : 'text'} min={f.type === 'number' ? 0 : undefined} value={str(value)} invalid={!!error} onChange={e => onChange(e.target.value)} />}
    </Field>
  );
}

function ImageField({ id, value, onChange }: { id: string; value: string; onChange: (v: string) => void }) {
  const ref = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);
  const upload = async (file?: File) => {
    if (!file) return;
    if (!file.type.startsWith('image/')) return toast.err('Choose an image file');
    setBusy(true);
    try {
      const fd = new FormData();
      fd.append('file', file);
      const r = await api<{ file_path: string }>('/api/admin/media/upload', { form: fd });
      onChange(window.location.origin + r.file_path);
      toast.ok('Image uploaded');
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(false); if (ref.current) ref.current.value = ''; }
  };
  return (
    <div className="ds-row" style={{ alignItems: 'flex-start', flexWrap: 'nowrap' }}>
      <div style={{ width: 132, aspectRatio: '4 / 3', borderRadius: 12, overflow: 'hidden', background: 'var(--am-indigo-soft)', flexShrink: 0, display: 'grid', placeItems: 'center' }}>
        {value ? <Image src={value} alt="" width={132} height={99} unoptimized style={{ width: '100%', height: '100%', objectFit: 'cover' }} /> : <span aria-hidden style={{ fontSize: 28 }}>🖼</span>}
      </div>
      <div className="ds-stack" style={{ gap: 8, flex: 1, minWidth: 0 }}>
        <Input id={id} value={value} onChange={e => onChange(e.target.value)} placeholder="https://… or upload" />
        <div className="ds-row">
          <input ref={ref} type="file" accept="image/*" hidden onChange={e => upload(e.target.files?.[0])} />
          <Button size="sm" variant="soft" loading={busy} onClick={() => ref.current?.click()}>Upload image</Button>
          {value && <Button size="sm" variant="ghost" onClick={() => onChange('')}>Remove</Button>}
        </div>
      </div>
    </div>
  );
}

function PointsEditor({ value, onChange }: { value: Point[]; onChange: (v: Point[]) => void }) {
  const upd = (i: number, k: keyof Point, v: string) => onChange(value.map((p, j) => (j === i ? { ...p, [k]: v } : p)));
  return (
    <div className="ds-stack" style={{ gap: 10 }}>
      {value.map((p, i) => (
        <div key={i} className="ds-row" style={{ alignItems: 'flex-start', flexWrap: 'nowrap', padding: 10, border: '1px solid var(--am-line)', borderRadius: 12 }}>
          <div className="ds-stack" style={{ gap: 6, flex: 1 }}>
            <Input aria-label={`Point ${i + 1} heading`} placeholder="Heading" value={p.heading} onChange={e => upd(i, 'heading', e.target.value)} />
            <Textarea aria-label={`Point ${i + 1} text`} placeholder="Text" rows={2} value={p.text} onChange={e => upd(i, 'text', e.target.value)} />
          </div>
          <Button size="sm" variant="icon" aria-label={`Remove point ${i + 1}`} onClick={() => onChange(value.filter((_, j) => j !== i))}>✕</Button>
        </div>
      ))}
      <div><Button size="sm" variant="soft" icon="+" onClick={() => onChange([...value, { heading: '', text: '' }])}>Add point</Button></div>
    </div>
  );
}
