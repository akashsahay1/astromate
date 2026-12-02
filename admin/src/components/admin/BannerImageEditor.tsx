'use client';

// Home banner image: pick a file, crop/zoom it to exactly 1080 × 706 with a live phone preview, upload the result.
import React, { useEffect, useRef, useState } from 'react';
import Image from 'next/image';
import { Button, toast } from '@/components/ds';
import { api } from '@/lib/admin-api';

const W = 1080, H = 706; // same shape as the app's banner (375 × 245)
const TOP_BAND = 37, BOTTOM_BAND = 11; // % of height: under name/wallet/cart chips, under the card sheet
const FILL = '#E9E3DA'; // neutral letterbox colour
const clamp = (v: number, a: number, b: number) => Math.min(b, Math.max(a, v));

type View = { z: number; px: number; py: number }; // z: % of "just covers"; px/py: background-position %

function geometry(natW: number, natH: number, z: number) {
  const cover = Math.max(W / natW, H / natH), fit = Math.min(W / natW, H / natH);
  const scale = Math.max(fit, cover * z / 100);
  return { w: natW * scale, h: natH * scale, fitZ: 100 * fit / cover };
}
function bgStyle(src: string, natW: number, natH: number, v: View): React.CSSProperties {
  const { w, h } = geometry(natW, natH, v.z);
  return { backgroundColor: FILL, backgroundImage: `url(${src})`, backgroundRepeat: 'no-repeat', backgroundSize: `${(w / W) * 100}% ${(h / H) * 100}%`, backgroundPosition: `${v.px}% ${v.py}%` };
}
function hasAlpha(img: HTMLImageElement) {
  const c = document.createElement('canvas');
  const k = Math.min(1, 256 / Math.max(img.naturalWidth, img.naturalHeight));
  c.width = Math.max(1, Math.round(img.naturalWidth * k)); c.height = Math.max(1, Math.round(img.naturalHeight * k));
  const ctx = c.getContext('2d')!;
  ctx.drawImage(img, 0, 0, c.width, c.height);
  const d = ctx.getImageData(0, 0, c.width, c.height).data;
  for (let i = 3; i < d.length; i += 4) if (d[i] < 250) return true;
  return false;
}

/** Image field: thumbnail + Upload; a chosen file opens the crop editor inline. `onChange` gets the uploaded /uploads/… path. */
export function BannerImageField({ value, onChange }: { value: string; onChange: (url: string) => void }) {
  const ref = useRef<HTMLInputElement>(null);
  const [file, setFile] = useState<{ src: string; type: string; name: string } | null>(null);
  const choose = (f?: File) => {
    if (ref.current) ref.current.value = '';
    if (!f) return;
    if (!/^image\/(png|jpe?g|webp|gif)$/.test(f.type)) return toast.err('Choose a PNG, JPG, WebP or GIF image');
    if (f.size > 20 * 1024 * 1024) return toast.err('That image is over 20 MB');
    setFile({ src: URL.createObjectURL(f), type: f.type, name: f.name });
  };
  useEffect(() => () => { if (file) URL.revokeObjectURL(file.src); }, [file]);
  const input = <input ref={ref} type="file" accept="image/png,image/jpeg,image/webp,image/gif" hidden onChange={e => choose(e.target.files?.[0])} />;

  if (file) return (
    <>{input}<CropEditor key={file.src} src={file.src} type={file.type} onReplace={() => ref.current?.click()} onCancel={() => setFile(null)}
      onDone={url => { onChange(url); setFile(null); }} /></>
  );
  return (
    <div className="ds-row" style={{ alignItems: 'flex-start', flexWrap: 'nowrap' }}>
      {input}
      <div style={{ width: 150, aspectRatio: `${W} / ${H}`, borderRadius: 12, overflow: 'hidden', background: FILL, flexShrink: 0, display: 'grid', placeItems: 'center' }}>
        {value ? <Image src={value} alt="Banner" width={150} height={98} unoptimized style={{ width: '100%', height: '100%', objectFit: 'cover' }} /> : <span aria-hidden style={{ fontSize: 28 }}>🖼</span>}
      </div>
      <div className="ds-stack" style={{ gap: 8, flex: 1, minWidth: 0 }}>
        <span className="ds-muted" style={{ fontSize: 12.5 }}>Upload any size (PNG, JPG, WebP or GIF). You crop and zoom it to the banner shape ({W} × {H}) before it is saved. The whole image is tappable.</span>
        <div className="ds-row">
          <Button size="sm" variant="soft" onClick={() => ref.current?.click()}>{value ? 'Replace image' : 'Upload image'}</Button>
          {value && <Button size="sm" variant="ghost" onClick={() => onChange('')}>Remove</Button>}
        </div>
      </div>
    </div>
  );
}

