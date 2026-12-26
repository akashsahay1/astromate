'use client';

// Shared fields, validation and data hooks for add-user and edit-user (same fields, same payload shape as before).
import React, { useEffect, useState } from 'react';
import MediaLibrary from '@/components/admin/MediaLibrary';
import { Field, Input, Select, Textarea, Toggle, ChipSelect, ChipInput, Button, Avatar } from '@/components/ds';
import { api } from '@/lib/admin-api';
import { canManageType } from '@/lib/manager-access';

export type UserForm = {
  user_id: string; username: string; profile_image_id: string; social_profile_image_url: string; pan_card_id: string;
  full_name: string; email_address: string; password: string; user_type: string; auth_type: string; phone_number: string; gender: string;
  date_of_birth: string; birth_time: string; birth_place: string; address: string; city: string; state: string; country: string; zip: string;
  account_status: string; is_online: boolean; is_featured: boolean; verification_status: string; verification_status_message: string;
  experience_years: number; bio: string; languages: string[]; qualifications: string[]; skills: string[];
  call_rate: number; chat_rate: number; video_rate: number;
  commission_percentage: { call: number; chat: number; video: number };
  bank_details: { account_holder_name: string; account_number: string; bank_name: string; ifsc_code: string };
  business_name: string; gst_number: string; // merch sellers
  upi_id: string;
  platform_fee_pct: string; // pandits & sellers: their own cut, '' = the default in Settings → General
};
export type Errors = Record<string, string>;
export type FormProps = { f: UserForm; set: (p: Partial<UserForm>) => void; errors: Errors };

export const USER_TYPES = ['customer', 'astrologer', 'pandit', 'merch', 'administrator'] as const; // managers have their own page (accounts/managers)
export const TYPE_LABEL: Record<string, string> = { customer: 'Customer', astrologer: 'Astrologer', pandit: 'Pandit', merch: 'Seller', manager: 'Manager', administrator: 'Administrator' };
/** Astrologers and pandits share the practice / KYC / review flow (pandit rates are optional). */
export const isExpert = (t?: string) => t === 'astrologer' || t === 'pandit';
/** Roles an admin approves: experts plus merch sellers (shop + KYC, no practice/rates). */
export const isReviewed = (t?: string) => isExpert(t) || t === 'merch';

// Same text/regex as src/lib/user-identity.ts (server-only module, can't be imported here); the server re-validates and checks uniqueness.
export const USERNAME_RULE = '3–15 characters: letters, numbers, dot or underscore; must start with a letter';
const USERNAME_RE = /^[A-Za-z][A-Za-z0-9._]{2,14}$/;

/** display_id (AST001…) is system-assigned and read-only; user_id is the fallback for older accounts. */
export const publicId = (u: { display_id?: string; user_id?: string }) => u.display_id || u.user_id || '';

/** Request body for create/update: everything in the form, with username only where it applies (astrologers/pandits, and only if typed). */
export const toPayload = (f: UserForm) => {
  const { username, ...rest } = f;
  return isExpert(f.user_type) && username.trim() ? { ...rest, username: username.trim() } : rest;
};

export const blankForm = (user_type: string, commission = 25): UserForm => ({
  user_id: '', username: '', profile_image_id: '', social_profile_image_url: '', pan_card_id: '',
  full_name: '', email_address: '', password: '', user_type, auth_type: 'email', phone_number: '', gender: 'male',
  date_of_birth: '', birth_time: '', birth_place: '', address: '', city: '', state: '', country: 'India', zip: '',
  account_status: 'active', is_online: false, is_featured: false, verification_status: 'pending', verification_status_message: '',
  experience_years: 0, bio: '', languages: [], qualifications: [], skills: [], call_rate: 0, chat_rate: 0, video_rate: 0,
  commission_percentage: { call: commission, chat: commission, video: commission },
  bank_details: { account_holder_name: '', account_number: '', bank_name: '', ifsc_code: '' },
  business_name: '', gst_number: '', upi_id: '', platform_fee_pct: '',
});

