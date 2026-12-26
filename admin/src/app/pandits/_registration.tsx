'use client';

// Pandit registration / edit: the client's six steps (AdminPanel.jsx PanditRegistrationModal).
// Used by the Pandits list and by the pandit's full profile page.
import React, { useEffect, useRef, useState } from 'react';
import { Avatar, Button, Card, Field, Input, KV, Modal, SearchBox, Select, Spinner, Tag, Textarea, inr, toast } from '@/components/ds';
import { api } from '@/lib/admin-api';
import {
  blankPandit, panditForm, servicesFor, stepError, EXPERIENCE_OPTIONS, PANDIT_CATEGORIES, PANDIT_CITIES, PANDIT_LANGUAGES, PANDIT_TITLES, WEEKDAYS,
  type PanditForm, type PanditProfile,
} from '@/lib/pandit-profile';

const STEPS = ['Profile', 'Category', 'Services', 'Cities', 'Availability', 'Languages'];
const day = (d: string) => d[0] + d.slice(1).toLowerCase();
const flip = (a: string[], x: string) => (a.includes(x) ? a.filter(v => v !== x) : [...a, x]);
const Head = ({ title, text }: { title: string; text: string }) => <><h4 className="ds-steps-title">{title}</h4><p className="ds-steps-sub">{text}</p></>;
const Chips = ({ options, value, onPick, label }: { options: string[]; value: string[]; onPick: (v: string) => void; label?: (v: string) => string }) => (
  <div className="ds-chips">{options.map(o => (
    <button key={o} type="button" className={`ds-chip${value.includes(o) ? ' is-on' : ''}`} aria-pressed={value.includes(o)} onClick={() => onPick(o)}>{value.includes(o) ? '✓ ' : ''}{label ? label(o) : o}</button>
  ))}</div>
);

