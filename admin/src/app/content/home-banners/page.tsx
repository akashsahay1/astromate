'use client';

import { useCallback, useEffect, useState } from 'react';
import Image from 'next/image';
import AdminLayout from '@/components/admin/AdminLayout';
import { Hero, SectionHeader, Card, Button, Tag, Drawer, Field, Input, Select, Toggle, Empty, Spinner, confirm, toast, fmtDate, inr, type Tone } from '@/components/ds';
import { BannerImageField } from '@/components/admin/BannerImageEditor';
import { api, qs } from '@/lib/admin-api';
import { BANNER_SCREENS, DEFAULT_BANNER_SETTINGS, bannerStatus, pickBanner, targetLabel, type BannerSettings, type BannerTarget, type HomeBanner } from '@/lib/home-banners';

const STATUS_TONE: Record<string, Tone> = { Showing: 'success', Scheduled: 'gold', Ended: 'neutral', Default: 'info', Off: 'neutral' };
// Date inputs are India dates: a banner runs from 00:00 IST on its start date to 23:59 IST on its end date.
const toIstDay = (d: string | Date | null) => (d ? new Date(d).toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' }) : '');
const fromIstDay = (s: string, end: boolean) => (s ? new Date(`${s}T${end ? '23:59:59.999' : '00:00:00'}+05:30`).toISOString() : null);
const range = (b: HomeBanner) => b.is_default ? 'When nothing is scheduled'
  : !b.starts_at && !b.ends_at ? 'Always' : `${b.starts_at ? fmtDate(b.starts_at) : 'Now'} – ${b.ends_at ? fmtDate(b.ends_at) : 'no end'}`;

export default function HomeBannersPage() {
  const [rows, setRows] = useState<HomeBanner[]>([]);
  const [loading, setLoading] = useState(true);
  const [edit, setEdit] = useState<HomeBanner | null>(null); // id '' = new
  const [dragId, setDragId] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    try { setRows((await api<{ data: HomeBanner[] }>('/api/admin/home-banners')).data); } catch (e) { toast.err((e as Error).message); } finally { setLoading(false); }
  }, []);
  useEffect(() => { load(); }, [load]);

  const saveOrder = async (next: HomeBanner[]) => {
    setRows(next);
    try { await api('/api/admin/home-banners', { method: 'PATCH', body: { ids: next.map(r => r.id) } }); } catch (e) { toast.err((e as Error).message); load(); }
  };
  const moveTo = (id: string, to: number) => {
    const from = rows.findIndex(r => r.id === id);
    if (from < 0 || to < 0 || to >= rows.length || from === to) return;
    const next = [...rows];
    next.splice(to, 0, next.splice(from, 1)[0]);
    saveOrder(next);
  };
  const remove = async (b: HomeBanner) => {
    if (!(await confirm({ title: `Delete “${b.name}”?`, text: 'It stops showing in the app. This cannot be undone.', danger: true, confirmLabel: 'Delete' }))) return;
    try { await api(`/api/admin/home-banners/${b.id}`, { method: 'DELETE' }); toast.ok('Banner deleted'); setEdit(null); load(); } catch (e) { toast.err((e as Error).message); }
  };

  const now = pickBanner(rows);
  const scheduled = rows.filter(r => bannerStatus(r, rows) === 'Scheduled').length;

  return (
    <AdminLayout pageTitle="Home Banners">
      <div className="ds-stack">
        <Hero title="Home banners" kicker="App Home screen" subtitle="The top of the app's Home screen is one image. Tapping it opens the screen you choose. The app checks again on every pull to refresh."
          stats={[
            { label: 'Showing now', value: now ? now.banner.name : 'Nothing', icon: '📱', note: now ? (now.kind === 'default' ? 'Default banner' : 'Scheduled banner') : 'Add a default banner' , warn: !now },
            { label: 'Banners', value: rows.length, icon: '🖼' },
            { label: 'Scheduled', value: scheduled, icon: '🗓' },
          ]} />

        <SectionHeader icon="🖼" title="Banners" subtitle="Drag to reorder. If two banners' dates overlap, the higher one shows."
          actions={<Button variant="gold" icon="+" onClick={() => setEdit({ id: '', name: '', image_url: '', target: { type: 'screen', screen: 'free_kundli' }, starts_at: null, ends_at: null, sort: 0, active: true, is_default: false })}>New banner</Button>} />

        <Card flush>
          {loading ? <Spinner /> : rows.length === 0 ? (
            <Empty icon="🖼" title="No banners yet" text="Add a default banner so Home always has one." />
          ) : (
            <ul className="hb-list" aria-label="Banners, top wins">
              {rows.map((b, i) => {
                const st = bannerStatus(b, rows);
                return (
                  <li key={b.id} draggable onDragStart={() => setDragId(b.id)} onDragEnd={() => setDragId(null)}
                    onDragOver={e => e.preventDefault()} onDrop={e => { e.preventDefault(); if (dragId) moveTo(dragId, i); setDragId(null); }}
                    className={dragId === b.id ? 'is-drag' : undefined}>
                    <span className="hb-grip" aria-hidden title="Drag to reorder">⋮⋮</span>
                    <span className="ds-stack" style={{ gap: 2 }}>
                      <button type="button" className="hb-mv" aria-label={`Move ${b.name} up`} disabled={i === 0} onClick={() => moveTo(b.id, i - 1)}>▲</button>
                      <button type="button" className="hb-mv" aria-label={`Move ${b.name} down`} disabled={i === rows.length - 1} onClick={() => moveTo(b.id, i + 1)}>▼</button>
                    </span>
                    <Image src={b.image_url} alt="" width={62} height={41} unoptimized className="hb-thumb" />
                    <button type="button" className="hb-main" onClick={() => setEdit(b)}>
                      <strong>{b.name}</strong>
                      <small>Opens {targetLabel(b.target)} · {range(b)}</small>
                    </button>
                    <Tag tone={STATUS_TONE[st]} dot>{st}</Tag>
                    <Button size="sm" variant="soft" onClick={() => setEdit(b)}>Edit</Button>
                    <Button size="sm" variant="icon" aria-label={`Delete ${b.name}`} onClick={() => remove(b)}>🗑</Button>
                  </li>
                );
              })}
            </ul>
          )}
          <p className="hb-note">Which banner shows: if the customer&apos;s wallet is below the low-balance amount, the low-balance banner. Otherwise the banner whose dates include today; if two overlap, the higher one in this list. If none, the default banner.</p>
        </Card>

        <LowBalanceCard />
      </div>

      {edit && <BannerDrawer row={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); load(); }} onDelete={() => remove(edit)} />}
      <style>{PAGE_CSS}</style>
    </AdminLayout>
  );
}