function CropEditor({ src, type, onDone, onCancel, onReplace }: { src: string; type: string; onDone: (url: string) => void; onCancel: () => void; onReplace: () => void }) {
  const [img, setImg] = useState<HTMLImageElement | null>(null);
  const [v, setV] = useState<View>({ z: 100, px: 50, py: 50 });
  const [busy, setBusy] = useState(false);
  const box = useRef<HTMLDivElement>(null);
  const drag = useRef<{ x: number; y: number; px: number; py: number } | null>(null);

  useEffect(() => {
    const i = new window.Image();
    i.onload = () => setImg(i);
    i.onerror = () => { toast.err('That image could not be opened'); onCancel(); };
    i.src = src;
  // eslint-disable-next-line react-hooks/exhaustive-deps -- load once per file; onCancel is an inline callback
  }, [src]);

  if (!img) return <div className="ds-muted" style={{ padding: 20 }}><span className="ds-spin" aria-hidden /> Opening image…</div>;
  const natW = img.naturalWidth, natH = img.naturalHeight;
  const g = geometry(natW, natH, v.z);
  const style = bgStyle(src, natW, natH, v);

  // CSS background-position: offset = (frame - image) * p%. Drag moves the picture with the pointer.
  const move = (dxPx: number, dyPx: number, rect: DOMRect) => {
    const ox = rect.width - (g.w / W) * rect.width, oy = rect.height - (g.h / H) * rect.height;
    setV(s => ({ ...s, px: Math.abs(ox) < 1 ? s.px : clamp(drag.current!.px + (dxPx / ox) * 100, 0, 100), py: Math.abs(oy) < 1 ? s.py : clamp(drag.current!.py + (dyPx / oy) * 100, 0, 100) }));
  };
  const onKey = (e: React.KeyboardEvent) => {
    const d = ({ ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] } as Record<string, number[]>)[e.key];
    if (!d) return;
    e.preventDefault();
    const step = e.shiftKey ? 10 : 2;
    setV(s => ({ ...s, px: clamp(s.px + d[0] * step, 0, 100), py: clamp(s.py + d[1] * step, 0, 100) }));
  };

  const save = async () => {
    setBusy(true);
    try {
      const png = type !== 'image/jpeg' && hasAlpha(img);
      const c = document.createElement('canvas');
      c.width = W; c.height = H;
      const ctx = c.getContext('2d')!;
      if (!png) { ctx.fillStyle = FILL; ctx.fillRect(0, 0, W, H); }
      ctx.imageSmoothingQuality = 'high';
      ctx.drawImage(img, (W - g.w) * v.px / 100, (H - g.h) * v.py / 100, g.w, g.h);
      const blob = await new Promise<Blob | null>(r => c.toBlob(r, png ? 'image/png' : 'image/jpeg', 0.85));
      if (!blob) throw new Error('Could not prepare the image');
      const fd = new FormData();
      fd.append('file', new File([blob], png ? 'banner.png' : 'banner.jpg', { type: blob.type }));
      const r = await api<{ file_path: string }>('/api/admin/media/upload', { form: fd });
      toast.ok('Banner image uploaded');
      onDone(r.file_path);
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(false); }
  };

  const band = (pos: 'top' | 'bottom', h: number): React.CSSProperties => ({
    position: 'absolute', left: 0, right: 0, [pos]: 0, height: `${h}%`, background: 'rgba(23,20,18,.45)',
    [pos === 'top' ? 'borderBottom' : 'borderTop']: '1.5px dashed rgba(255,255,255,.85)', display: 'grid', placeItems: 'center',
    color: '#fff', fontSize: 12, fontWeight: 600, pointerEvents: 'none', textAlign: 'center', padding: '0 8px',
  });

  return (
    <div className="hb-editor">
      <div className="ds-stack" style={{ gap: 12, minWidth: 0 }}>
        <div className="ds-row" style={{ justifyContent: 'space-between' }}><strong>Crop &amp; position</strong><span className="hb-badge">{W} × {H} px</span></div>
        <div ref={box} tabIndex={0} role="application" aria-label="Banner crop area. Drag to move the picture; arrow keys nudge it (Shift for bigger steps)."
          onKeyDown={onKey}
          onPointerDown={e => { drag.current = { x: e.clientX, y: e.clientY, px: v.px, py: v.py }; e.currentTarget.setPointerCapture(e.pointerId); }}
          onPointerMove={e => { if (drag.current) move(e.clientX - drag.current.x, e.clientY - drag.current.y, e.currentTarget.getBoundingClientRect()); }}
          onPointerUp={() => { drag.current = null; }} onPointerCancel={() => { drag.current = null; }}
          className="hb-crop" style={style}>
          <div style={band('top', TOP_BAND)}>Name, wallet and cart sit here: keep it plain</div>
          <div style={{ ...band('bottom', BOTTOM_BAND), fontSize: 11 }}>Covered by the cards</div>
          <div className="hb-thirds" aria-hidden />
        </div>
        <div className="ds-row" style={{ gap: 10, flexWrap: 'nowrap' }}>
          <label htmlFor="hb-zoom" className="ds-muted" style={{ width: 42, fontSize: 12 }}>Zoom</label>
          <input id="hb-zoom" type="range" min={100} max={300} value={Math.max(100, Math.round(v.z))} onChange={e => setV(s => ({ ...s, z: Number(e.target.value) }))} style={{ flex: 1, accentColor: '#DB0007' }} />
          <strong style={{ width: 48, textAlign: 'right', fontVariantNumeric: 'tabular-nums' }}>{v.z < 100 ? 'Fit' : `${Math.round(v.z)}%`}</strong>
        </div>
        <div className="ds-row" style={{ gap: 8 }}>
          <Button size="sm" variant="ghost" onClick={() => setV({ z: g.fitZ, px: 50, py: 50 })}>Fit whole image</Button>
          <Button size="sm" variant="ghost" onClick={() => setV(s => ({ ...s, z: 100 }))}>Fill banner</Button>
          <Button size="sm" variant="ghost" onClick={() => setV({ z: 100, px: 50, py: 50 })}>Reset</Button>
          <span className="ds-spacer" />
          <Button size="sm" variant="ghost" onClick={onReplace}>Replace image</Button>
        </div>
        <span className="ds-muted" style={{ fontSize: 12 }}>Keep text and objects out of the dark bands: the top 260 px sits under the status bar, name, wallet and cart, and the bottom 78 px under the cards. Saving cuts the picture to exactly {W} × {H}, so every phone shows the same framing.</span>
        <div className="ds-row" style={{ gap: 8 }}>
          <Button variant="ghost" onClick={onCancel} disabled={busy}>Cancel</Button>
          <button type="button" className="ds-btn hb-btn-red" disabled={busy} onClick={save}>{busy && <span className="ds-spin" aria-hidden />}Use this image</button>
        </div>
      </div>
      <div style={{ display: 'grid', justifyItems: 'center', gap: 8 }}>
        <PhonePreview style={style} />
        <span className="ds-muted" style={{ fontSize: 12 }}>Live preview: what customers see</span>
      </div>
      <style>{EDITOR_CSS}</style>
    </div>
  );
}

