'use client';

import { Suspense, useCallback, useEffect, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import {
  Card, Tabs, Button, Tag, StatusTag, Field, Select, Textarea, Modal, Empty, Spinner, confirm, toast, fmtDate,
} from '@/components/ds';
import { api } from '@/lib/admin-api';
import { expertChecklist } from '@/lib/expert-profile';
import {
  type UserForm, type Errors, TYPE_LABEL, isExpert, isReviewed, publicId, toPayload, blankForm, useAdminContext, useAstroOptions, validateUser, sectionOf,
  IdentityFields, BirthFields, AddressFields, PracticeFields, RateFields, BankFields, PanField, PhotoPicker, ShopFields,
} from '../_user-form';
import PanditRegistration, { PanditDetails } from '../../pandits/_registration';

// Predefined rejection reasons for astrologer / pandit verification
const OTHER = 'Other (please specify below)';
const EXPERT_REASONS = [
  'Incomplete profile information', 'Invalid or unclear profile photo', 'Invalid or missing PAN card document',
  'Insufficient experience details', 'Qualifications not verifiable', 'Bank details incomplete or invalid', OTHER,
];
const SELLER_REASONS = [
  'Incomplete shop information', 'Address could not be verified', 'Invalid or missing PAN card document',
  'Invalid GST number', 'Bank details incomplete or invalid', OTHER,
];
const reasonsFor = (t?: string) => (t === 'merch' ? SELLER_REASONS : EXPERT_REASONS);
type Reason = { sel: string; custom: string };
// Split a stored message back into "predefined reason - extra details"
const parseReason = (msg: string, t?: string): Reason => {
  if (!msg) return { sel: '', custom: '' };
  const m = reasonsFor(t).find(r => r !== OTHER && (msg === r || msg.startsWith(r)));
  return m ? { sel: m, custom: msg.slice(m.length).replace(/^[\s\-:]+/, '').trim() } : { sel: OTHER, custom: msg };
};
const joinReason = ({ sel, custom }: Reason) => (sel === OTHER ? custom.trim() : custom.trim() ? `${sel} - ${custom.trim()}` : sel);

type AuditLogEntry = { _id: string; previous_value: string; new_value: string; reason?: string; performed_by_name: string; created_at: string };
type Timeline = { created_at?: string; profile_submitted_at?: string; updated_at?: string; verified_at?: string; verified_by?: string };
type Tab = 'profile' | 'practice' | 'kyc' | 'activity';

const list = (v: unknown): string[] => (Array.isArray(v) ? v : typeof v === 'string' ? v.split(',') : []).map(s => String(s).trim()).filter(Boolean);
const toDate = (d?: string) => { if (!d) return ''; const x = new Date(d); return isNaN(x.getTime()) ? '' : x.toISOString().split('T')[0]; };
const toTime = (t?: string) => {
  if (!t) return '';
  if (/^\d{2}:\d{2}$/.test(t)) return t;
  if (/^\d{2}:\d{2}:\d{2}$/.test(t)) return t.substring(0, 5);
  const x = new Date(t);
  return isNaN(x.getTime()) ? t : x.toTimeString().substring(0, 5);
};

// eslint-disable-next-line @typescript-eslint/no-explicit-any
type RawUser = Record<string, any>;
const fromUser = (u: RawUser, commission: number): UserForm => ({
  ...blankForm(u.user_type || 'customer', commission),
  user_id: u.user_id || '', username: u.username || '', profile_image_id: u.profile_image_id || '', social_profile_image_url: u.social_profile_image_url || '', pan_card_id: u.pan_card_id || '',
  full_name: u.full_name || '', email_address: u.email_address || '', password: '', auth_type: u.auth_type || 'email',
  phone_number: u.phone_number || '', gender: u.gender || 'male', date_of_birth: toDate(u.date_of_birth), birth_time: toTime(u.birth_time), birth_place: u.birth_place || '',
  address: u.address || '', city: u.city || '', state: u.state || '', country: u.country || 'India', zip: u.zip || '',
  account_status: u.account_status || 'active', is_online: u.is_online || false, is_featured: u.is_featured || false,
  verification_status: u.verification_status || 'pending', verification_status_message: u.verification_status_message || '',
  experience_years: u.experience_years || 0, bio: u.bio || '', languages: list(u.languages), qualifications: list(u.qualifications), skills: list(u.skills),
  call_rate: u.call_rate || 0, chat_rate: u.chat_rate || 0, video_rate: u.video_rate || 0,
  commission_percentage: { call: u.commission_percentage?.call || commission, chat: u.commission_percentage?.chat || commission, video: u.commission_percentage?.video || commission },
  bank_details: {
    account_holder_name: u.bank_details?.account_holder_name || '', account_number: u.bank_details?.account_number || '',
    bank_name: u.bank_details?.bank_name || '', ifsc_code: u.bank_details?.ifsc_code || '',
  },
  business_name: u.business_name || '', gst_number: u.gst_number || '',
  upi_id: u.upi_id || '', platform_fee_pct: u.platform_fee_pct === null || u.platform_fee_pct === undefined ? '' : String(u.platform_fee_pct),
});
// Seller: shop, contact, address, PAN and bank (mirrors the server's approval check; GST optional)
const sellerChecklist = (f: UserForm) => [
  { label: 'Business / shop name', ok: !!f.business_name.trim() },
  { label: 'Phone number', ok: !!f.phone_number.trim() },
  { label: 'Email address', ok: !!f.email_address.trim() },
  { label: 'Address', ok: !!f.address.trim() },
  { label: 'PAN card', ok: !!f.pan_card_id },
  { label: 'Bank account holder', ok: !!f.bank_details.account_holder_name.trim() },
  { label: 'Bank account number', ok: !!f.bank_details.account_number.trim() },
  { label: 'Bank name', ok: !!f.bank_details.bank_name.trim() },
  { label: 'IFSC code', ok: !!f.bank_details.ifsc_code.trim() },
];
// Experts: the same rule the server enforces on approval (src/lib/expert-profile.ts), on the saved record + the form
const checklistOf = (f: UserForm, raw: RawUser) => f.user_type === 'merch' ? sellerChecklist(f) : expertChecklist({ ...raw, ...toPayload(f) });

function EditUser() {
  const id = useSearchParams()?.get('id');
  const router = useRouter();
  const { access, commission } = useAdminContext();
  const [f, setF] = useState<UserForm | null>(null);
  const [raw, setRaw] = useState<RawUser>({}); // last saved record (email_verified etc. that the form doesn't hold)
  const [loadErr, setLoadErr] = useState('');
  const [errors, setErrors] = useState<Errors>({});
  const [photo, setPhoto] = useState('');
  const [pan, setPan] = useState('');
  const [timeline, setTimeline] = useState<Timeline>({});
  const [logs, setLogs] = useState<AuditLogEntry[]>([]);
  const [displayId, setDisplayId] = useState('');
  const [reason, setReason] = useState<Reason>({ sel: '', custom: '' });
  const [tab, setTab] = useState<Tab>('profile');
  const [busy, setBusy] = useState<'' | 'save' | 'approve' | 'reject'>('');
  const [rejectOpen, setRejectOpen] = useState(false);
  const [registration, setRegistration] = useState(false); // pandits: the six-step window
  const isAstro = isExpert(f?.user_type); // astrologer or pandit: practice + rates
  const isMerch = f?.user_type === 'merch';
  const reviewed = isReviewed(f?.user_type); // experts and sellers: approve / reject, KYC, checklist
  const opts = useAstroOptions(isAstro);
  const set = (p: Partial<UserForm>) => setF(prev => (prev ? { ...prev, ...p } : prev));

  // Audit entries are written against the user_xxx id when the account has one
  const loadLogs = useCallback((auditId: string) => {
    api<{ logs?: AuditLogEntry[] }>(`/api/users/${auditId}/audit`).then(d => setLogs(d.logs || [])).catch(() => setLogs([]));
  }, []);

  const applyUser = useCallback((u: RawUser) => {
    setRaw(u);
    setDisplayId(publicId(u));
    if (u.profile_image) setPhoto(u.profile_image);
    if (u.pan_card_image) setPan(u.pan_card_image);
    setTimeline({ created_at: u.created_at, profile_submitted_at: u.profile_submitted_at, updated_at: u.updated_at, verified_at: u.verified_at, verified_by: u.verified_by });
    if (isReviewed(u.user_type)) loadLogs(u.user_id || id || '');
  }, [id, loadLogs]);

  const loadUser = useCallback(() => {
    if (!id) { setLoadErr('User ID is required to edit a user.'); return; }
    if (commission === null) return; // wait for the default commission so blank rates fall back correctly
    api<{ user: RawUser }>(`/api/users/${id}`)
      .then(({ user }) => {
        if (user.user_type === 'manager') { router.replace(`/accounts/managers?edit=${user._id}`); return; }
        const form = fromUser(user, commission);
        setF(form);
        if (form.verification_status === 'rejected') setReason(parseReason(form.verification_status_message, form.user_type));
        applyUser(user);
      })
      .catch(e => setLoadErr((e as Error).message || 'Failed to fetch user data'));
  }, [id, commission, applyUser, router]);
  useEffect(loadUser, [loadUser]);

  /** Validate + PUT the whole form (optionally with overrides such as a new verification status). */
  const save = async (over: Partial<UserForm> = {}, kind: 'save' | 'approve' | 'reject' = 'save', okText = 'User updated') => {
    if (!f) return false;
    const next = { ...f, ...over };
    const errs = validateUser(next, 'edit');
    if (isReviewed(next.user_type) && next.verification_status === 'rejected') {
      if (!reason.sel) errs.rejection_reason = 'Please select a rejection reason';
      if (reason.sel === OTHER && !reason.custom.trim()) errs.custom_rejection_message = 'Please provide the rejection reason';
    }
    const first = Object.keys(errs)[0];
    if (first) {
      setErrors(errs);
      if (first === 'rejection_reason' || first === 'custom_rejection_message') setRejectOpen(true);
      else { setRejectOpen(false); setTab(sectionOf(first) as Tab); }
      toast.err(`Validation error: ${errs[first]}`);
      return false;
    }
    setErrors({});
    // Rejection reason goes out as verification_status_message; cleared for any other status
    const msg = isReviewed(next.user_type) && next.verification_status === 'rejected' ? joinReason(reason)
      : next.verification_status !== 'rejected' ? '' : next.verification_status_message;
    const payload = { ...toPayload(next), verification_status_message: msg };
    setBusy(kind);
    try {
      const d = await api<{ user?: RawUser }>(`/api/users/${id}`, { method: 'PUT', body: payload });
      setF({
        ...next, password: '', verification_status_message: msg, username: d.user?.username ?? next.username,
        pan_card_id: d.user?.pan_card_id || next.pan_card_id, account_status: d.user?.account_status || next.account_status,
      });
      if (d.user) applyUser(d.user);
      toast.ok(okText);
      return true;
    } catch (e) {
      const m = (e as Error).message;
      if (/username/i.test(m)) { setErrors({ username: m }); setRejectOpen(false); setTab('profile'); }
      toast.err(m);
      return false;
    } finally {
      setBusy('');
    }
  };

  const approve = async () => {
    if (!f) return;
    // Nothing missing, or no approval: the server refuses an incomplete profile anyway, so don't offer it
    const missing = checklistOf(f, raw).filter(c => !c.ok).map(c => c.label);
    if (missing.length) { toast.err(`Can't approve yet. Still missing: ${missing.join(', ')}`); return; }
    const ok = await confirm({
      title: `Approve ${f.full_name || `this ${TYPE_LABEL[f.user_type].toLowerCase()}`}?`, confirmLabel: 'Approve',
      text: <p style={{ margin: 0 }}>They are emailed that their profile is approved, and a pending account becomes active.</p>,
    });
    if (ok) await save({ verification_status: 'verified' }, 'approve', `${TYPE_LABEL[f.user_type]} approved`);
  };

  const closeReject = () => { setRejectOpen(false); if (f) setReason(f.verification_status === 'rejected' ? parseReason(f.verification_status_message, f.user_type) : { sel: '', custom: '' }); };
  const reject = async () => {
    if (await save({ verification_status: 'rejected' }, 'reject', `${TYPE_LABEL[f?.user_type || ''] || 'User'} rejected`)) setRejectOpen(false);
  };

  if (!f) {
    return (
      <AdminLayout pageTitle="Edit user">
        {loadErr
          ? <Card><Empty icon="⚠️" title="Could not load this user" text={loadErr} action={<Button variant="ghost" href="/accounts/customers">Back to accounts</Button>} /></Card>
          : <Spinner label="Loading user…" />}
      </AdminLayout>
    );
  }

  const checks = checklistOf(f, raw);
  const done = checks.filter(c => c.ok).length;
  const typeLabel = TYPE_LABEL[f.user_type] || 'User';
  const tabs: { value: Tab; label: string }[] = [
    { value: 'profile', label: 'Profile' },
    ...(isAstro ? [{ value: 'practice' as Tab, label: 'Practice & rates' }] : []),
    ...(reviewed ? [{ value: 'kyc' as Tab, label: 'KYC & bank' }] : []),
    { value: 'activity', label: reviewed ? 'Activity & reviews' : 'Activity' },
  ];
  const current: Tab = tabs.some(t => t.value === tab) ? tab : 'profile';
  const verOptions = ['unverified', 'verified', 'rejected', ...(f.verification_status === 'pending' ? ['pending'] : [])];

  return (
    <AdminLayout pageTitle={reviewed ? `Review ${typeLabel.toLowerCase()}` : `Edit ${typeLabel.toLowerCase()}`}>
      <div className="ds-stack">
        {/* Header: who, status, primary actions */}
        <Card>
          <div className="ds-row" style={{ gap: 20, flexWrap: 'wrap', alignItems: 'center' }}>
            <div className="ds-stack" style={{ gap: 8, alignItems: 'center' }}>
              <PhotoPicker f={f} set={set} name={f.full_name} preview={photo} setPreview={setPhoto} size={84} />
            </div>
            <div style={{ flex: '1 1 260px', minWidth: 0 }}>
              <h2 style={{ margin: 0, fontSize: 22, fontWeight: 800, color: 'var(--am-indigo)' }}>{isMerch && f.business_name ? f.business_name : f.full_name || 'No name'}</h2>
              {isMerch && f.business_name && <div style={{ fontSize: 13.5, color: 'var(--am-ink-2)' }}>{f.full_name}</div>}
              <div className="ds-muted" style={{ fontSize: 13, overflowWrap: 'anywhere' }}>
                {isAstro && f.username && <strong style={{ color: 'var(--am-ink-2)' }}>@{f.username} · </strong>}
                {[f.email_address, f.phone_number].filter(Boolean).join(' · ')}
              </div>
              {displayId && <div className="ds-mono ds-muted" style={{ fontSize: 12.5, marginTop: 2 }}>ID {displayId}</div>}
              <div className="ds-row" style={{ marginTop: 10, flexWrap: 'wrap' }}>
                <Tag tone="indigo">{typeLabel}</Tag>
                <StatusTag status={f.account_status} />
                {reviewed && <StatusTag status={f.verification_status === 'unverified' && timeline.profile_submitted_at ? 'pending' : f.verification_status} />}
                {isAstro && f.is_featured && <Tag tone="gold">★ Featured</Tag>}
                {!isMerch && <Tag tone={f.is_online ? 'success' : 'neutral'} dot>{f.is_online ? 'Online' : 'Offline'}</Tag>}
              </div>
              {reviewed && f.verification_status === 'rejected' && f.verification_status_message && (
                <p className="ds-hint" style={{ margin: '8px 0 0' }}>Rejection reason: {f.verification_status_message}</p>
              )}
              {reviewed && f.verification_status !== 'verified' && timeline.profile_submitted_at && (
                <p className="ds-hint" style={{ margin: '4px 0 0' }}>Profile submitted for review on {fmtDate(timeline.profile_submitted_at)}</p>
              )}
            </div>
            <div className="ds-row" style={{ flexWrap: 'wrap' }}>
              {reviewed && <>
                <Button variant="success" icon="✓" loading={busy === 'approve'} disabled={!!busy || f.verification_status === 'verified'} onClick={approve}>
                  {f.verification_status === 'verified' ? 'Approved' : 'Approve'}
                </Button>
                <Button variant="danger" icon="✕" disabled={!!busy} onClick={() => setRejectOpen(true)}>Reject</Button>
              </>}
              <Button type="submit" form="edit-user-form" loading={busy === 'save'} disabled={!!busy}>Save changes</Button>
            </div>
          </div>
        </Card>

        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 20, alignItems: 'flex-start' }}>
          <form id="edit-user-form" className="ds-stack" style={{ flex: '1 1 560px', minWidth: 0 }} onSubmit={e => { e.preventDefault(); save(); }}>
            <Tabs tabs={tabs} value={current} onChange={setTab} />

            {current === 'profile' && <>
              <Card title="Account" subtitle="Login details and role">
                <div className="ds-stack">
                  <IdentityFields f={f} set={set} errors={errors} mode="edit" access={access} />
                  <div className="ds-form">
                    <Field label="Account status" htmlFor="u-status">
                      <Select id="u-status" value={f.account_status} onChange={e => set({ account_status: e.target.value })}>
                        <option value="pending_verification">Pending verification</option><option value="active">Active</option>
                        <option value="inactive">Inactive</option><option value="banned">Banned</option>
                      </Select>
                    </Field>
                    {reviewed && (
                      <Field label="Verification status" htmlFor="u-ver" hint={`Approving emails the ${typeLabel.toLowerCase()}; rejecting asks for a reason and emails it.`}>
                        <Select id="u-ver" value={f.verification_status} onChange={e => {
                          const v = e.target.value;
                          if (v === 'rejected' && f.verification_status !== 'rejected') { setRejectOpen(true); return; }
                          set({ verification_status: v });
                          if (v !== 'rejected') setReason({ sel: '', custom: '' });
                        }}>
                          {verOptions.map(v => <option key={v} value={v}>{v[0].toUpperCase() + v.slice(1)}</option>)}
                        </Select>
                      </Field>
                    )}
                  </div>
                </div>
              </Card>
              {f.user_type === 'customer' && <Card title="Birth details" subtitle="Used for kundli and reports"><BirthFields f={f} set={set} errors={errors} /></Card>}
              {isMerch && <Card title="Shop" subtitle="The seller's business details"><ShopFields f={f} set={set} errors={errors} /></Card>}
              {(f.user_type === 'customer' || reviewed) && <Card title="Address"><AddressFields f={f} set={set} errors={errors} /></Card>}
            </>}

            {current === 'practice' && isAstro && <>
              {f.user_type === 'pandit' ? <>
                <Card title="Registration" actions={<Button variant="gold" icon="✏️" onClick={() => setRegistration(true)}>Edit registration</Button>}>
                  <p className="ds-hint" style={{ margin: 0 }}>Profile, categories, services with dakshina, cities, days and languages. Save other changes on this page first.</p>
                </Card>
                <PanditDetails user={raw} />
              </> : <Card title="Practice" subtitle={`What customers see on the ${typeLabel.toLowerCase()}'s profile`}>
                  <PracticeFields f={f} set={set} errors={errors} skills={opts.skills} languages={opts.languages} />
                </Card>}
              <Card title="Rates & commission" subtitle={f.user_type === 'pandit' ? 'Optional · per-minute prices if this pandit also consults, and the platform share' : "Per-minute prices and the platform's share"}><RateFields f={f} set={set} errors={errors} /></Card>
            </>}

            {current === 'kyc' && reviewed && <>
              <Card title="PAN card"><PanField set={set} errors={errors} preview={pan} setPreview={setPan} /></Card>
              <Card title="Bank details" subtitle={isMerch ? 'Used for payouts · required before approval' : 'Used for payouts'}><BankFields f={f} set={set} errors={errors} /></Card>
            </>}

            {current === 'activity' && <>
              <Card title="Timeline">
                <ol className="ds-stack" style={{ gap: 12, listStyle: 'none', margin: 0, padding: 0 }}>
                  <TimelineRow icon="🆕" label="Account created" when={fmtDate(timeline.created_at, true)} />
                  {reviewed && <TimelineRow icon="📝" label="Profile submitted" when={timeline.profile_submitted_at ? fmtDate(timeline.profile_submitted_at, true) : 'Not yet'} />}
                  <TimelineRow icon="✏️" label="Last updated" when={fmtDate(timeline.updated_at, true)} />
                  {f.verification_status === 'verified' && (
                    <TimelineRow icon="✅" label="Verified" when={`${fmtDate(timeline.verified_at, true)}${timeline.verified_by ? ` by ${timeline.verified_by}` : ''}`} />
                  )}
                </ol>
              </Card>
              {reviewed && (
                <Card title="Review history" subtitle="Every approval and rejection, newest first">
                  {logs.length === 0 ? <Empty icon="🗂" title="No review history" /> : (
                    <ol className="ds-stack" style={{ gap: 14, listStyle: 'none', margin: 0, padding: 0 }}>
                      {logs.map(l => (
                        <li key={l._id} style={{ borderBottom: '1px solid var(--am-line)', paddingBottom: 12 }}>
                          <div className="ds-row" style={{ flexWrap: 'wrap' }}>
                            <Tag tone={l.new_value === 'verified' ? 'success' : l.new_value === 'rejected' ? 'danger' : 'neutral'}>{l.previous_value} → {l.new_value}</Tag>
                            <span className="ds-spacer" />
                            <span className="ds-muted" style={{ fontSize: 12.5 }}>{fmtDate(l.created_at, true)}</span>
                          </div>
                          <div className="ds-muted" style={{ fontSize: 13, marginTop: 4 }}>By {l.performed_by_name}</div>
                          {l.reason && <div style={{ fontSize: 13, marginTop: 2, color: 'var(--am-danger)' }}>Reason: {l.reason}</div>}
                        </li>
                      ))}
                    </ol>
                  )}
                </Card>
              )}
            </>}

            <div className="ds-row">
              <span className="ds-spacer" />
              <Button variant="ghost" href={f.user_type === 'pandit' ? '/pandits' : isMerch ? '/sellers' : `/accounts/${f.user_type === 'administrator' ? 'admins' : f.user_type === 'astrologer' ? 'astrologers' : 'customers'}`}>Back to list</Button>
              <Button type="submit" loading={busy === 'save'} disabled={!!busy}>Save changes</Button>
            </div>
          </form>

          {reviewed && (
            <aside style={{ flex: '1 1 280px', maxWidth: '100%', position: 'sticky', top: 16 }}>
              <Card title="Profile checklist" actions={<Tag tone={done === checks.length ? 'success' : 'warning'}>{done}/{checks.length}</Tag>}>
                <ul className="ds-stack" style={{ gap: 8, listStyle: 'none', margin: 0, padding: 0, fontSize: 13.5 }}>
                  {checks.map(c => (
                    <li key={c.label} className="ds-row">
                      <span aria-hidden>{c.ok ? '✅' : '❌'}</span>
                      <span className={c.ok ? undefined : 'ds-muted'}>{c.label}</span>
                      <span className="ds-sr">{c.ok ? 'complete' : 'missing'}</span>
                    </li>
                  ))}
                </ul>
                {done < checks.length && <p className="ds-hint" style={{ marginTop: 12 }}>⚠ Profile incomplete — approval will be refused until the server-required items are filled.</p>}
                <div style={{ borderTop: '1px solid var(--am-line)', marginTop: 14, paddingTop: 12, fontSize: 13.5 }}>
                  <strong>PAN document</strong>
                  {pan
                    ? <div style={{ marginTop: 8 }}><a href={pan} target="_blank" rel="noopener noreferrer">
                      {/* eslint-disable-next-line @next/next/no-img-element -- media URLs come from any host */}
                      <img src={pan} alt="PAN card" style={{ width: '100%', borderRadius: 10, border: '1px solid var(--am-line)' }} /></a>
                      <span className="ds-hint">Click to view full size</span></div>
                    : <div className="ds-muted" style={{ marginTop: 4 }}>No PAN card uploaded</div>}
                </div>
              </Card>
            </aside>
          )}
        </div>
      </div>

      {registration && id && <PanditRegistration id={id} onClose={() => setRegistration(false)} onSaved={() => { setRegistration(false); loadUser(); }} />}

      {rejectOpen && (
        <Modal title="Reject application" icon="⚠️" subtitle={f.full_name} onClose={closeReject}
          footer={<><Button variant="ghost" onClick={closeReject}>Cancel</Button>
            <Button variant="danger" loading={busy === 'reject'} onClick={reject}>Yes, reject application</Button></>}>
          <div className="ds-stack" style={{ gap: 16 }}>
            <p style={{ margin: 0, fontSize: 14 }}>The {typeLabel.toLowerCase()} is emailed this decision together with the reason below.</p>
            <Field label="Reason" htmlFor="rej-reason" required error={errors.rejection_reason}>
              <Select id="rej-reason" value={reason.sel} invalid={!!errors.rejection_reason} onChange={e => setReason({ ...reason, sel: e.target.value })}>
                <option value="">Select a reason…</option>
                {reasonsFor(f.user_type).map(r => <option key={r} value={r}>{r}</option>)}
              </Select>
            </Field>
            <Field label="Additional details" htmlFor="rej-details" required={reason.sel === OTHER} error={errors.custom_rejection_message}>
              <Textarea id="rej-details" rows={4} value={reason.custom} invalid={!!errors.custom_rejection_message} onChange={e => setReason({ ...reason, custom: e.target.value })}
                placeholder={reason.sel === OTHER ? 'Please provide the rejection reason...' : `Add any additional details or instructions for the ${typeLabel.toLowerCase()} (optional)...`} />
            </Field>
          </div>
        </Modal>
      )}
    </AdminLayout>
  );
}

function TimelineRow({ icon, label, when }: { icon: string; label: string; when: string }) {
  return (
    <li className="ds-row">
      <span aria-hidden>{icon}</span><span>{label}</span><span className="ds-spacer" /><span className="ds-muted" style={{ fontSize: 13 }}>{when}</span>
    </li>
  );
}

export default function EditUserPage() {
  return <Suspense><EditUser /></Suspense>;
}