function BannerDrawer({ row, onClose, onSaved, onDelete }: { row: HomeBanner; onClose: () => void; onSaved: () => void; onDelete: () => void }) {
  const isNew = !row.id;
  const [f, setF] = useState({ ...row, starts: toIstDay(row.starts_at), ends: toIstDay(row.ends_at) });
  const [saving, setSaving] = useState(false);
  const set = <K extends keyof typeof f>(k: K, v: (typeof f)[K]) => setF(x => ({ ...x, [k]: v }));
  const dateErr = f.starts && f.ends && f.ends < f.starts ? 'Ends must be on or after Starts' : null;

  const save = async () => {
    if (!f.image_url) return toast.err('Upload the banner image');
    if (dateErr) return toast.err(dateErr);
    setSaving(true);
    try {
      const body = { name: f.name, image_url: f.image_url, target: f.target, starts_at: fromIstDay(f.starts, false), ends_at: fromIstDay(f.ends, true), active: f.active, is_default: f.is_default };
      await api(isNew ? '/api/admin/home-banners' : `/api/admin/home-banners/${row.id}`, { method: isNew ? 'POST' : 'PUT', body });
      toast.ok(isNew ? 'Banner added' : 'Banner saved');
      onSaved();
    } catch (e) { toast.err((e as Error).message); } finally { setSaving(false); }
  };

  return (
    <Drawer width="wide" title={isNew ? 'New banner' : row.name} subtitle={isNew ? 'Home banners' : `Last updated ${fmtDate(row.updated_at ?? null, true)}`} onClose={onClose}
      footer={<>
        {!isNew && <Button variant="danger" onClick={onDelete}>Delete</Button>}
        <span className="ds-spacer" />
        <Button variant="ghost" onClick={onClose}>Cancel</Button>
        <Button loading={saving} onClick={save}>{isNew ? 'Add banner' : 'Save banner'}</Button>
      </>}>
      <Card>
        <div className="ds-form">
          <Field label="Banner name" hint="Only admins see this" full htmlFor="hb-name"><Input id="hb-name" value={f.name} maxLength={120} onChange={e => set('name', e.target.value)} placeholder="e.g. Ganesh Puja at home" /></Field>
          <Field label="Banner image" required full><BannerImageField value={f.image_url} onChange={v => set('image_url', v)} /></Field>
          <Field label="Tapping the banner opens" required full><TargetPicker value={f.target} onChange={v => set('target', v)} /></Field>
          <Field label="Starts" hint={f.is_default ? 'The default banner ignores dates' : 'Leave empty to start now'} htmlFor="hb-s"><Input id="hb-s" type="date" value={f.starts} onChange={e => set('starts', e.target.value)} /></Field>
          <Field label="Ends" hint="Leave empty for no end" error={dateErr} htmlFor="hb-e"><Input id="hb-e" type="date" value={f.ends} min={f.starts || undefined} invalid={!!dateErr} onChange={e => set('ends', e.target.value)} /></Field>
          <Field label="Status"><Toggle checked={f.active} onChange={v => set('active', v)} label={f.active ? 'Active' : 'Off'} /></Field>
          <Field label="Default banner" hint="Shows when nothing is scheduled. Only one banner can be the default."><Toggle checked={f.is_default} onChange={v => set('is_default', v)} label={f.is_default ? 'Default' : 'No'} /></Field>
        </div>
      </Card>
    </Drawer>
  );
}