/** A manager's assigned modules (undefined for administrators) and the default commission from settings. */
export function useAdminContext() {
  const [ctx, setCtx] = useState<{ access?: string[]; commission: number | null }>({ commission: null });
  useEffect(() => {
    Promise.all([
      api<{ access?: string[] }>('/api/auth/check').catch(() => ({ access: [] as string[] })),
      api<{ config?: { commission?: { defaultRate?: number } } }>('/api/admin/settings/general').catch(() => ({ config: undefined })),
    ]).then(([a, s]) => setCtx({ access: a.access, commission: s.config?.commission?.defaultRate || 25 }));
  }, []);
  return ctx;
}

/** Active skills/languages for astrologers (loaded only when needed). */
export function useAstroOptions(enabled: boolean) {
  const [opts, setOpts] = useState<{ skills: string[]; languages: string[] }>({ skills: [], languages: [] });
  useEffect(() => {
    if (!enabled) return;
    api<{ data: { skills?: string[]; languages?: string[] } }>('/api/astrologer-options/active')
      .then(d => setOpts({ skills: d.data.skills || [], languages: d.data.languages || [] }))
      .catch(() => { /* chips stay empty; existing values still show */ });
  }, [enabled]);
  return opts;
}

/** Same rules as the old pages. `create`: password required for administrators; `edit`: password optional but min 6. */
export function validateUser(f: UserForm, mode: 'create' | 'edit'): Errors {
  const e: Errors = {};
  const blank = (v: string) => !v.trim();
  if (blank(f.full_name)) e.full_name = 'Full name is required';
  if (blank(f.email_address)) e.email_address = 'Email address is required';
  if (mode === 'create' && f.user_type === 'administrator' && f.password.length < 6) e.password = 'Password is required (minimum 6 characters)';
  if (mode === 'edit' && f.password && f.password.length < 6) e.password = 'Password must be at least 6 characters';
  // the API rejects these without a phone number (create: customers/astrologers/pandits/sellers, update: everyone)
  if (blank(f.phone_number) && (mode === 'edit' || f.user_type === 'customer' || isReviewed(f.user_type))) e.phone_number = 'Phone number is required';
  if (f.user_type === 'customer') {
    if (!f.date_of_birth) e.date_of_birth = 'Date of birth is required';
    if (!f.birth_time) e.birth_time = 'Birth time is required';
    if (blank(f.birth_place)) e.birth_place = 'Birth place is required';
  }
  if (f.user_type === 'merch') {
    if (blank(f.business_name)) e.business_name = 'Business / shop name is required';
    if (f.gst_number.trim() && !GST_RE.test(f.gst_number.trim().toUpperCase())) e.gst_number = 'Enter a valid 15-character GSTIN (e.g. 22AAAAA0000A1Z5) or leave it empty';
  }
  if (f.user_type === 'customer' || isReviewed(f.user_type)) {
    if (blank(f.address)) e.address = 'Address is required';
    if (blank(f.city)) e.city = 'City is required';
    if (blank(f.state)) e.state = 'State is required';
    if (blank(f.country)) e.country = 'Country is required';
    if (blank(f.zip)) e.zip = 'ZIP code is required';
  }
  if (isExpert(f.user_type)) {
    const un = f.username.trim();
    if (un && (!USERNAME_RE.test(un) || /[._]{2}/.test(un) || /[._]$/.test(un))) e.username = `Username must be ${USERNAME_RULE}`;
    if (f.user_type === 'astrologer') { // pandit rates are optional (0 = not offered)
      if (f.call_rate <= 0) e.call_rate = 'Call rate must be greater than 0';
      if (f.chat_rate <= 0) e.chat_rate = 'Chat rate must be greater than 0';
      if (f.video_rate <= 0) e.video_rate = 'Video rate must be greater than 0';
    }
  }
  if (isReviewed(f.user_type)) {
    // PAN is optional on the website/app, so it only blocks approval, not rejections or edits
    if (f.verification_status === 'verified' && !f.pan_card_id?.trim()) e.pan_card = `PAN card upload is required to approve this ${TYPE_LABEL[f.user_type].toLowerCase()}`;
    // sellers sign up with just a shop; their bank details are required only to approve them (format is still checked)
    const required = isExpert(f.user_type) || f.verification_status === 'verified';
    const b = f.bank_details;
    if (required && blank(b.account_holder_name)) e.account_holder_name = 'Account holder name is required';
    const acc = b.account_number.trim();
    if (!acc) { if (required) e.account_number = 'Account number is required'; }
    else if (!/^\d+$/.test(acc) || acc.length < 9 || acc.length > 18) e.account_number = 'Please enter a valid account number (9-18 digits)';
    if (required && blank(b.bank_name)) e.bank_name = 'Bank name is required';
    if (blank(b.ifsc_code)) { if (required) e.ifsc_code = 'IFSC code is required'; }
    else if (!/^[A-Z]{4}0[A-Z0-9]{6}$/.test(b.ifsc_code.trim())) e.ifsc_code = 'Please enter a valid IFSC code (e.g., SBIN0123456)';
    if (f.upi_id.trim() && !UPI_RE.test(f.upi_id.trim())) e.upi_id = 'Enter a UPI ID like name@bank';
    const fee = f.platform_fee_pct.trim();
    if (fee && !(Number(fee) >= 0 && Number(fee) <= 100)) e.platform_fee_pct = 'Between 0 and 100';
  }
  return e;
}
export const UPI_RE = /^[\w.-]{2,256}@[a-zA-Z]{2,64}$/;
const GST_RE = /^\d{2}[A-Z]{5}\d{4}[A-Z][A-Z\d]Z[A-Z\d]$/;