/** Phone-sized Home screen: banner, glass chips on top, card sheet overlapping the bottom (matches the app). */
export function PhonePreview({ style }: { style: React.CSSProperties }) {
  return (
    <div className="hb-phone" aria-label="Phone preview of the Home screen">
      <div className="hb-scr">
        <div className="hb-hero" style={style}>
          <div className="hb-top">
            <div className="hb-sb"><span>9:41</span><i /></div>
            <div className="ds-row" style={{ gap: 10, flexWrap: 'nowrap' }}>
              <span className="hb-chip"><span className="hb-av">👤</span><span style={{ lineHeight: 1.15, whiteSpace: 'nowrap' }}><b style={{ fontSize: 13 }}>Priya</b><br /><span style={{ fontSize: 10.5, opacity: .9 }}>Wallet ₹1,250 · <u>Add</u></span></span></span>
              <span style={{ flex: 1 }} />
              <span className="hb-cart">🛍<span>2</span></span>
            </div>
          </div>
        </div>
        <div className="hb-sheet">
          <div className="hb-grid">
            <div className="hb-card" style={{ gridRow: 'span 2' }}><div className="hb-ph" style={{ height: 120 }} /><b>HenaDevi</b><small>Tarot, Numerology</small><span className="hb-call">Call</span></div>
            <div className="hb-card"><div className="hb-ph" style={{ height: 50 }} /><span className="hb-call">free kundli</span></div>
            <div className="hb-card"><b>Lucky Mobile Number</b><small>explore more</small></div>
            <div className="hb-card"><b>Horoscope</b><small>explore more</small></div>
            <div className="hb-card"><b>Add Money Wallet</b><small>add money</small></div>
          </div>
        </div>
      </div>
    </div>
  );
}