const URL_OPT = '__url';
function TargetPicker({ value, onChange }: { value: BannerTarget; onChange: (t: BannerTarget) => void }) {
  const screen = value.type === 'screen' ? BANNER_SCREENS.find(s => s.value === value.screen) : undefined;
  const kind = screen?.needsId;
  const [q, setQ] = useState('');
  const [opts, setOpts] = useState<{ id: string; label: string }[]>([]);
  useEffect(() => {
    if (!kind) return;
    const t = setTimeout(() => api<{ data: { id: string; label: string }[] }>(`/api/admin/home-banners/targets?${qs({ type: kind, q })}`)
      .then(r => setOpts(r.data)).catch(e => toast.err((e as Error).message)), 250);
    return () => clearTimeout(t);
  }, [kind, q]);
  const cur = value.type === 'screen' ? value : null;
  const list = cur?.id && !opts.some(o => o.id === cur.id) ? [{ id: cur.id, label: cur.label || cur.id }, ...opts] : opts;

  return (
    <div className="ds-stack" style={{ gap: 8 }}>
      <Select aria-label="App screen" value={value.type === 'url' ? URL_OPT : value.screen}
        onChange={e => onChange(e.target.value === URL_OPT ? { type: 'url', url: '' } : { type: 'screen', screen: e.target.value })}>
        {BANNER_SCREENS.map(s => <option key={s.value} value={s.value}>{s.label}</option>)}
        <option value={URL_OPT}>A web link (https)</option>
      </Select>
      {value.type === 'url' && <Input aria-label="Web link" type="url" value={value.url} placeholder="https://…" onChange={e => onChange({ type: 'url', url: e.target.value })} />}
      {kind && cur && (
        <div className="ds-row" style={{ flexWrap: 'nowrap' }}>
          <Input aria-label={`Search ${kind}s`} value={q} placeholder={`Search ${kind}s by name`} onChange={e => setQ(e.target.value)} style={{ maxWidth: 220 }} />
          <Select aria-label={`Which ${kind}`} value={cur.id || ''} onChange={e => onChange({ type: 'screen', screen: cur.screen, id: e.target.value, label: list.find(o => o.id === e.target.value)?.label })}>
            <option value="">Choose a {kind}…</option>
            {list.map(o => <option key={o.id} value={o.id}>{o.label}</option>)}
          </Select>
        </div>
      )}
      <span className="ds-muted" style={{ fontSize: 12 }}>Any app screen, a puja or mantra, a product, an astrologer, or a web link.</span>
    </div>
  );
}