/** Which section/tab holds a field (to jump to the first error). */
export const sectionOf = (key: string) =>
  ['call_rate', 'chat_rate', 'video_rate'].includes(key) ? 'practice'
    : ['pan_card', 'account_holder_name', 'account_number', 'bank_name', 'ifsc_code', 'upi_id', 'platform_fee_pct'].includes(key) ? 'kyc' : 'profile';

/* ---------- field helpers ---------- */
type TxtProps = { id: string; label: string; value: string | number; onValue: (v: string) => void; error?: string; required?: boolean; full?: boolean; hint?: string }
  & Omit<React.InputHTMLAttributes<HTMLInputElement>, 'value' | 'id'>;
export function Txt({ id, label, value, onValue, error, required, full, hint, ...rest }: TxtProps) {
  return (
    <Field label={label} htmlFor={id} required={required} error={error} full={full} hint={hint}>
      <Input id={id} value={value} invalid={!!error} onChange={e => onValue(e.target.value)} {...rest} />
    </Field>
  );
}
const merge = (a: string[], b: string[]) => [...a, ...b.filter(x => !a.includes(x))];
const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);

/* ---------- sections ---------- */
export function IdentityFields({ f, set, errors, mode, access }: FormProps & { mode: 'create' | 'edit'; access?: string[] }) {
  const showPassword = mode === 'edit' || f.user_type === 'administrator';
  return (
    <div className="ds-form">
      <Field label="User type" htmlFor="u-type" required>
        <Select id="u-type" value={f.user_type} onChange={e => set({ user_type: e.target.value })}>
          {USER_TYPES.filter(t => !access || canManageType(access, t) || t === f.user_type).map(t => <option key={t} value={t}>{TYPE_LABEL[t]}</option>)}
        </Select>
      </Field>
      <Txt id="u-name" label="Full name" required value={f.full_name} onValue={v => set({ full_name: v })} error={errors.full_name} autoComplete="off" />
      <Txt id="u-email" label="Email address" type="email" required value={f.email_address} onValue={v => set({ email_address: v })} error={errors.email_address} autoComplete="off" />
      {showPassword && (
        <Txt id="u-pass" label={mode === 'edit' ? 'New password' : 'Password'} type="password" required={mode === 'create'} autoComplete="new-password"
          value={f.password} onValue={v => set({ password: v })} error={errors.password}
          hint={mode === 'edit' ? 'Leave empty to keep the current password' : 'Minimum 6 characters'} />
      )}
      <Txt id="u-phone" label="Phone number" type="tel" required={mode === 'edit' || f.user_type === 'customer' || isReviewed(f.user_type)}
        value={f.phone_number} onValue={v => set({ phone_number: v })} error={errors.phone_number} />
      {isExpert(f.user_type) && (
        <Txt id="u-username" label="Username" value={f.username} onValue={v => set({ username: v })} error={errors.username} autoComplete="off" maxLength={15}
          placeholder={mode === 'create' ? 'Auto-generated from the name if left blank' : undefined} hint={`Shown in the app instead of the full name · ${USERNAME_RULE}`} />
      )}
      <Field label="Gender" htmlFor="u-gender">
        <Select id="u-gender" value={f.gender} onChange={e => set({ gender: e.target.value })}>
          <option value="male">Male</option><option value="female">Female</option><option value="other">Other</option>
        </Select>
      </Field>
      {f.user_type === 'customer' && (
        <Field label="Authentication type" htmlFor="u-auth">
          <Select id="u-auth" value={f.auth_type} onChange={e => set({ auth_type: e.target.value })}>
            <option value="email">Email</option><option value="phone">Phone</option><option value="google">Google</option>
          </Select>
        </Field>
      )}
    </div>
  );
}

