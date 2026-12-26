'use client';

import { Suspense, useEffect, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import AdminLayout from '@/components/admin/AdminLayout';
import { SectionHeader, Card, Button, Field, Select, toast } from '@/components/ds';
import { api } from '@/lib/admin-api';
import {
  type UserForm, type Errors, USER_TYPES, TYPE_LABEL, isExpert, isReviewed, blankForm, useAdminContext, useAstroOptions, validateUser, toPayload,
  IdentityFields, BirthFields, AddressFields, PracticeFields, RateFields, BankFields, PanField, PhotoPicker, ShopFields,
} from '../_user-form';

const LIST_PATH: Record<string, string> = { customer: '/accounts/customers', astrologer: '/accounts/astrologers', pandit: '/pandits', merch: '/sellers', administrator: '/accounts/admins' };

function AddUser({ initialType }: { initialType: string }) {
  const router = useRouter();
  const { access, commission } = useAdminContext();
  const [f, setF] = useState<UserForm>(() => blankForm(initialType));
  const [errors, setErrors] = useState<Errors>({});
  const [photo, setPhoto] = useState('');
  const [pan, setPan] = useState('');
  const [busy, setBusy] = useState(false);
  const isAstro = isExpert(f.user_type); // astrologer or pandit: same practice / KYC sections
  const isCustomer = f.user_type === 'customer';
  const isMerch = f.user_type === 'merch';
  const reviewed = isReviewed(f.user_type); // experts + sellers: verification, address, PAN, bank
  const opts = useAstroOptions(isAstro);
  const set = (p: Partial<UserForm>) => (p.user_type === 'pandit' ? router.push('/pandits?add=1') : setF(prev => ({ ...prev, ...p })));

  // default commission from settings
  useEffect(() => { if (commission) setF(prev => ({ ...prev, commission_percentage: { call: commission, chat: commission, video: commission } })); }, [commission]);

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    const errs = validateUser(f, 'create');
    const first = Object.keys(errs)[0];
    setErrors(errs);
    if (first) return toast.err(`Validation error: ${errs[first]}`);
    setBusy(true);
    try {
      await api('/api/users/create', { method: 'POST', body: toPayload(f) });
      toast.ok(`${TYPE_LABEL[f.user_type]} created`);
      router.push(LIST_PATH[f.user_type] || '/accounts/customers');
    } catch (err) {
      const m = (err as Error).message;
      if (/username/i.test(m)) setErrors({ username: m });
      toast.err(m);
      setBusy(false);
    }
  };

  const label = TYPE_LABEL[f.user_type] || 'User';
  return (
    <AdminLayout pageTitle="Add user">
      <form className="ds-stack" onSubmit={submit}>
        <SectionHeader icon="➕" title={`Add ${label.toLowerCase()}`}
          subtitle={reviewed ? `Creates a full ${label.toLowerCase()} profile. A welcome email is sent to the address below.` : 'Creates the account and sends a welcome email.'}
          actions={<Button variant="ghost" href={LIST_PATH[f.user_type] || '/accounts/customers'}>Cancel</Button>} />

        <Card title="Account" subtitle="Login details and role">
          <div className="ds-stack">
            <div className="ds-row" style={{ gap: 16, flexWrap: 'wrap' }}>
              <PhotoPicker f={f} set={set} name={f.full_name} preview={photo} setPreview={setPhoto} />
              <span className="ds-hint">Optional · chosen from the media library (JPG, PNG, WebP)</span>
            </div>
            <IdentityFields f={f} set={set} errors={errors} mode="create" access={access} />
            {(isCustomer || reviewed) && (
              <div className="ds-form">
                <Field label="Account status" htmlFor="u-status">
                  <Select id="u-status" value={f.account_status} onChange={e => set({ account_status: e.target.value })}>
                    <option value="active">Active</option><option value="inactive">Inactive</option><option value="banned">Banned</option>
                  </Select>
                </Field>
                {reviewed && (
                  <Field label="Verification status" htmlFor="u-ver" hint="Verified requires a PAN card">
                    <Select id="u-ver" value={f.verification_status} onChange={e => set({ verification_status: e.target.value })}>
                      <option value="pending">Pending</option><option value="verified">Verified</option><option value="rejected">Rejected</option>
                    </Select>
                  </Field>
                )}
              </div>
            )}
          </div>
        </Card>

        {isCustomer && <Card title="Birth details" subtitle="Used for kundli and reports"><BirthFields f={f} set={set} errors={errors} /></Card>}
        {isMerch && <Card title="Shop" subtitle="The seller's business details"><ShopFields f={f} set={set} errors={errors} /></Card>}
        {(isCustomer || reviewed) && <Card title="Address"><AddressFields f={f} set={set} errors={errors} /></Card>}
        {isAstro && <>
          <Card title="Practice" subtitle={`What customers see on the ${label.toLowerCase()}'s profile`}>
            <PracticeFields f={f} set={set} errors={errors} skills={opts.skills} languages={opts.languages} />
          </Card>
          <Card title="Rates & commission" subtitle={f.user_type === 'pandit' ? 'Optional · per-minute prices if this pandit also consults, and the platform share' : "Per-minute prices and the platform's share"}><RateFields f={f} set={set} errors={errors} /></Card>
        </>}
        {reviewed && <>
          <Card title="PAN card"><PanField set={set} errors={errors} preview={pan} setPreview={setPan} /></Card>
          <Card title="Bank details" subtitle={isMerch ? 'Used for payouts · required before approval' : 'Used for payouts'}><BankFields f={f} set={set} errors={errors} /></Card>
        </>}

        <div className="ds-row">
          <span className="ds-spacer" />
          <Button variant="ghost" href={LIST_PATH[f.user_type] || '/accounts/customers'}>Cancel</Button>
          <Button type="submit" variant="gold" loading={busy}>Create {label.toLowerCase()}</Button>
        </div>
      </form>
    </AdminLayout>
  );
}

// ?type= preselects the user type (remounts when it changes)
function FromQuery() {
  const t = useSearchParams()?.get('type') || '';
  const router = useRouter();
  useEffect(() => { if (t === 'pandit') router.replace('/pandits?add=1'); }, [t, router]); // pandits have their own six-step form
  if (t === 'pandit') return null;
  const type = (USER_TYPES as readonly string[]).includes(t) ? t : 'customer';
  return <AddUser key={type} initialType={type} />;
}

export default function AddUserPage() {
  return <Suspense><FromQuery /></Suspense>;
}