function LowBalanceCard() {
  const [s, setS] = useState<BannerSettings | null>(null);
  const [saving, setSaving] = useState(false);
  useEffect(() => { api<{ data: BannerSettings }>('/api/admin/home-banners/settings').then(r => setS(r.data)).catch(e => { toast.err((e as Error).message); setS(DEFAULT_BANNER_SETTINGS); }); }, []);
  if (!s) return <Card title="Low wallet balance"><Spinner /></Card>;
  const save = async () => {
    setSaving(true);
    try { await api('/api/admin/home-banners/settings', { method: 'PUT', body: s }); toast.ok('Low-balance banner saved'); } catch (e) { toast.err((e as Error).message); } finally { setSaving(false); }
  };
  return (
    <Card title="Low wallet balance" subtitle={`Customers with less than ${inr(s.low_balance_threshold)} in their wallet see this banner instead. Leave the image empty to turn it off.`}
      actions={<Button loading={saving} onClick={save}>Save</Button>}>
      <div className="ds-form">
        <Field label="Show when balance is below (₹)" htmlFor="hb-th"><Input id="hb-th" type="number" min={0} value={String(s.low_balance_threshold)} onChange={e => setS({ ...s, low_balance_threshold: Number(e.target.value) })} /></Field>
        <Field label="Opens"><TargetPicker value={s.low_balance_target} onChange={t => setS({ ...s, low_balance_target: t })} /></Field>
        <Field label="Banner image" full><BannerImageField value={s.low_balance_image_url} onChange={v => setS({ ...s, low_balance_image_url: v })} /></Field>
      </div>
    </Card>
  );
}

const PAGE_CSS = `
.hb-list { list-style: none; margin: 0; padding: 6px 0; }
.hb-list li { display: flex; align-items: center; gap: 12px; padding: 10px 16px; border-bottom: 1px solid var(--am-line); background: #fff; }
.hb-list li.is-drag { opacity: .45; }
.hb-grip { cursor: grab; color: var(--am-mute-2); letter-spacing: -2px; user-select: none; }
.hb-mv { border: 0; background: none; color: var(--am-mute); font-size: 9px; line-height: 1; padding: 2px 4px; cursor: pointer; border-radius: 4px; }
.hb-mv:hover:not(:disabled) { background: #FFF4D6; color: #171412; } .hb-mv:disabled { opacity: .3; cursor: default; }
.hb-thumb { width: 62px; aspect-ratio: 1080 / 706; object-fit: cover; border-radius: 8px; background: #E9E3DA; flex: none; }
.hb-main { flex: 1; min-width: 0; text-align: left; border: 0; background: none; padding: 0; cursor: pointer; display: flex; flex-direction: column; gap: 2px; font: inherit; color: inherit; }
.hb-main strong { color: var(--am-ink); } .hb-main small { color: var(--am-mute); font-size: 12px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.hb-note { margin: 0; padding: 12px 16px; font-size: 12.5px; color: var(--am-ink-2); background: #FFF8E6; border-top: 1px solid #FCE7A8; }
@media (max-width: 640px) { .hb-list li { flex-wrap: wrap; } .hb-grip { display: none; } }
`;
