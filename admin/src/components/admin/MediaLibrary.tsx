'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import { Modal, Tabs, SearchBox, Pills, Button, Tag, DataTable, Pager, Empty, Spinner, KV, confirm, toast, fmtDate, type Column } from '@/components/ds';
import { api, csrf } from '@/lib/admin-api';

interface MediaFile {
  _id: string;
  media_id?: string; // custom id that persists across exports
  file_name: string;
  filename?: string; // backward compatibility
  original_name: string;
  file_path: string;
  file_size: number;
  mime_type: string;
  file_type?: string;
  created_at: string;
  uploaded_at?: string; // backward compatibility
  is_orphaned?: boolean; // DB record whose file is missing on disk
}

interface MediaLibraryProps {
  isOpen: boolean;
  onClose: () => void;
  onSelect: (imageUrl: string, mediaId?: string) => void;
  selectedImage?: string;
}

type ListRes = {
  files: MediaFile[];
  pagination?: { total: number; totalPages: number };
  statistics?: { file_types?: { _id: string | null; count: number }[]; orphaned_count?: number };
};

const PAGE_SIZE = 48;
const MAX_BYTES = 10 * 1024 * 1024;
const idOf = (f: MediaFile) => f.media_id || String(f._id);
const fileName = (f: MediaFile) => f.file_name || f.filename || '';
const fmtSize = (b: number) => {
  if (!b) return '0 B';
  const i = Math.min(3, Math.floor(Math.log(b) / Math.log(1024)));
  return `${parseFloat((b / 1024 ** i).toFixed(1))} ${['B', 'KB', 'MB', 'GB'][i]}`;
};

/** Upload one file with progress (fetch can't report upload progress). Resolves with the server JSON. */
function xhrUpload(file: File, token: string | null, onProgress: (pct: number) => void) {
  return new Promise<{ success?: boolean; file_path?: string; file_id?: string; message?: string }>(resolve => {
    const xhr = new XMLHttpRequest();
    xhr.upload.onprogress = e => { if (e.lengthComputable) onProgress((e.loaded / e.total) * 100); };
    xhr.onload = () => { try { resolve(JSON.parse(xhr.responseText)); } catch { resolve({ success: false }); } };
    xhr.onerror = () => resolve({ success: false, message: 'Network error' });
    xhr.open('POST', '/api/admin/media/upload');
    if (token) xhr.setRequestHeader('x-csrf-token', token);
    const fd = new FormData();
    fd.append('file', file);
    xhr.send(fd);
  });
}