export default function PanditRegistration({ id, onClose, onSaved }: { id?: string; onClose: () => void; onSaved: () => void }) {
  const [f, setF] = useState<PanditForm | null>(id ? null : blankPandit);
  const [step, setStep] = useState(1);
  const [photo, setPhoto] = useState<{ url: string; file?: File }>({ url: '' });
  const [aadhaarOnFile, setAadhaarOnFile] = useState('');
  const [search, setSearch] = useState('');
  const [city, setCity] = useState('');
  const [busy, setBusy] = useState(false);
  const steps = useRef<HTMLOListElement>(null);
  useEffect(() => { steps.current?.parentElement?.scrollTo(0, 0); }, [step]); // every step starts at the top
  const set = (p: Partial<PanditForm>) => setF(prev => (prev ? { ...prev, ...p } : prev));

  useEffect(() => {
    if (!id) return;
    api<{ user: Record<string, unknown> }>(`/api/users/${id}`).then(({ user }) => {
      setF(panditForm(user));
      setPhoto({ url: String(user.profile_image || '') });
      setAadhaarOnFile(String(user.aadhaar_masked || ''));
    }).catch(e => { toast.err((e as Error).message); onClose(); });
  }, [id]); // eslint-disable-line react-hooks/exhaustive-deps -- load once per pandit

  const next = async () => {
    if (!f) return;
    const problem = stepError(f, step);
    if (problem) return toast.err(problem);
    if (step < STEPS.length) return setStep(step + 1);
    setBusy(true);
    try {
      let profile_image_id: string | undefined;
      if (photo.file) {
        const form = new FormData();
        form.append('file', photo.file);
        profile_image_id = (await api<{ media_id: string }>('/api/admin/media/upload', { form })).media_id;
      }
      await api(`/api/admin/pandits${id ? `/${id}` : ''}`, { method: id ? 'PUT' : 'POST', body: { ...f, profile_image_id } });
      toast.ok(id ? 'Pandit details updated' : 'Pandit registered. Bank details and PAN card are needed before approval.');
      onSaved();
    } catch (e) { toast.err((e as Error).message); setBusy(false); }
  };

  const setCategories = (categories: string[]) => {
    const offered = servicesFor(categories).map(s => s.id);
    set({ categories, services: f!.services.filter(s => offered.includes(s.id)) });
  };
  const addCity = (c: string) => {
    const name = c.trim();
    if (name && !f!.service_cities.some(x => x.toLowerCase() === name.toLowerCase())) set({ service_cities: [...f!.service_cities, name] });
    setCity('');
  };
  const txt = (key: 'first_name' | 'last_name' | 'phone' | 'email' | 'aadhaar' | 'city', label: string, placeholder: string, rest: React.ComponentProps<typeof Input> & { required?: boolean; digits?: number; hint?: string } = {}) => {
    const { required, digits, hint, ...input } = rest;
    return (
      <Field label={label} htmlFor={`pr-${key}`} required={required} hint={hint}>
        <Input id={`pr-${key}`} value={f![key]} placeholder={placeholder} autoComplete="off" {...(digits && { inputMode: 'numeric' as const })} {...input}
          onChange={e => set({ [key]: digits ? e.target.value.replace(/\D/g, '').slice(0, digits) : e.target.value })} />
      </Field>
    );
  };

  const groups = f ? servicesFor(f.categories).filter(s => `${s.name} ${s.hindi}`.toLowerCase().includes(search.trim().toLowerCase())) : [];
  const matches = city.trim() ? PANDIT_CITIES.filter(c => c.toLowerCase().includes(city.trim().toLowerCase()) && !f?.service_cities.includes(c)) : [];

  return (
    <Modal large icon="🕉️" title={id ? 'Edit Pandit Profile' : 'Pandit Registration'} subtitle={`Step ${step} of ${STEPS.length}: ${STEPS[step - 1]}`} onClose={onClose}
      footer={<>
        <Button variant="ghost" disabled={busy} onClick={() => (step > 1 ? setStep(step - 1) : onClose())}>← {step === 1 ? 'Cancel' : 'Back'}</Button>
        <span className="ds-spacer" />
        <Button variant={step === STEPS.length ? 'gold' : 'primary'} loading={busy} disabled={!f} onClick={next}>
          {step === STEPS.length ? (id ? '✅ Save Changes' : '✅ Submit Registration') : step === 3 ? 'Save & Proceed →' : 'Next →'}
        </Button>
      </>}>
      <ol className="ds-steps" ref={steps}>{STEPS.map((label, i) => (
        <li key={label} className={i + 1 < step ? 'is-done' : i + 1 === step ? 'is-on' : ''} aria-current={i + 1 === step ? 'step' : undefined}>
          <button type="button" disabled={i + 1 >= step} onClick={() => setStep(i + 1)} aria-label={`Step ${i + 1}: ${label}`}>{i + 1 < step ? '✓' : i + 1}</button>{label}
        </li>
      ))}</ol>

      {!f ? <Spinner /> : <>
        {step === 1 && (
          <div className="ds-stack" style={{ gap: 16 }}>
            <label style={{ alignSelf: 'center', position: 'relative', cursor: 'pointer' }} title="Choose a photo">
              <Avatar name={f.first_name || 'P'} src={photo.url || null} size={92} />
              <span aria-hidden style={{ position: 'absolute', right: -2, bottom: -2, display: 'grid', placeItems: 'center', width: 30, height: 30, borderRadius: '50%', background: '#fff', boxShadow: 'var(--am-shadow)' }}>✏️</span>
              <input type="file" accept="image/jpeg,image/png,image/webp" className="ds-sr" aria-label="Profile photo" onChange={e => {
                const file = e.target.files?.[0];
                if (!file) return;
                if (file.size > 10 * 1024 * 1024) return toast.err('The photo must be smaller than 10 MB');
                setPhoto({ file, url: URL.createObjectURL(file) });
              }} />
            </label>
            <Field label="Title"><Chips options={PANDIT_TITLES} value={[f.title]} onPick={t => set({ title: f.title === t ? '' : t })} /></Field>
            <div className="ds-form">
              {txt('first_name', 'First Name', 'Enter first name', { required: true, maxLength: 50 })}
              {txt('last_name', 'Last Name', 'Enter last name', { required: true, maxLength: 50 })}
              {txt('phone', 'Phone Number', '9876543210', { digits: 10, type: 'tel', hint: 'Phone or email is needed to log in' })}
              {txt('email', 'Email', 'pandit@email.com', { type: 'email' })}
              {txt('aadhaar', 'Aadhaar Card Number', aadhaarOnFile || 'Enter 12-digit Aadhaar number', { digits: 12, hint: aadhaarOnFile ? `Saved: ${aadhaarOnFile}. Type a new number only to replace it.` : 'Only the last 4 digits are shown after saving' })}
              <Field label="Experience" htmlFor="pr-exp" required>
                <Select id="pr-exp" value={f.experience} onChange={e => set({ experience: e.target.value })}>
                  <option value="">Select Experience</option>{EXPERIENCE_OPTIONS.map(o => <option key={o}>{o}</option>)}
                </Select>
              </Field>
              {txt('city', 'Home City', 'Enter city')}
              <Field label="About" htmlFor="pr-about" full hint="Shown to customers. At least 50 characters are needed before approval.">
                <Textarea id="pr-about" rows={3} value={f.about} placeholder="Write about the pandit here" onChange={e => set({ about: e.target.value })} />
              </Field>
              <Field label="✨ Benefits of This Puja (optional)" htmlFor="pr-benefits" full hint="Har benefit alag line mein likhein">
                <Textarea id="pr-benefits" rows={4} value={f.benefits} placeholder={'Obstacles aur badhayein door hoti hain\nSukh-samridhi aur shanti milti hai'} onChange={e => set({ benefits: e.target.value })} />
              </Field>
            </div>
            <label className="ds-row" style={{ alignItems: 'flex-start', flexWrap: 'nowrap', gap: 10, fontSize: 13.5, cursor: 'pointer' }}>
              <input type="checkbox" checked={f.agree_terms} onChange={e => set({ agree_terms: e.target.checked })} style={{ width: 18, height: 18, flex: 'none', accentColor: 'var(--am-indigo)' }} />
              <span>I understand that my fee includes service charges of Astromate (मैं स्वीकार करता हूं कि मेरी दक्षिणा में Astromate के सेवा शुल्क सम्मिलित हैं) *</span>
            </label>
          </div>
        )}

        {step === 2 && <>
          <Head title="Select a Category" text="Please select all the categories in which the pandit performs the Pooja" />
          <div className="ds-picks">{PANDIT_CATEGORIES.map(c => {
            const on = f.categories.includes(c.id);
            return (
              <div key={c.id} className={`ds-pick${on ? ' is-on' : ''}`}>
                <button type="button" aria-pressed={on} onClick={() => setCategories(flip(f.categories, c.id))}>
                  <span className="ds-pick-icon" aria-hidden>{c.icon}</span>
                  <span><strong>{c.name}</strong><small>({c.hindi})</small><small>{c.desc}</small></span>
                  {on && <em>✓</em>}
                </button>
              </div>
            );
          })}</div>
        </>}

        {step === 3 && <>
          <Head title="Services" text="Please select all the services the pandit performs, with dakshina and hours" />
          <SearchBox value={search} onChange={setSearch} placeholder="Search Service" />
          {PANDIT_CATEGORIES.filter(c => groups.some(s => s.cat === c.id)).map(c => (
            <section key={c.id}>
              <h5 className="ds-group-title">{c.name} <span>({c.hindi})</span></h5>
              <div className="ds-picks">{groups.filter(s => s.cat === c.id).map(s => {
                const sel = f.services.find(x => x.id === s.id);
                const upd = (p: { dakshina?: string; hours?: string }) => set({ services: f.services.map(x => (x.id === s.id ? { ...x, ...p } : x)) });
                return (
                  <div key={s.id} className={`ds-pick${sel ? ' is-on' : ''}`}>
                    <button type="button" aria-pressed={!!sel} onClick={() => set({ services: sel ? f.services.filter(x => x.id !== s.id) : [...f.services, { id: s.id, dakshina: '', hours: '' }] })}>
                      <span className="ds-pick-icon" aria-hidden>{c.icon}</span>
                      <span><strong>{s.name}</strong><small>({s.hindi})</small></span>
                      {sel && <em>✓</em>}
                    </button>
                    {sel && (
                      <div className="ds-pick-extra">
                        <Input aria-label={`Dakshina for ${s.name} in rupees`} placeholder="₹ Dakshina" inputMode="numeric" value={sel.dakshina} onChange={e => upd({ dakshina: e.target.value.replace(/\D/g, '').slice(0, 7) })} />
                        <Input aria-label={`Hours for ${s.name}`} placeholder="Hours" inputMode="decimal" value={sel.hours} onChange={e => upd({ hours: e.target.value.replace(/[^\d.]/g, '').slice(0, 5) })} />
                      </div>
                    )}
                  </div>
                );
              })}</div>
            </section>
          ))}
          {!groups.length && <p className="ds-steps-sub" style={{ marginTop: 18 }}>No service matches your search</p>}
          {f.services.length > 0 && <p className="ds-steps-sub" style={{ margin: '18px 0 0' }}><Tag tone="success">{f.services.length} Services selected</Tag></p>}
        </>}

        {step === 4 && <>
          <Head title="Service Cities" text="Please select the cities where the pandit will provide services" />
          <div className="ds-row" style={{ flexWrap: 'nowrap' }}>
            <Input aria-label="Search city" placeholder="📍 Search city, or type any city and press Add" value={city} onChange={e => setCity(e.target.value)} onKeyDown={e => { if (e.key === 'Enter') { e.preventDefault(); addCity(matches.length === 1 ? matches[0] : city); } }} />
            <Button variant="soft" disabled={!city.trim()} onClick={() => addCity(city)}>Add</Button>
          </div>
          {matches.length > 0 && <div style={{ marginTop: 10 }}><Chips options={matches} value={[]} onPick={addCity} /></div>}
          {f.service_cities.length === 0 ? <p className="ds-steps-sub" style={{ margin: '22px 0' }}>No service city selected</p> : <>
            <h5 className="ds-group-title">Selected {f.service_cities.length > 1 ? 'Cities' : 'City'}</h5>
            <div className="ds-stack" style={{ gap: 8 }}>{f.service_cities.map(c => (
              <div key={c} className="ds-row" style={{ padding: '10px 14px', border: '1px solid var(--am-line)', borderRadius: 12 }}>
                <span>📍 <strong>{c}</strong></span><span className="ds-spacer" />
                <Button variant="ghost" size="sm" onClick={() => set({ service_cities: f.service_cities.filter(x => x !== c) })}>Remove</Button>
              </div>
            ))}</div>
          </>}
          <h5 className="ds-group-title">Quick add</h5>
          <Chips options={PANDIT_CITIES.slice(0, 10)} value={f.service_cities} onPick={c => set({ service_cities: flip(f.service_cities, c) })} />
        </>}

        {step === 5 && <>
          <Head title="Weekly Availability" text="Choose the weekdays on which the pandit is available" />
          <Chips options={WEEKDAYS} value={f.availability} label={day} onPick={d => set({ availability: WEEKDAYS.filter(w => flip(f.availability, d).includes(w)) })} />
          <div style={{ marginTop: 14 }}><Button variant="soft" onClick={() => set({ availability: f.availability.length === 7 ? [] : [...WEEKDAYS] })}>{f.availability.length === 7 ? '✓ All Selected' : 'All'}</Button></div>
          {f.availability.length > 0 && <p className="ds-hint" style={{ marginTop: 14 }}>{f.availability.length} days selected: {f.availability.map(d => day(d).slice(0, 3)).join(', ')}</p>}
        </>}

        {step === 6 && <>
          <Head title="Select Languages" text="Please select all the languages in which the pandit performs the Pooja" />
          <Chips options={[...PANDIT_LANGUAGES, ...f.languages.filter(l => !PANDIT_LANGUAGES.includes(l))]} value={f.languages} onPick={l => set({ languages: flip(f.languages, l) })} />
          {f.languages.length > 0 && <p className="ds-hint" style={{ marginTop: 14 }}>{f.languages.length} languages: {f.languages.join(', ')}</p>}
        </>}
      </>}
    </Modal>
  );
}