export function BirthFields({ f, set, errors }: FormProps) {
  return (
    <div className="ds-form">
      <Txt id="u-dob" label="Birth date" type="date" required value={f.date_of_birth} onValue={v => set({ date_of_birth: v })} error={errors.date_of_birth}
        min="1900-01-01" max={new Date().toISOString().slice(0, 10)} />
      <Txt id="u-btime" label="Birth time" required value={f.birth_time} onValue={v => set({ birth_time: v })} error={errors.birth_time} placeholder="07:30 AM" />
      <Txt id="u-bplace" label="Birth place" required full value={f.birth_place} onValue={v => set({ birth_place: v })} error={errors.birth_place} />
    </div>
  );
}

export function AddressFields({ f, set, errors }: FormProps) {
  return (
    <div className="ds-form">
      <Field label="Address" htmlFor="u-addr" required error={errors.address} full>
        <Textarea id="u-addr" rows={2} value={f.address} invalid={!!errors.address} onChange={e => set({ address: e.target.value })} />
      </Field>
      <Txt id="u-country" label="Country" required value={f.country} onValue={v => set({ country: v })} error={errors.country} />
      <Txt id="u-state" label="State" required value={f.state} onValue={v => set({ state: v })} error={errors.state} />
      <Txt id="u-city" label="City" required value={f.city} onValue={v => set({ city: v })} error={errors.city} />
      <Txt id="u-zip" label="ZIP code" required value={f.zip} onValue={v => set({ zip: v })} error={errors.zip} />
    </div>
  );
}

/** Merch seller's shop: business name (required) and optional GSTIN. */
export function ShopFields({ f, set, errors }: FormProps) {
  return (
    <div className="ds-form">
      <Txt id="u-business" label="Business / shop name" required value={f.business_name} onValue={v => set({ business_name: v })} error={errors.business_name}
        hint="Shown to admins on products and orders" />
      <Txt id="u-gst" label="GST number" value={f.gst_number} onValue={v => set({ gst_number: v.toUpperCase() })} error={errors.gst_number}
        maxLength={15} placeholder="Optional · e.g. 22AAAAA0000A1Z5" />
    </div>
  );
}