export default function MediaLibrary({ isOpen, onClose, onSelect, selectedImage }: MediaLibraryProps) {
  const [tab, setTab] = useState<'library' | 'upload'>('library');
  const [view, setView] = useState<'grid' | 'list'>('grid');
  const [files, setFiles] = useState<MediaFile[]>([]);
  const [loading, setLoading] = useState(false);
  const [page, setPage] = useState(1);
  const [pages, setPages] = useState(1);
  const [total, setTotal] = useState(0);
  const [types, setTypes] = useState<string[]>([]);
  const [type, setType] = useState('');
  const [orphans, setOrphans] = useState(0);
  const [q, setQ] = useState('');
  const [selected, setSelected] = useState<{ url: string; id?: string } | null>(selectedImage ? { url: selectedImage } : null);
  const [detail, setDetail] = useState<MediaFile | null>(null);
  const [checked, setChecked] = useState<string[]>([]);
  const [upload, setUpload] = useState<{ index: number; count: number; pct: number } | null>(null);
  const [dragOver, setDragOver] = useState(false);

  useEffect(() => { setSelected(selectedImage ? { url: selectedImage } : null); }, [selectedImage]);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const d = await api<ListRes>(`/api/admin/media?page=${page}&limit=${PAGE_SIZE}${type ? `&file_type=${encodeURIComponent(type)}` : ''}`);
      setFiles(d.files || []);
      setPages(d.pagination?.totalPages || 1);
      setTotal(d.pagination?.total || 0);
      setTypes((d.statistics?.file_types || []).map(t => t._id).filter((t): t is string => !!t));
      setOrphans(d.statistics?.orphaned_count || 0);
    } catch (e) {
      toast.err(e instanceof Error ? e.message : 'Could not load media');
    }
    setLoading(false);
  }, [page, type]);

  useEffect(() => { if (isOpen) load(); }, [isOpen, load]);

  // ponytail: the API has no text search, so search filters the loaded page only.
  const shown = useMemo(() => {
    const s = q.trim().toLowerCase();
    return s ? files.filter(f => f.original_name.toLowerCase().includes(s) || fileName(f).toLowerCase().includes(s)) : files;
  }, [files, q]);

  const pick = (f: MediaFile) => { setSelected({ url: f.file_path, id: idOf(f) }); setDetail(f); };

  const uploadFiles = async (list: FileList | null) => {
    const arr = Array.from(list || []);
    if (!arr.length || upload) return;
    const bad = arr.filter(f => !f.type.startsWith('image/'));
    if (bad.length) return toast.err(`Only images can be uploaded — ${bad.length} other file(s) selected.`);
    const big = arr.filter(f => f.size > MAX_BYTES);
    if (big.length) return toast.err(`${big.length} file(s) are over the 10 MB limit.`);
    const token = await csrf();
    if (!token) return toast.err('Could not get a security token. Refresh the page and try again.');

    let ok = 0, last: { url: string; id?: string } | null = null;
    for (let i = 0; i < arr.length; i++) {
      setUpload({ index: i + 1, count: arr.length, pct: (i * 100) / arr.length });
      const r = await xhrUpload(arr[i], token, p => setUpload({ index: i + 1, count: arr.length, pct: (i * 100 + p) / arr.length }));
      if (r.success && r.file_path) { ok++; last = { url: r.file_path, id: r.file_id }; }
    }
    setUpload(null);
    const failed = arr.length - ok;
    if (ok && !failed) toast.ok(`${ok} file(s) uploaded`);
    else if (ok) toast.err(`${ok} uploaded, ${failed} failed`);
    else return toast.err('Upload failed');
    if (last) { setSelected(last); setDetail(null); }
    setTab('library');
    if (page === 1 && !type) load(); else { setType(''); setPage(1); }
  };

  const remove = async (targets: MediaFile[]) => {
    if (!targets.length) return;
    const label = targets.length === 1 ? `“${targets[0].original_name}”` : `${targets.length} files`;
    if (!await confirm({ title: `Delete ${label}?`, text: 'The file is removed from the server. Anything still using it will show a broken image.', confirmLabel: 'Delete', danger: true })) return;
    const res = await Promise.allSettled(targets.map(f => api(`/api/admin/media/${idOf(f)}`, { method: 'DELETE' })));
    const failed = res.filter(r => r.status === 'rejected').length;
    if (failed) toast.err(`${failed} of ${targets.length} could not be deleted`);
    else toast.ok(targets.length === 1 ? 'File deleted' : `${targets.length} files deleted`);
    const gone = new Set(targets.map(f => f.file_path));
    if (selected && gone.has(selected.url)) setSelected(null);
    if (detail && gone.has(detail.file_path)) setDetail(null);
    setChecked([]);
    load();
  };

  const cleanup = async () => {
    if (!await confirm({ title: 'Remove missing files?', text: `Delete the library records whose image file no longer exists on disk.`, confirmLabel: 'Clean up', danger: true })) return;
    try {
      const r = await api<{ message?: string }>('/api/admin/media/cleanup-orphaned', { method: 'POST' });
      toast.ok(r.message || 'Cleaned up');
      load();
    } catch (e) { toast.err(e instanceof Error ? e.message : 'Cleanup failed'); }
  };

  const copyUrl = (f: MediaFile) => {
    navigator.clipboard.writeText(`${window.location.origin}${f.file_path}`).then(() => toast.ok('URL copied'), () => toast.err('Could not copy URL'));
  };

  if (!isOpen) return null;

  const thumb = (f: MediaFile, size: number | string) => f.is_orphaned
    ? <div style={{ width: size, height: size, display: 'grid', placeItems: 'center', fontSize: 22 }} aria-label="File missing">🖼</div>
    // eslint-disable-next-line @next/next/no-img-element
    : <img src={f.file_path} alt={f.original_name} loading="lazy" style={{ width: size, height: size, objectFit: 'cover', display: 'block' }} />;

  const columns: Column<MediaFile>[] = [
    { key: 'preview', header: '', width: 64, render: f => <div style={{ width: 48, height: 36, borderRadius: 8, overflow: 'hidden', background: 'var(--am-indigo-soft)' }}>{thumb(f, '100%')}</div> },
    { key: 'name', header: 'Name', render: f => (
      <div style={{ minWidth: 0 }}>
        <strong style={{ color: 'var(--am-ink)' }}>{f.original_name}</strong> {f.is_orphaned && <Tag tone="danger">Missing</Tag>}
        <div className="ds-muted ds-mono">{fileName(f)}</div>
      </div>) },
    { key: 'size', header: 'Size', width: 90, render: f => fmtSize(f.file_size) },
    { key: 'date', header: 'Uploaded', width: 130, render: f => fmtDate(f.created_at || f.uploaded_at) },
    { key: 'act', header: '', width: 56, align: 'right', render: f => (
      <span onClick={e => e.stopPropagation()}><Button variant="icon" size="sm" aria-label={`Delete ${f.original_name}`} onClick={() => remove([f])}>🗑</Button></span>) },
  ];

  const selectedName = selected && (files.find(f => f.file_path === selected.url)?.original_name || selected.url.split('/').pop());

  return (
    <Modal title="Media library" subtitle={`${total.toLocaleString('en-IN')} file(s)`} icon="🖼" large onClose={onClose}
      footer={<>
        <span className="ds-muted" style={{ marginRight: 'auto', alignSelf: 'center', fontSize: 12.5, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
          {selected ? `Selected: ${selectedName}` : 'Click an image to select it'}
        </span>
        <Button variant="ghost" onClick={onClose}>Cancel</Button>
        <Button disabled={!selected} onClick={() => { if (selected) { onSelect(selected.url, selected.id); onClose(); } }}>Select image</Button>
      </>}>
      <div className="ds-stack" style={{ gap: 14 }}>
        <Tabs value={tab} onChange={setTab} tabs={[{ value: 'library', label: 'Library' }, { value: 'upload', label: upload ? `Uploading ${upload.index}/${upload.count}…` : 'Upload' }]} />

        {tab === 'upload' ? (
          <label onDragOver={e => { e.preventDefault(); setDragOver(true); }} onDragLeave={() => setDragOver(false)}
            onDrop={e => { e.preventDefault(); setDragOver(false); uploadFiles(e.dataTransfer.files); }}
            className="ds-empty" style={{ display: 'block', cursor: upload ? 'default' : 'pointer', borderRadius: 16, border: `2px dashed ${dragOver ? 'var(--am-indigo)' : 'var(--am-line)'}`, background: dragOver ? 'var(--am-indigo-soft)' : 'transparent' }}>
            <input type="file" accept="image/*" multiple disabled={!!upload} className="ds-sr" onChange={e => { uploadFiles(e.target.files); e.target.value = ''; }} />
            <div className="ds-empty-icon" aria-hidden>☁️</div>
            {upload ? (
              <>
                <h5>Uploading {upload.count > 1 ? `file ${upload.index} of ${upload.count}` : '…'} {Math.round(upload.pct)}%</h5>
                <div role="progressbar" aria-valuenow={Math.round(upload.pct)} aria-valuemin={0} aria-valuemax={100}
                  style={{ height: 6, maxWidth: 320, margin: '12px auto 0', borderRadius: 3, background: 'var(--am-line)', overflow: 'hidden' }}>
                  <div style={{ width: `${upload.pct}%`, height: '100%', background: 'var(--am-indigo)', transition: 'width .2s' }} />
                </div>
              </>
            ) : (
              <><h5>Drop images here or click to browse</h5><p>Images only, up to 10 MB each. You can pick several at once.</p></>
            )}
          </label>
        ) : (
          <>
            <div className="ds-row">
              <SearchBox value={q} onChange={setQ} placeholder="Search this page…" />
              <Pills value={view} onChange={setView} options={[{ value: 'grid', label: 'Grid' }, { value: 'list', label: 'List' }]} />
            </div>
            {(types.length > 0 || orphans > 0 || checked.length > 0) && (
              <div className="ds-row">
                {types.length > 0 && <Pills value={type} onChange={v => { setType(v); setPage(1); }}
                  options={[{ value: '', label: 'All types' }, ...types.map(t => ({ value: t, label: t.replace(/_/g, ' ') }))]} />}
                <span className="ds-spacer" />
                {view === 'list' && checked.length > 0 && <Button variant="danger" size="sm" onClick={() => remove(files.filter(f => checked.includes(String(f._id))))}>Delete selected ({checked.length})</Button>}
                {orphans > 0 && <Button variant="ghost" size="sm" onClick={cleanup}>Clean up {orphans} missing</Button>}
              </div>
            )}

            {view === 'list' ? (
              <div className="ds-card"><DataTable columns={columns} rows={shown} rowKey={f => String(f._id)} loading={loading} onRowClick={pick}
                selectable selected={checked} onSelect={setChecked}
                empty={{ icon: '🖼', title: q ? 'No files match your search' : 'No images yet', text: q ? undefined : 'Upload your first image to get started.' }} /></div>
            ) : loading ? <Spinner /> : shown.length === 0 ? (
              <Empty icon="🖼" title={q ? 'No files match your search' : 'No images yet'} text={q ? undefined : 'Upload your first image to get started.'}
                action={!q && <Button variant="soft" size="sm" onClick={() => setTab('upload')}>Upload images</Button>} />
            ) : (
              <div style={{ display: 'flex', gap: 14, alignItems: 'flex-start', flexWrap: 'wrap' }}>
                <div style={{ flex: '1 1 380px', display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(110px, 1fr))', gap: 10 }}>
                  {shown.map(f => {
                    const on = selected?.url === f.file_path;
                    return (
                      <button key={String(f._id)} type="button" onClick={() => pick(f)} aria-pressed={on} title={f.original_name}
                        className="ds-tile" style={{ padding: 0, cursor: 'pointer', textAlign: 'left', font: 'inherit', outline: on ? '3px solid var(--am-indigo)' : undefined, outlineOffset: -1 }}>
                        <div className="ds-tile-media" style={{ aspectRatio: '1' }}>
                          {thumb(f, '100%')}
                          {f.is_orphaned && <span style={{ position: 'absolute', top: 6, left: 6 }}><Tag tone="danger">Missing</Tag></span>}
                          {on && <span style={{ position: 'absolute', top: 6, right: 6 }}><Tag tone="indigo">✓</Tag></span>}
                        </div>
                        <div style={{ padding: '6px 8px', fontSize: 11.5, color: 'var(--am-ink-2)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{f.original_name}</div>
                      </button>
                    );
                  })}
                </div>
                {detail && (
                  <aside className="ds-card" style={{ flex: '0 1 240px', minWidth: 220, padding: 14 }}>
                    <div style={{ borderRadius: 12, overflow: 'hidden', background: 'var(--am-indigo-soft)', aspectRatio: '4 / 3' }}>{thumb(detail, '100%')}</div>
                    <KV stacked rows={[
                      ['Name', detail.original_name],
                      ['Size', fmtSize(detail.file_size)],
                      ['Type', detail.mime_type],
                      ['Uploaded', fmtDate(detail.created_at || detail.uploaded_at, true)],
                      ['Path', <span key="p" className="ds-mono" style={{ wordBreak: 'break-all' }}>{detail.file_path}</span>],
                    ]} />
                    <div className="ds-row" style={{ marginTop: 10 }}>
                      <Button variant="soft" size="sm" onClick={() => copyUrl(detail)}>Copy URL</Button>
                      <Button variant="danger" size="sm" onClick={() => remove([detail])}>Delete</Button>
                    </div>
                  </aside>
                )}
              </div>
            )}
            <Pager page={page} totalPages={pages} total={total} onPage={p => { setPage(p); setChecked([]); }} />
          </>
        )}
      </div>
    </Modal>
  );
}
