'use client';

import { useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import { SectionHeader, MiniStats, Card, Button, Empty, Tag, confirm, toast } from '@/components/ds';
import { api } from '@/lib/admin-api';

type Analysis = { totalFiles: number; referencedFiles: number; orphanedFiles: number; orphanedFilesList: string[]; hasMore: boolean };
type Result = { deletedCount: number; failedCount: number; totalSizeFreed: string; errors: string[] };
const URL_ = '/api/admin/cleanup/orphaned-files';

export default function FileCleanupPage() {
  const [analysis, setAnalysis] = useState<Analysis | null>(null);
  const [result, setResult] = useState<(Result & { isDryRun: boolean }) | null>(null);
  const [busy, setBusy] = useState<'' | 'analyze' | 'dry' | 'delete'>('');

  const analyze = async () => {
    setBusy('analyze'); setResult(null);
    try { setAnalysis((await api<{ data: Analysis }>(URL_)).data); } catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };

  const cleanup = async (dryRun: boolean) => {
    if (!dryRun && !await confirm({
      title: `Delete ${analysis?.orphanedFiles} orphaned files?`,
      text: 'Files on disk that nothing in the database points to are removed permanently. Run the preview first if unsure.',
      confirmLabel: 'Delete files', danger: true, requireText: 'DELETE',
    })) return;
    setBusy(dryRun ? 'dry' : 'delete');
    try {
      const r = await api<{ data: Result; isDryRun: boolean }>(`${URL_}?${dryRun ? 'dry-run=true' : 'confirm=true'}`, { method: 'DELETE' });
      setResult({ ...r.data, isDryRun: r.isDryRun });
      toast.ok(dryRun ? 'Preview ready — nothing was deleted' : `${r.data.deletedCount} files deleted`);
      if (!dryRun) setAnalysis((await api<{ data: Analysis }>(URL_)).data);
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };

  return (
    <AdminLayout pageTitle="File Cleanup">
      <div className="ds-stack">
        <SectionHeader icon="🧹" title="Orphaned Files Cleanup" subtitle="Find and remove uploads that are no longer referenced in the database."
          actions={<Button variant="gold" icon="🔍" loading={busy === 'analyze'} disabled={!!busy} onClick={analyze}>{analysis ? 'Re-analyze' : 'Analyze files'}</Button>} />

        {analysis && (
          <MiniStats items={[
            { label: 'Total files', value: analysis.totalFiles.toLocaleString('en-IN'), icon: '📁' },
            { label: 'Referenced', value: analysis.referencedFiles.toLocaleString('en-IN'), icon: '🔗' },
            { label: 'Orphaned', value: analysis.orphanedFiles.toLocaleString('en-IN'), icon: '🧹', note: analysis.orphanedFiles ? 'Safe to remove' : 'All clean' },
          ]} />
        )}

        <div className="ds-grid-2">
          <Card title="📊 File analysis" subtitle={analysis ? undefined : 'Scan the uploads folder to find orphaned files.'}>
            {!analysis ? (
              <Empty icon="📊" title="Not analyzed yet" text="Click “Analyze files” to scan for orphaned files." />
            ) : analysis.orphanedFiles === 0 ? (
              <Empty icon="✅" title="No orphaned files" text="Your uploads directory is clean." />
            ) : (
              <>
                <div className="ds-label" style={{ marginBottom: 8 }}>Orphaned files{analysis.hasMore ? ' (first 50)' : ''}</div>
                <ul style={{ margin: 0, padding: 0, listStyle: 'none', maxHeight: 240, overflowY: 'auto', border: '1px solid var(--am-line)', borderRadius: 11 }}>
                  {analysis.orphanedFilesList.map(f => (
                    <li key={f} className="ds-mono" style={{ padding: '7px 12px', borderBottom: '1px solid var(--am-line)', wordBreak: 'break-all' }}>{f}</li>
                  ))}
                </ul>
                {analysis.hasMore && <p className="ds-hint" style={{ marginTop: 8 }}>…and {analysis.orphanedFiles - analysis.orphanedFilesList.length} more.</p>}
              </>
            )}
          </Card>

          <Card title="🧹 Cleanup actions">
            {!analysis ? (
              <Empty icon="🧹" title="Run the analysis first" text="Cleanup options appear once the scan is done." />
            ) : analysis.orphanedFiles === 0 ? (
              <Empty icon="✨" title="Nothing to clean up" />
            ) : (
              <div className="ds-stack" style={{ gap: 12 }}>
                <p style={{ margin: 0, fontSize: 14 }}>Found <strong>{analysis.orphanedFiles} orphaned files</strong> that can be safely deleted.</p>
                <Button variant="soft" block icon="📝" loading={busy === 'dry'} disabled={!!busy} onClick={() => cleanup(true)}>Preview deletion (dry run)</Button>
                <Button variant="danger" block icon="🗑" loading={busy === 'delete'} disabled={!!busy} onClick={() => cleanup(false)}>Delete all orphaned files</Button>
              </div>
            )}
          </Card>
        </div>

        {result && (
          <Card title={result.isDryRun ? '📝 Cleanup preview' : '✅ Cleanup results'} actions={<Tag tone={result.isDryRun ? 'info' : 'success'}>{result.isDryRun ? 'Dry run — nothing deleted' : 'Done'}</Tag>}>
            <MiniStats items={[
              { label: result.isDryRun ? 'Would delete' : 'Deleted', value: result.deletedCount, icon: '🗑' },
              { label: 'Failed', value: result.failedCount, icon: '⛔' },
              { label: result.isDryRun ? 'Space that would be freed' : 'Space freed', value: result.totalSizeFreed, icon: '💾' },
              { label: 'Errors', value: result.errors.length, icon: '⚠️' },
            ]} />
            {result.errors.length > 0 && (
              <ul className="ds-mono" style={{ margin: '14px 0 0', padding: 12, listStyle: 'none', background: 'var(--am-danger-soft)', borderRadius: 11, color: '#b91c1c' }}>
                {result.errors.map((err, i) => <li key={i}>{err}</li>)}
              </ul>
            )}
          </Card>
        )}

        <Card title="ℹ️ How it works">
          <ul style={{ margin: 0, paddingLeft: 18, fontSize: 13.5, color: 'var(--am-ink-2)', display: 'grid', gap: 6 }}>
            <li>Scans all files in the <code>/uploads</code> directory.</li>
            <li>Checks database references in users (profile images), media_files and products.</li>
            <li>Lists files that exist on disk but are not referenced anywhere.</li>
            <li>Removes those orphaned files to free disk space.</li>
            <li>Always run the dry-run preview before deleting.</li>
          </ul>
        </Card>
      </div>
    </AdminLayout>
  );
}
