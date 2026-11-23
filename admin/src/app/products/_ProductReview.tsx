'use client';

// Approve / reject a seller's product (PATCH /api/admin/products/:id). Used by the product list and the product form.
import { useState } from 'react';
import { Button, Modal, Field, Textarea, Tag, StatusTag, confirm, toast } from '@/components/ds';
import { api } from '@/lib/admin-api';

export type Seller = { user_id: string; display_id?: string; business_name?: string } | null | undefined;
export type Reviewable = { _id: string; name: string; approval_status?: string; approval_note?: string; seller?: Seller };

/** "Platform" for admin-made products, otherwise the seller's shop name. */
export function SellerTag({ seller }: { seller: Seller }) {
  return seller ? <Tag tone="info">🏪 {seller.business_name || seller.display_id || 'Seller'}</Tag> : <Tag tone="neutral">Platform</Tag>;
}
/** Review status, shown only when it isn't plain "approved". */
export function ApprovalTag({ status }: { status?: string }) {
  return status && status !== 'approved' ? <StatusTag status={status === 'pending' ? 'pending' : status} /> : null;
}

export function useProductReview(onDone: () => void) {
  const [rejecting, setRejecting] = useState<Reviewable | null>(null);
  const [reason, setReason] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState('');

  const send = async (p: Reviewable, action: 'approve' | 'reject', why = '') => {
    setBusy(`${action}:${p._id}`);
    try {
      await api(`/api/admin/products/${p._id}`, { method: 'PATCH', body: { action, reason: why } });
      toast.ok(action === 'approve' ? `${p.name} approved — now live in the shop` : `${p.name} rejected`);
      setRejecting(null);
      onDone();
    } catch (e) { toast.err((e as Error).message); } finally { setBusy(''); }
  };

  const approve = async (p: Reviewable) => {
    if (await confirm({ title: `Approve ${p.name}?`, text: 'It becomes visible in the app and website shop (if active), and the seller is emailed.', confirmLabel: 'Approve' })) send(p, 'approve');
  };
  const reject = (p: Reviewable) => { setRejecting(p); setReason(''); setError(''); };

  /** Approve / Reject buttons for a seller product (nothing for platform products). */
  const actions = (p: Reviewable, size: 'sm' | 'md' = 'sm') => !p.seller ? null : <>
    {p.approval_status !== 'approved' && (
      <Button variant="success" size={size} loading={busy === `approve:${p._id}`} disabled={!!busy} onClick={() => approve(p)} aria-label={`Approve ${p.name}`}>✓ Approve</Button>
    )}
    {p.approval_status !== 'rejected' && (
      <Button variant="danger" size={size} disabled={!!busy} onClick={() => reject(p)} aria-label={`Reject ${p.name}`}>✕ Reject</Button>
    )}
  </>;

  const modal = rejecting && (
    <Modal title="Reject product" icon="⚠️" subtitle={rejecting.name} onClose={() => setRejecting(null)}
      footer={<>
        <Button variant="ghost" onClick={() => setRejecting(null)}>Cancel</Button>
        <Button variant="danger" loading={busy === `reject:${rejecting._id}`}
          onClick={() => (reason.trim() ? send(rejecting, 'reject', reason.trim()) : setError('Please give the seller a reason'))}>Reject product</Button>
      </>}>
      <Field label="Reason for the seller" htmlFor="rej-product" required error={error}
        hint="Emailed to the seller. The product stays hidden; editing it in the app sends it back for review.">
        <Textarea id="rej-product" rows={4} value={reason} invalid={!!error} onChange={e => { setReason(e.target.value); setError(''); }}
          placeholder="e.g. Images are blurry, please upload clear photos of the actual product" />
      </Field>
    </Modal>
  );

  return { actions, modal };
}