export function PracticeFields({ f, set, skills, languages }: FormProps & { skills: string[]; languages: string[] }) {
  const pandit = f.user_type === 'pandit';
  const who = pandit ? 'pandit' : 'astrologer';
  return (
    <div className="ds-form">
      <div className="ds-field is-full"><Toggle checked={f.is_featured} onChange={v => set({ is_featured: v })} label={`Featured ${who}: the big card on the app Home (only one at a time; turning this on removes it from the current one)`} /></div>
      <Field label="Bio" htmlFor="u-bio" hint="Professional background and specialization" full>
        <Textarea id="u-bio" rows={4} value={f.bio} onChange={e => set({ bio: e.target.value })} placeholder={`Brief description about the ${who}...`} />
      </Field>
      <Txt id="u-exp" label="Experience (years)" type="number" min={0} max={50} value={f.experience_years} onValue={v => set({ experience_years: Number(v) })} hint={pandit ? 'Years performing pujas and rituals' : 'Years of experience in astrology'} />
      <Field label="Qualifications" hint="Type and press Enter">
        <ChipInput value={f.qualifications} onChange={v => set({ qualifications: v.map(cap) })} placeholder="Add qualifications..." />
      </Field>
      {pandit ? (
        // ponytail: free-text until there is a managed puja-specialty list (astrologer skills don't apply)
        <Field label="Puja specialties" full hint={`${f.skills.length} added · type and press Enter, e.g. Satyanarayan Puja, Rudrabhishek, Mahamrityunjaya Jaap`}>
          <ChipInput value={f.skills} onChange={v => set({ skills: v.map(cap) })} placeholder="Add puja specialties..." />
        </Field>
      ) : (
        <Field label="Skills" full hint={`${f.skills.length} selected`}>
          <ChipSelect options={merge(skills, f.skills)} value={f.skills} onChange={v => set({ skills: v })} />
        </Field>
      )}
      <Field label="Languages" full hint={`${f.languages.length} selected`}>
        <ChipSelect options={merge(languages, f.languages)} value={f.languages} onChange={v => set({ languages: v })} />
      </Field>
    </div>
  );
}

export function RateFields({ f, set, errors }: FormProps) {
  const rate = (k: 'call_rate' | 'chat_rate' | 'video_rate', label: string) => (
    <Txt id={`u-${k}`} label={`${label} rate (₹/min)`} type="number" min={0} step="0.01" required={f.user_type === 'astrologer'} value={f[k]} onValue={v => set({ [k]: Number(v) })} error={errors[k]} />
  );
  const com = (k: 'call' | 'chat' | 'video', label: string) => (
    <Txt id={`u-com-${k}`} label={`${label} commission (%)`} type="number" min={0} max={100} value={f.commission_percentage[k]} hint="Platform commission percentage"
      onValue={v => set({ commission_percentage: { ...f.commission_percentage, [k]: Number(v) } })} />
  );
  return (
    <div className="ds-grid-3">
      {rate('call_rate', 'Call')}{rate('chat_rate', 'Chat')}{rate('video_rate', 'Video')}
      {com('call', 'Call')}{com('chat', 'Chat')}{com('video', 'Video')}
    </div>
  );
}

export function BankFields({ f, set, errors }: FormProps) {
  const required = isExpert(f.user_type) || f.verification_status === 'verified';
  const bank = (k: keyof UserForm['bank_details'], label: string, placeholder: string, hint?: string) => (
    <Txt id={`u-${k}`} label={label} required={required} value={f.bank_details[k]} placeholder={placeholder} hint={hint} error={errors[k]}
      onValue={v => set({ bank_details: { ...f.bank_details, [k]: v } })} />
  );
  return (
    <div className="ds-form">
      {bank('account_holder_name', 'Account holder name', 'Full name as per bank records')}
      {bank('account_number', 'Account number', 'Bank account number')}
      {bank('bank_name', 'Bank name', 'Bank name')}
      {bank('ifsc_code', 'IFSC code', 'e.g. SBIN0123456', '11-character IFSC code for fund transfers')}
      <Txt id="u-upi" label="UPI ID" value={f.upi_id} placeholder="name@bank" hint="Optional · payouts can go here instead of the bank" error={errors.upi_id} onValue={v => set({ upi_id: v.trim() })} />
      {(f.user_type === 'pandit' || f.user_type === 'merch') && (
        <Txt id="u-fee-pct" label="Platform fee (%)" type="number" min={0} max={100} value={f.platform_fee_pct} error={errors.platform_fee_pct}
          placeholder="Default" hint={`Astromate's cut of ${f.user_type === 'pandit' ? 'bookings without a ₹ fee' : 'each delivered item'}. Leave empty for the default in Settings.`}
          onValue={v => set({ platform_fee_pct: v })} />
      )}
    </div>
  );
}