const EDITOR_CSS = `
.hb-editor { display: grid; grid-template-columns: minmax(0, 1.3fr) minmax(0, 300px); gap: 24px; align-items: start; padding: 14px; border: 1px solid var(--am-line); border-radius: 16px; background: #fff; }
@media (max-width: 900px) { .hb-editor { grid-template-columns: minmax(0, 1fr); } }
.hb-badge { font-size: 12px; font-weight: 600; padding: 2px 9px; border-radius: 99px; background: #F3F0EA; color: #171412; }
.hb-crop { position: relative; width: 100%; aspect-ratio: ${W} / ${H}; border-radius: 14px; overflow: hidden; cursor: grab; touch-action: none; outline-offset: 3px; user-select: none; }
.hb-crop:active { cursor: grabbing; }
.hb-crop:focus-visible { outline: 3px solid #FEBC0C; }
.hb-thirds { position: absolute; inset: 0; pointer-events: none; background:
  linear-gradient(to right, transparent 33.2%, rgba(255,255,255,.35) 33.3%, transparent 33.5%, transparent 66.5%, rgba(255,255,255,.35) 66.6%, transparent 66.8%),
  linear-gradient(to bottom, transparent 33.2%, rgba(255,255,255,.35) 33.3%, transparent 33.5%, transparent 66.5%, rgba(255,255,255,.35) 66.6%, transparent 66.8%); }
.hb-btn-red { background: #DB0007; color: #fff; border: 0; }
.hb-btn-red:hover:not(:disabled) { background: #B80006; }
.hb-phone { width: 300px; max-width: 100%; height: 620px; border-radius: 40px; padding: 9px; background: #0E0C0B; box-shadow: 0 20px 40px rgba(0,0,0,.22); }
.hb-scr { position: relative; height: 100%; border-radius: 32px; overflow: hidden; background: #FAF7F2; color: #171412; font-size: 13px; line-height: 1.45; display: flex; flex-direction: column; }
.hb-hero { position: relative; width: 100%; aspect-ratio: ${W} / ${H}; flex: none; color: #fff; }
.hb-top { position: absolute; left: 0; right: 0; top: 0; padding: 0 14px; }
.hb-sb { height: 34px; display: flex; align-items: center; justify-content: space-between; padding: 0 8px 0 12px; font-size: 12px; font-weight: 600; }
.hb-sb i { width: 44px; height: 11px; border-radius: 4px; background: currentColor; opacity: .85; }
.hb-chip { display: flex; align-items: center; gap: 8px; background: rgba(23,20,18,.32); backdrop-filter: blur(8px); border-radius: 99px; padding: 4px 12px 4px 4px; min-width: 0; }
.hb-av { width: 32px; height: 32px; border-radius: 50%; background: rgba(255,255,255,.2); display: grid; place-items: center; flex: none; font-size: 14px; }
.hb-cart { position: relative; width: 40px; height: 40px; border-radius: 50%; background: rgba(23,20,18,.32); backdrop-filter: blur(8px); display: grid; place-items: center; flex: none; }
.hb-cart span { position: absolute; right: -2px; top: -2px; width: 16px; height: 16px; border-radius: 50%; background: #FEBC0C; color: #171412; font-size: 10px; font-weight: 800; display: grid; place-items: center; }
.hb-sheet { position: relative; z-index: 3; margin-top: -26px; background: #FAF7F2; border-radius: 26px 26px 0 0; padding: 14px 16px 0; flex: 1; min-height: 0; overflow: hidden; }
.hb-grid { display: grid; grid-template-columns: minmax(0,1fr) minmax(0,1fr); gap: 10px; }
.hb-card { background: #fff; border-radius: 14px; padding: 10px; display: flex; flex-direction: column; gap: 3px; min-height: 96px; box-shadow: 0 1px 3px rgba(23,20,18,.08); }
.hb-card b { font-size: 13px; line-height: 1.2; } .hb-card small { font-size: 11px; color: #6E6660; }
.hb-ph { border-radius: 10px; background: #F3F0EA; margin: -2px -2px 4px; }
.hb-call { margin-top: auto; align-self: stretch; text-align: center; background: #DB0007; color: #fff; border-radius: 99px; font-weight: 700; font-size: 11.5px; padding: 5px 0; }
`;