/** Saved registration answers, for the pandit's drawer and full profile. */
export function PanditDetails({ user }: { user: Record<string, unknown> }) {
  const p = user.pandit_profile as PanditProfile | undefined;
  if (!p) return <Card title="Registration"><p className="ds-muted" style={{ margin: 0, fontSize: 13.5 }}>Category, services, cities and available days are not filled in yet. Use Edit to add them.</p></Card>;
  const benefits = p.benefits.split('\n').map(b => b.replace(/^[•\-*\s]+/, '').trim()).filter(Boolean);
  return <>
    <Card title="🪔 Category"><div className="ds-chips">{PANDIT_CATEGORIES.filter(c => p.categories.includes(c.id)).map(c => <Tag key={c.id}>{c.icon} {c.name}</Tag>)}</div></Card>
    <Card title="Puja services">
      <KV rows={p.services.map(s => [s.name, [s.dakshina ? `Dakshina ${inr(s.dakshina)}` : '', s.hours ? `${s.hours} hr` : ''].filter(Boolean).join(' · ') || 'Dakshina not set'])} />
    </Card>
    <Card title="Cities, days & ID">
      <KV rows={[['Service cities', p.service_cities.join(', ')], ['Available', p.availability.length === 7 ? 'All days' : p.availability.map(day).join(', ')], ['Experience', p.experience], ['Aadhaar', String(user.aadhaar_masked || 'Not provided')]]} />
    </Card>
    {benefits.length > 0 && <Card title="✨ Benefits of This Puja"><ul style={{ margin: 0, paddingLeft: 18, fontSize: 13.5 }}>{benefits.map(b => <li key={b}>{b}</li>)}</ul></Card>}
  </>;
}