/** PAN card document picked from the media library. */
export function PanField({ set, errors, preview, setPreview }: Omit<FormProps, 'f'> & { preview: string; setPreview: (u: string) => void }) {
  const [open, setOpen] = useState(false);
  return (
    <Field label="PAN card" error={errors.pan_card} hint="Required before approval" full>
      <div className="ds-row" style={{ alignItems: 'flex-start', gap: 16 }}>
        {preview ? (
          <a href={preview} target="_blank" rel="noopener noreferrer" title="Open full size">
            {/* eslint-disable-next-line @next/next/no-img-element -- media URLs come from any host */}
            <img src={preview} alt="PAN card" style={{ width: 260, maxWidth: '100%', borderRadius: 12, border: '1px solid var(--am-line)', objectFit: 'cover', display: 'block' }} />
          </a>
        ) : (
          <button type="button" onClick={() => setOpen(true)} className="ds-empty"
            style={{ width: 260, maxWidth: '100%', border: '2px dashed var(--am-line)', borderRadius: 12, background: 'transparent', cursor: 'pointer' }}>
            <span aria-hidden style={{ fontSize: 28 }}>🪪</span><br />Choose PAN card
          </button>
        )}
        <div className="ds-stack" style={{ gap: 8 }}>
          <Button variant="soft" size="sm" onClick={() => setOpen(true)}>{preview ? 'Replace' : 'Choose from media library'}</Button>
          {preview && <Button variant="ghost" size="sm" onClick={() => { set({ pan_card_id: '' }); setPreview(''); }}>Remove</Button>}
        </div>
      </div>
      <MediaLibrary isOpen={open} onClose={() => setOpen(false)} selectedImage={preview}
        onSelect={(url, mediaId) => { set({ pan_card_id: mediaId || '' }); setPreview(url); setOpen(false); }} />
    </Field>
  );
}

/** Profile image picked from the media library (avatar + change/remove). */
export function PhotoPicker({ f, set, name, preview, setPreview, size = 72 }: Omit<FormProps, 'errors'> & { name: string; preview: string; setPreview: (u: string) => void; size?: number }) {
  const [open, setOpen] = useState(false);
  return (
    <>
      <button type="button" onClick={() => setOpen(true)} aria-label="Change profile photo" style={{ border: 0, padding: 0, background: 'none', cursor: 'pointer', borderRadius: '50%' }}>
        <Avatar name={name || f.full_name} src={preview || null} size={size} />
      </button>
      <MediaLibrary isOpen={open} onClose={() => setOpen(false)} selectedImage={preview}
        onSelect={(url, mediaId) => { set({ profile_image_id: mediaId || '', social_profile_image_url: '' }); setPreview(url); setOpen(false); }} />
      <span className="ds-row" style={{ gap: 6 }}>
        <Button variant="soft" size="sm" onClick={() => setOpen(true)}>{preview ? 'Change photo' : 'Add photo'}</Button>
        {preview && <Button variant="ghost" size="sm" onClick={() => { set({ profile_image_id: '', social_profile_image_url: '' }); setPreview(''); }}>Remove</Button>}
      </span>
    </>
  );
}
