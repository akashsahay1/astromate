'use client';

// Astromate admin design system (client design, no Bootstrap). Styles: src/styles/ds.css
import Link from 'next/link';
import Image from 'next/image';
import React, { useEffect, useState } from 'react';
import { flushSync } from 'react-dom';
import { createRoot } from 'react-dom/client';
import Swal from 'sweetalert2';

const cx = (...c: (string | false | null | undefined)[]) => c.filter(Boolean).join(' ');

/* ---------------- Hero ---------------- */
export type HeroStat = { label: string; value: React.ReactNode; icon?: string; note?: string; warn?: boolean };
export function Hero({ title, subtitle, kicker, stats, periods, period, onPeriod }: {
  title?: string; subtitle?: string; kicker?: string; stats?: HeroStat[];
  periods?: string[]; period?: string; onPeriod?: (p: string) => void;
}) {
  const today = new Date().toLocaleDateString('en-IN', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' });
  return (
    <section className="ds-hero">
      <div className="ds-hero-top">
        <div>
          <div className="ds-hero-kicker"><i aria-hidden /> {kicker ?? `Live dashboard · ${today}`}</div>
          {title && <h2>{title}</h2>}
          {subtitle && <p>{subtitle}</p>}
        </div>
        {periods && (
          <div className="ds-periods" role="tablist">
            {periods.map(p => (
              <button key={p} type="button" role="tab" aria-selected={p === period} className={cx(p === period && 'is-on')} onClick={() => onPeriod?.(p)}>{p}</button>
            ))}
          </div>
        )}
      </div>
      {!!stats?.length && (
        <div className="ds-hero-stats">
          {stats.map(s => (
            <div key={s.label} className="ds-hero-stat">
              <div className="ds-hero-stat-top"><span>{s.label}</span>{s.icon && <span aria-hidden>{s.icon}</span>}</div>
              <strong>{s.value}</strong>
              {s.note && <small className={cx(s.warn && 'is-warn')}>{s.note}</small>}
            </div>
          ))}
        </div>
      )}
    </section>
  );
}

/* ---------------- Section header ---------------- */
export function SectionHeader({ icon, title, subtitle, actions }: { icon?: string; title: string; subtitle?: string; actions?: React.ReactNode }) {
  return (
    <div className="ds-section">
      <div>
        <h3>{icon && <span className="ds-section-icon" aria-hidden>{icon}</span>}{title}</h3>
        {subtitle && <p>{subtitle}</p>}
      </div>
      {actions && <div className="ds-row">{actions}</div>}
    </div>
  );
}

/* ---------------- Lavender count cards ---------------- */
export type MiniStat = { label: string; value: React.ReactNode; icon?: string; note?: string; key?: string };
export function MiniStats({ items, active, onSelect }: { items: MiniStat[]; active?: string; onSelect?: (key: string) => void }) {
  return (
    <div className="ds-mini">
      {items.map(s => {
        const inner = (
          <>
            <div className="ds-mini-top"><span>{s.label}</span>{s.icon && <span aria-hidden>{s.icon}</span>}</div>
            <strong>{s.value}</strong>
            {s.note && <small>{s.note}</small>}
          </>
        );
        return onSelect ? (
          <button key={s.label} type="button" className={cx('ds-mini-item', active === (s.key ?? s.label) && 'is-on')} onClick={() => onSelect(s.key ?? s.label)}>{inner}</button>
        ) : (
          <div key={s.label} className="ds-mini-item">{inner}</div>
        );
      })}
    </div>
  );
}

/* ---------------- Card ---------------- */
export function Card({ title, subtitle, actions, children, flush, className }: {
  title?: React.ReactNode; subtitle?: string; actions?: React.ReactNode; children: React.ReactNode; flush?: boolean; className?: string;
}) {
  return (
    <section className={cx('ds-card', className)}>
      {(title || actions) && (
        <header className="ds-card-head">
          <div>{title && <h4>{title}</h4>}{subtitle && <p>{subtitle}</p>}</div>
          {actions && <div className="ds-row" style={{ marginLeft: 'auto' }}>{actions}</div>}
        </header>
      )}
      <div className={cx('ds-card-body', flush && 'is-flush')}>{children}</div>
    </section>
  );
}

/* ---------------- Buttons ---------------- */
type BtnVariant = 'primary' | 'gold' | 'ghost' | 'soft' | 'danger' | 'success' | 'icon';
type BtnProps = {
  variant?: BtnVariant; size?: 'sm' | 'md' | 'lg'; block?: boolean; loading?: boolean; icon?: React.ReactNode; href?: string;
} & React.ButtonHTMLAttributes<HTMLButtonElement>;
export function Button({ variant = 'primary', size = 'md', block, loading, icon, href, children, className, ...rest }: BtnProps) {
  const cls = cx('ds-btn', `ds-btn-${variant}`, size === 'sm' && 'is-sm', size === 'lg' && 'is-lg', block && 'is-block', className);
  const content = <>{loading ? <span className="ds-spin" aria-hidden /> : icon}{children}</>;
  if (href) return <Link href={href} className={cls} title={rest.title} aria-label={rest['aria-label']}>{content}</Link>;
  return <button type="button" className={cls} disabled={loading || rest.disabled} {...rest}>{content}</button>;
}

/* ---------------- Tag / status pill ---------------- */
export type Tone = 'indigo' | 'success' | 'danger' | 'warning' | 'info' | 'neutral' | 'gold';
export function Tag({ tone = 'indigo', dot, children }: { tone?: Tone; dot?: boolean; children: React.ReactNode }) {
  return <span className={`ds-tag ds-tag-${tone}`}>{dot && <span className="ds-dot" aria-hidden />}{children}</span>;
}
/** Maps common account/order/session statuses to a tone. */
export function StatusTag({ status }: { status?: string | null }) {
  const s = (status || 'unknown').toLowerCase();
  const tone: Tone =
    ['active', 'verified', 'completed', 'paid', 'delivered', 'success', 'approved', 'published'].includes(s) ? 'success'
      : ['banned', 'rejected', 'failed', 'cancelled', 'deleted', 'suspended', 'refunded'].includes(s) ? 'danger'
        : ['pending', 'pending_verification', 'unverified', 'processing', 'draft', 'assigned'].includes(s) ? 'warning'
          : ['inactive', 'offline', 'hidden'].includes(s) ? 'neutral' : 'info';
  return <Tag tone={tone} dot>{s.replace(/_/g, ' ').replace(/^\w/, c => c.toUpperCase())}</Tag>;
}

/* ---------------- Avatar / person ---------------- */
const AVATAR_COLORS = ['#DB0007', '#8b85d6', '#c9a227', '#5b6fd6', '#b65b8f', '#4f8a8b', '#a0a3b8', '#7c5cbf'];
export function Avatar({ name, src, size = 36, status }: { name?: string; src?: string | null; size?: number; status?: 'online' | 'offline' }) {
  const n = (name || '?').trim();
  const initials = n.split(/\s+/).map(p => p[0]).join('').slice(0, 2).toUpperCase();
  const color = AVATAR_COLORS[n.charCodeAt(0) % AVATAR_COLORS.length];
  const [broken, setBroken] = useState(false);
  return (
    <span className="ds-avatar" style={{ width: size, height: size, background: color, fontSize: size * 0.36 }}>
      {src && !broken ? <Image src={src} alt="" width={size} height={size} unoptimized onError={() => setBroken(true)} /> : initials}
      {status && <span className="ds-avatar-status" style={{ background: status === 'online' ? '#22c55e' : '#9ca3af' }} aria-label={status} />}
    </span>
  );
}
export function Person({ name, sub, src, status, size = 36 }: { name?: string; sub?: React.ReactNode; src?: string | null; status?: 'online' | 'offline'; size?: number }) {
  return (
    <span className="ds-person">
      <Avatar name={name} src={src} status={status} size={size} />
      <span className="ds-person-text"><strong>{name || '—'}</strong>{sub && <span>{sub}</span>}</span>
    </span>
  );
}

/* ---------------- Toolbar ---------------- */
export function SearchBox({ value, onChange, placeholder = 'Search…', onSubmit }: { value: string; onChange: (v: string) => void; placeholder?: string; onSubmit?: () => void }) {
  return (
    <form className="ds-search" role="search" onSubmit={e => { e.preventDefault(); onSubmit?.(); }}>
      <span aria-hidden>🔍</span>
      <input value={value} onChange={e => onChange(e.target.value)} placeholder={placeholder} aria-label={placeholder} />
      {value && <button type="button" className="ds-btn ds-btn-icon is-sm" style={{ width: 26, height: 26, border: 0 }} onClick={() => onChange('')} aria-label="Clear search">✕</button>}
    </form>
  );
}
export function Pills<T extends string>({ options, value, onChange }: { options: { value: T; label: string; count?: number }[]; value: T; onChange: (v: T) => void }) {
  return (
    <div className="ds-pills" role="tablist">
      {options.map(o => (
        <button key={o.value} type="button" role="tab" aria-selected={o.value === value} className={cx('ds-pill-btn', o.value === value && 'is-on')} onClick={() => onChange(o.value)}>
          {o.label}{o.count !== undefined && <span className="ds-count">{o.count}</span>}
        </button>
      ))}
    </div>
  );
}
export function Toolbar({ children }: { children: React.ReactNode }) {
  return <div className="ds-toolbar">{children}</div>;
}

/* ---------------- Table ---------------- */
export type Column<T> = {
  key: string; header: React.ReactNode; render?: (row: T) => React.ReactNode; align?: 'left' | 'right' | 'center'; width?: number | string; sortable?: boolean;
};
export function DataTable<T>({ columns, rows, rowKey, loading, empty, onRowClick, sort, onSort, selectable, selected, onSelect }: {
  columns: Column<T>[]; rows: T[]; rowKey: (r: T) => string; loading?: boolean;
  empty?: { icon?: string; title: string; text?: string; action?: React.ReactNode };
  onRowClick?: (r: T) => void; sort?: { key: string; dir: 'asc' | 'desc' }; onSort?: (key: string) => void;
  selectable?: boolean; selected?: string[]; onSelect?: (ids: string[]) => void;
}) {
  const allIds = rows.map(rowKey);
  const allOn = selectable && allIds.length > 0 && allIds.every(id => selected?.includes(id));
  const span = columns.length + (selectable ? 1 : 0) + (onRowClick ? 1 : 0);
  return (
    <div className="ds-table-wrap">
      <table className="ds-table">
        <thead>
          <tr>
            {selectable && <th style={{ width: 40 }}><input type="checkbox" className="ds-check" aria-label="Select all" checked={!!allOn} onChange={() => onSelect?.(allOn ? [] : allIds)} /></th>}
            {columns.map(c => (
              <th key={c.key} style={{ width: c.width }} className={cx(c.align === 'right' && 'is-right', c.align === 'center' && 'is-center', c.sortable && 'is-sortable')}
                onClick={c.sortable ? () => onSort?.(c.key) : undefined} aria-sort={sort?.key === c.key ? (sort.dir === 'asc' ? 'ascending' : 'descending') : undefined}>
                {c.header}{c.sortable && sort?.key === c.key && (sort.dir === 'asc' ? ' ↑' : ' ↓')}
              </th>
            ))}
            {onRowClick && <th style={{ width: 32 }} aria-hidden />}
          </tr>
        </thead>
        <tbody>
          {loading ? (
            <tr className="ds-loading-row"><td colSpan={span}><span className="ds-spin" aria-hidden /> Loading…</td></tr>
          ) : rows.length === 0 ? (
            <tr><td colSpan={span}>
              <div className="ds-empty">
                <div className="ds-empty-icon" aria-hidden>{empty?.icon ?? '🗂'}</div>
                <h5>{empty?.title ?? 'Nothing here yet'}</h5>
                {empty?.text && <p>{empty.text}</p>}
                {empty?.action}
              </div>
            </td></tr>
          ) : rows.map(r => {
            const id = rowKey(r);
            const on = selected?.includes(id);
            return (
              <tr key={id} className={cx(onRowClick && 'is-clickable', on && 'is-selected')} onClick={onRowClick ? () => onRowClick(r) : undefined}>
                {selectable && (
                  <td onClick={e => e.stopPropagation()}>
                    <input type="checkbox" className="ds-check" aria-label="Select row" checked={!!on}
                      onChange={() => onSelect?.(on ? (selected || []).filter(x => x !== id) : [...(selected || []), id])} />
                  </td>
                )}
                {columns.map(c => (
                  <td key={c.key} className={cx(c.align === 'right' && 'is-right', c.align === 'center' && 'is-center')}>
                    {c.render ? c.render(r) : String((r as Record<string, unknown>)[c.key] ?? '—')}
                  </td>
                ))}
                {onRowClick && <td className="ds-chev" aria-hidden>›</td>}
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

export function Pager({ page, totalPages, total, pageSize, onPage, onPageSize }: {
  page: number; totalPages: number; total?: number; pageSize?: number; onPage: (p: number) => void; onPageSize?: (n: number) => void;
}) {
  if (totalPages <= 1 && !onPageSize) return null;
  const pages: number[] = [];
  const from = Math.max(1, Math.min(page - 2, totalPages - 4));
  for (let p = from; p <= Math.min(totalPages, from + 4); p++) pages.push(p);
  return (
    <nav className="ds-pager" aria-label="Pagination">
      {total !== undefined && <span>{total.toLocaleString('en-IN')} total</span>}
      {onPageSize && (
        <label className="ds-row" style={{ gap: 6 }}>Show
          <select value={pageSize} onChange={e => onPageSize(Number(e.target.value))}>{[10, 20, 30, 50, 100].map(n => <option key={n}>{n}</option>)}</select>
        </label>
      )}
      <div className="ds-pager-pages">
        <button type="button" disabled={page <= 1} onClick={() => onPage(page - 1)} aria-label="Previous page">‹</button>
        {pages.map(p => <button key={p} type="button" className={cx(p === page && 'is-on')} aria-current={p === page ? 'page' : undefined} onClick={() => onPage(p)}>{p}</button>)}
        <button type="button" disabled={page >= totalPages} onClick={() => onPage(page + 1)} aria-label="Next page">›</button>
      </div>
    </nav>
  );
}

/* ---------------- Form fields ---------------- */
export function Field({ label, required, hint, error, full, children, htmlFor }: {
  label?: string; required?: boolean; hint?: string; error?: string | null; full?: boolean; children: React.ReactNode; htmlFor?: string;
}) {
  return (
    <div className={cx('ds-field', full && 'is-full')}>
      {label && <label className="ds-label" htmlFor={htmlFor}>{label}{required && <span className="req">*</span>}</label>}
      {children}
      {error ? <span className="ds-error" role="alert">{error}</span> : hint && <span className="ds-hint">{hint}</span>}
    </div>
  );
}
export const Input = React.forwardRef<HTMLInputElement, React.InputHTMLAttributes<HTMLInputElement> & { invalid?: boolean }>(
  function Input({ className, invalid, ...p }, ref) { return <input ref={ref} className={cx('ds-input', invalid && 'is-invalid', className)} {...p} />; });
export function Select({ className, invalid, children, ...p }: React.SelectHTMLAttributes<HTMLSelectElement> & { invalid?: boolean }) {
  return <select className={cx('ds-select', invalid && 'is-invalid', className)} {...p}>{children}</select>;
}
export function Textarea({ className, invalid, ...p }: React.TextareaHTMLAttributes<HTMLTextAreaElement> & { invalid?: boolean }) {
  return <textarea className={cx('ds-textarea', invalid && 'is-invalid', className)} {...p} />;
}
export function Toggle({ checked, onChange, label, disabled }: { checked: boolean; onChange: (v: boolean) => void; label?: React.ReactNode; disabled?: boolean }) {
  return (
    <label className="ds-toggle">
      <input type="checkbox" checked={checked} disabled={disabled} onChange={e => onChange(e.target.checked)} />
      <span className="ds-toggle-track" aria-hidden />{label}
    </label>
  );
}
/** Multi-select chips from a fixed list. */
export function ChipSelect({ options, value, onChange }: { options: string[]; value: string[]; onChange: (v: string[]) => void }) {
  return (
    <div className="ds-chips">
      {options.map(o => {
        const on = value.includes(o);
        return <button key={o} type="button" className={cx('ds-chip', on && 'is-on')} aria-pressed={on} onClick={() => onChange(on ? value.filter(x => x !== o) : [...value, o])}>{o}</button>;
      })}
    </div>
  );
}
/** Free-text chips (type + Enter). */
export function ChipInput({ value, onChange, placeholder }: { value: string[]; onChange: (v: string[]) => void; placeholder?: string }) {
  const [t, setT] = useState('');
  const add = () => { const v = t.trim(); if (v && !value.includes(v)) onChange([...value, v]); setT(''); };
  return (
    <div className="ds-stack" style={{ gap: 8 }}>
      <Input value={t} placeholder={placeholder} onChange={e => setT(e.target.value)} onKeyDown={e => { if (e.key === 'Enter') { e.preventDefault(); add(); } }} onBlur={add} />
      {value.length > 0 && <div className="ds-chips">{value.map(v => <span key={v} className="ds-chip is-on">{v}<button type="button" aria-label={`Remove ${v}`} onClick={() => onChange(value.filter(x => x !== v))}>×</button></span>)}</div>}
    </div>
  );
}

/* ---------------- Tabs ---------------- */
export function Tabs<T extends string>({ tabs, value, onChange }: { tabs: { value: T; label: React.ReactNode }[]; value: T; onChange: (v: T) => void }) {
  return (
    <div className="ds-tabs" role="tablist">
      {tabs.map(t => <button key={t.value} type="button" role="tab" aria-selected={t.value === value} className={cx('ds-tab', t.value === value && 'is-on')} onClick={() => onChange(t.value)}>{t.label}</button>)}
    </div>
  );
}

/* ---------------- Key/value ---------------- */
export function KV({ rows, stacked }: { rows: [React.ReactNode, React.ReactNode][]; stacked?: boolean }) {
  return (
    <div className="ds-kv">
      {rows.map(([k, v], i) => stacked
        ? <div key={i} className="ds-kv-stack"><span>{k}</span><strong>{v ?? '—'}</strong></div>
        : <div key={i} className="ds-kv-row"><span>{k}</span><strong>{v ?? '—'}</strong></div>)}
    </div>
  );
}

/* ---------------- Overlays ---------------- */
function useEscape(onClose: () => void) {
  useEffect(() => {
    const h = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); };
    document.addEventListener('keydown', h);
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => { document.removeEventListener('keydown', h); document.body.style.overflow = prev; };
  }, [onClose]);
}
export function Modal({ title, subtitle, icon, onClose, children, footer, large }: {
  title: string; subtitle?: string; icon?: string; onClose: () => void; children: React.ReactNode; footer?: React.ReactNode; large?: boolean;
}) {
  useEscape(onClose);
  return (
    <div className="ds-overlay" onMouseDown={e => { if (e.target === e.currentTarget) onClose(); }}>
      <div className={cx('ds-modal', large && 'is-lg')} role="dialog" aria-modal="true" aria-label={title}>
        <header className="ds-modal-head">
          {icon && <span className="ds-modal-icon" aria-hidden>{icon}</span>}
          <div><h3>{title}</h3>{subtitle && <p>{subtitle}</p>}</div>
          <button type="button" className="ds-modal-close" onClick={onClose} aria-label="Close">✕</button>
        </header>
        <div className="ds-modal-body">{children}</div>
        {footer && <footer className="ds-modal-foot">{footer}</footer>}
      </div>
    </div>
  );
}
export function Drawer({ title, subtitle, onClose, children, footer, width = 'normal', headerExtra }: {
  title: React.ReactNode; subtitle?: React.ReactNode; onClose: () => void; children: React.ReactNode; footer?: React.ReactNode;
  width?: 'normal' | 'wide' | 'full'; headerExtra?: React.ReactNode;
}) {
  useEscape(onClose);
  return (
    <div className="ds-drawer-wrap" onMouseDown={e => { if (e.target === e.currentTarget) onClose(); }}>
      <aside className={cx('ds-drawer', width === 'wide' && 'is-wide', width === 'full' && 'is-full')} role="dialog" aria-modal="true">
        <header className="ds-drawer-head">
          <button type="button" className="ds-btn ds-btn-icon" onClick={onClose} aria-label="Close">←</button>
          <div style={{ minWidth: 0 }}><h3>{title}</h3>{subtitle && <p>{subtitle}</p>}</div>
          <div className="ds-row" style={{ marginLeft: 'auto' }}>{headerExtra}</div>
        </header>
        <div className="ds-drawer-body">{children}</div>
        {footer && <footer className="ds-drawer-foot">{footer}</footer>}
      </aside>
    </div>
  );
}

/* ---------------- Pop-ups (SweetAlert2) ---------------- */
// Every admin message and confirmation is a centred SweetAlert2 pop-up, styled with the ds buttons.
const swalClass = (danger?: boolean) => ({
  container: 'ds-swal-wrap', popup: 'ds-swal', actions: 'ds-swal-actions', input: 'ds-input',
  confirmButton: cx('ds-btn', danger ? 'ds-btn-danger' : 'ds-btn-primary'), cancelButton: 'ds-btn ds-btn-ghost',
});
/** Rich text (JSX) is rendered into a node for the pop-up body; plain strings pass through. */
function popupBody(t?: React.ReactNode): { html?: HTMLElement; text?: string; unmount?: () => void } {
  if (t === undefined || t === null || t === false) return {};
  if (typeof t === 'string' || typeof t === 'number') return { text: String(t) };
  const el = document.createElement('div');
  const root = createRoot(el);
  flushSync(() => root.render(<>{t}</>));
  return { html: el, unmount: () => root.unmount() };
}

type ConfirmOpts = { title: string; text?: React.ReactNode; confirmLabel?: string; danger?: boolean; requireText?: string; reasonLabel?: string };
/** Resolves to the typed text ('ok' when there's no input), or false if cancelled. */
async function ask(o: ConfirmOpts): Promise<string | false> {
  const body = popupBody(o.text);
  const input = o.reasonLabel ? 'textarea' as const : o.requireText ? 'text' as const : undefined;
  const r = await Swal.fire({
    title: o.title, ...body, icon: o.danger ? 'warning' : 'question', iconColor: o.danger ? undefined : '#DB0007',
    input, inputLabel: o.reasonLabel ?? (o.requireText ? `Type ${o.requireText} to confirm` : undefined),
    inputValidator: v => o.reasonLabel ? (v.trim().length < 5 ? 'At least 5 characters. The user sees this.' : null)
      : o.requireText && v.trim() !== o.requireText ? `Type ${o.requireText} exactly` : null,
    showCancelButton: true, confirmButtonText: o.confirmLabel ?? 'Confirm', cancelButtonText: 'Cancel', reverseButtons: true,
    focusCancel: !!o.danger, buttonsStyling: false, customClass: swalClass(o.danger), didDestroy: body.unmount,
  });
  return r.isConfirmed ? (input ? String(r.value).trim() : 'ok') : false;
}
/** `if (await confirm({...})) …` */
export async function confirm(o: ConfirmOpts): Promise<boolean> {
  return (await ask(o)) !== false;
}
/** Like confirm(), but the admin must type a reason (min 5 chars). Resolves to the reason, or null if cancelled. */
export async function askReason(o: ConfirmOpts & { reasonLabel: string }): Promise<string | null> {
  const r = await ask(o);
  return r || null;
}
/** Short messages are the pop-up title; long ones go in the body under a generic title. */
const short = (text: string, fallback: string) => (text.length <= 70 ? { title: text } : { title: fallback, text });
/** Messages: `toast.ok('Saved')` closes itself after a few seconds; `toast.err('Failed')` waits for OK. */
export const toast = {
  ok: (text: string) => { void Swal.fire({ icon: 'success', ...short(text, 'Done'), timer: 2500, timerProgressBar: true, confirmButtonText: 'OK', buttonsStyling: false, customClass: swalClass() }); },
  err: (text: string) => { void Swal.fire({ icon: 'error', ...short(text, 'Please check'), confirmButtonText: 'OK', buttonsStyling: false, customClass: swalClass() }); },
};

/* ---------------- Tiles (product-style grid) ---------------- */
export function Tile({ image, badge, title, children, actions }: { image?: string | null; badge?: React.ReactNode; title: string; children?: React.ReactNode; actions?: React.ReactNode }) {
  return (
    <article className="ds-tile">
      <div className="ds-tile-media">{image ? <Image src={image} alt="" width={320} height={240} unoptimized /> : <div style={{ height: '100%', display: 'grid', placeItems: 'center', fontSize: 34 }} aria-hidden>🪔</div>}{badge}</div>
      <div className="ds-tile-body"><h5>{title}</h5>{children}</div>
      {actions && <div className="ds-tile-foot">{actions}</div>}
    </article>
  );
}

/* ---------------- Misc ---------------- */
export function Empty({ icon = '🗂', title, text, action }: { icon?: string; title: string; text?: string; action?: React.ReactNode }) {
  return <div className="ds-empty"><div className="ds-empty-icon" aria-hidden>{icon}</div><h5>{title}</h5>{text && <p>{text}</p>}{action}</div>;
}
export function Spinner({ label = 'Loading…' }: { label?: string }) {
  return <div className="ds-empty"><span className="ds-spin" aria-hidden /> {label}</div>;
}
export const inr = (n?: number | null) => {
  const v = Number(n || 0);
  return '₹' + (v >= 10000000 ? `${(v / 10000000).toFixed(1)}Cr` : v >= 100000 ? `${(v / 100000).toFixed(1)}L` : Math.round(v).toLocaleString('en-IN'));
};
export const fmtDate = (d?: string | Date | null, withTime = false) => {
  if (!d) return '—';
  const x = new Date(d);
  if (isNaN(x.getTime())) return '—';
  return x.toLocaleDateString('en-IN', { day: '2-digit', month: 'short', year: 'numeric', ...(withTime && { hour: '2-digit', minute: '2-digit' }) });
};
/** CSV download from rows (the design's "Excel" button). */
export function downloadCsv(filename: string, headers: string[], rows: (string | number | null | undefined)[][]) {
  const esc = (v: unknown) => `"${String(v ?? '').replace(/"/g, '""')}"`;
  const csv = [headers.map(esc).join(','), ...rows.map(r => r.map(esc).join(','))].join('\n');
  const url = URL.createObjectURL(new Blob(['﻿' + csv], { type: 'text/csv;charset=utf-8' }));
  const a = Object.assign(document.createElement('a'), { href: url, download: filename });
  a.click();
  URL.revokeObjectURL(url);
}
