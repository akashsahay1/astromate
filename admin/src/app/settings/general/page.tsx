'use client';

import { useCallback, useEffect, useState } from 'react';
import AdminLayout from '@/components/admin/AdminLayout';
import { SectionHeader, Card, Button, Field, Input, Select, Spinner, Tag, toast } from '@/components/ds';
import { api } from '@/lib/admin-api';

// Shape stored in app_settings {type:'general'}; payment code reads razorpay.keyId / razorpay.keySecret from here.
type Config = {
  razorpay: { keyId: string; keySecret: string; webhookSecret?: string; environment: 'test' | 'live' };
  app: { name: string; version: string; minSupportedVersion: string };
  commission: { defaultRate: number; panditRate: number; sellerRate: number; gstRate: number; minimumPayout: number };
};
const DEFAULTS: Config = {
  razorpay: { keyId: '', keySecret: '', webhookSecret: '', environment: 'test' },
  app: { name: 'Astromate', version: '1.0.0', minSupportedVersion: '1.0.0' },
  commission: { defaultRate: 25, panditRate: 10, sellerRate: 15, gstRate: 18, minimumPayout: 1000 },
};

export default function GeneralSettingsPage() {
  const [config, setConfig] = useState<Config>(DEFAULTS);
  const [saved, setSaved] = useState<Config>(DEFAULTS);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [showSecret, setShowSecret] = useState(false);
  const [errors, setErrors] = useState<{ keyId?: string; keySecret?: string }>({});

  const load = useCallback(async () => {
    setLoading(true);
    try {
      const r = await api<{ config?: Config }>('/api/admin/settings/general');
      if (r.config) { const c = { ...r.config, commission: { ...DEFAULTS.commission, ...r.config.commission } }; setConfig(c); setSaved(c); } // older saves lack the pandit/seller rates
    } catch (e) { toast.err(`Could not load settings: ${(e as Error).message}`); } finally { setLoading(false); }
  }, []);
  useEffect(() => { load(); }, [load]);

  const set = <S extends keyof Config>(section: S, field: keyof Config[S], value: Config[S][keyof Config[S]]) =>
    setConfig(c => ({ ...c, [section]: { ...c[section], [field]: value } }));
  const num = (v: string) => (v === '' ? 0 : Number(v));
  const dirty = JSON.stringify(config) !== JSON.stringify(saved);

  const save = async (e?: React.FormEvent) => {
    e?.preventDefault();
    const errs = {
      keyId: config.razorpay.keyId.trim() ? undefined : 'Key ID is required',
      keySecret: config.razorpay.keySecret.trim() ? undefined : 'Key secret is required',
    };
    setErrors(errs);
    if (errs.keyId || errs.keySecret) return toast.err('Razorpay Key ID and Secret are required');
    setSaving(true);
    try {
      await api('/api/admin/settings/general', { body: config });
      setSaved(config);
      toast.ok('Settings saved');
    } catch (err) { toast.err((err as Error).message); } finally { setSaving(false); }
  };

  const keyMode = config.razorpay.keyId.startsWith('rzp_live_') ? 'live' : config.razorpay.keyId.startsWith('rzp_test_') ? 'test' : null;

  return (
    <AdminLayout pageTitle="General Settings">
      <div className="ds-stack">
        <SectionHeader icon="⚙️" title="General Settings" subtitle="Payment gateway, app versions and business rules." />

        {loading ? <Card><Spinner label="Loading settings…" /></Card> : (
          <form className="ds-stack" onSubmit={save} style={{ maxWidth: 920 }}>
            <Card title="💳 Payment gateway" subtitle="Razorpay keys used for wallet recharges and orders."
              actions={<Tag tone={config.razorpay.environment === 'live' ? 'success' : 'warning'} dot>{config.razorpay.environment === 'live' ? 'Live' : 'Test mode'}</Tag>}>
              <div className="ds-form">
                <Field label="Environment" htmlFor="rz-env" full>
                  <Select id="rz-env" value={config.razorpay.environment} onChange={e => set('razorpay', 'environment', e.target.value as 'test' | 'live')}>
                    <option value="test">Test</option><option value="live">Live</option>
                  </Select>
                </Field>
                <Field label="Razorpay Key ID" required htmlFor="rz-id" error={errors.keyId}
                  hint={keyMode && keyMode !== config.razorpay.environment ? `This looks like a ${keyMode} key but the environment is ${config.razorpay.environment}.` : undefined}>
                  <Input id="rz-id" autoComplete="off" spellCheck={false} value={config.razorpay.keyId} invalid={!!errors.keyId}
                    placeholder="rzp_test_xxxxxxxx or rzp_live_xxxxxxxx" onChange={e => set('razorpay', 'keyId', e.target.value)} />
                </Field>
                <Field label="Razorpay Key Secret" required htmlFor="rz-secret" error={errors.keySecret}>
                  <div className="ds-row" style={{ flexWrap: 'nowrap', gap: 8 }}>
                    <Input id="rz-secret" type={showSecret ? 'text' : 'password'} autoComplete="new-password" spellCheck={false} invalid={!!errors.keySecret}
                      value={config.razorpay.keySecret} placeholder="Enter Razorpay secret key" onChange={e => set('razorpay', 'keySecret', e.target.value)} />
                    <Button variant="icon" onClick={() => setShowSecret(v => !v)} aria-label={showSecret ? 'Hide key secret' : 'Show key secret'} aria-pressed={showSecret}>
                      {showSecret ? '🙈' : '👁'}
                    </Button>
                  </div>
                </Field>
                <Field label="Webhook secret" htmlFor="rz-webhook" full
                  hint="Razorpay Dashboard → Settings → Webhooks → Add webhook: URL https://api.astromate.online/api/payments/razorpay/webhook, event payment.captured, and the same secret here. Credits payments even if the app closes mid-payment.">
                  <Input id="rz-webhook" type={showSecret ? 'text' : 'password'} autoComplete="new-password" spellCheck={false}
                    value={config.razorpay.webhookSecret || ''} placeholder="Webhook secret (optional but recommended)" onChange={e => set('razorpay', 'webhookSecret', e.target.value)} />
                </Field>
              </div>
            </Card>

            <Card title="📱 App" subtitle="Shown in the apps; minimum version forces older apps to update.">
              <div className="ds-form">
                <Field label="App name" htmlFor="app-name" full>
                  <Input id="app-name" value={config.app.name} onChange={e => set('app', 'name', e.target.value)} />
                </Field>
                <Field label="Current version" htmlFor="app-ver">
                  <Input id="app-ver" value={config.app.version} onChange={e => set('app', 'version', e.target.value)} />
                </Field>
                <Field label="Minimum supported version" htmlFor="app-min">
                  <Input id="app-min" value={config.app.minSupportedVersion} onChange={e => set('app', 'minSupportedVersion', e.target.value)} />
                </Field>
              </div>
            </Card>

            <Card title="💼 Business" subtitle="Astromate's cut, tax and payouts. A rate set on a person's own profile wins over these.">
              <div className="ds-form">
                <Field label="Astrologer commission (%)" htmlFor="b-rate" hint="Platform's share of each session and price-plan booking">
                  <Input id="b-rate" type="number" min={0} max={100} value={config.commission.defaultRate} onChange={e => set('commission', 'defaultRate', num(e.target.value))} />
                </Field>
                <Field label="Pandit platform fee (%)" htmlFor="b-pandit" hint="Taken from puja and mantra bookings that have no ₹ platform fee of their own">
                  <Input id="b-pandit" type="number" min={0} max={100} value={config.commission.panditRate} onChange={e => set('commission', 'panditRate', num(e.target.value))} />
                </Field>
                <Field label="Seller commission (%)" htmlFor="b-seller" hint="Taken from the item price without GST, on delivered orders (GST and delivery are not the seller's)">
                  <Input id="b-seller" type="number" min={0} max={100} value={config.commission.sellerRate} onChange={e => set('commission', 'sellerRate', num(e.target.value))} />
                </Field>
                <Field label="GST (%)" htmlFor="b-gst" hint="Already inside every price you enter; it is shown on bills, never added on top">
                  <Input id="b-gst" type="number" min={0} max={50} value={config.commission.gstRate} onChange={e => set('commission', 'gstRate', num(e.target.value))} />
                </Field>
                <Field label="Minimum payout (₹)" htmlFor="b-payout" hint="Smallest withdrawal for astrologers, pandits and sellers">
                  <Input id="b-payout" type="number" min={0} value={config.commission.minimumPayout} onChange={e => set('commission', 'minimumPayout', num(e.target.value))} />
                </Field>
              </div>
            </Card>

            <div className="ds-row" style={{ position: 'sticky', bottom: 0, justifyContent: 'flex-end', padding: '12px 0', background: 'var(--am-page)', zIndex: 2 }}>
              {dirty && <span className="ds-muted" style={{ marginRight: 'auto', fontSize: 13 }}>Unsaved changes</span>}
              <Button variant="ghost" disabled={!dirty || saving} onClick={() => { setConfig(saved); setErrors({}); }}>Cancel</Button>
              <Button type="submit" variant="gold" loading={saving} disabled={!dirty}>Save changes</Button>
            </div>
          </form>
        )}
        <TestPhonesCard />
      </div>
    </AdminLayout>
  );
}

type TestPhone = { phone: string; code: string };

// Firebase phone-login test numbers: no SMS is sent, the fixed code logs in. Saved straight to Firebase.
function TestPhonesCard() {
  const [rows, setRows] = useState<TestPhone[]>([]);
  const [saved, setSaved] = useState<TestPhone[]>([]);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    api<{ data?: TestPhone[] }>('/api/admin/test-phones')
      .then(r => { setRows(r.data || []); setSaved(r.data || []); })
      .catch(e => toast.err(`Could not load test numbers: ${(e as Error).message}`))
      .finally(() => setLoading(false));
  }, []);

  const edit = (i: number, k: keyof TestPhone, v: string) => setRows(rs => rs.map((r, j) => (j === i ? { ...r, [k]: v } : r)));
  const dirty = JSON.stringify(rows) !== JSON.stringify(saved);
  const save = async () => {
    setSaving(true);
    try {
      const r = await api<{ data?: TestPhone[] }>('/api/admin/test-phones', { method: 'PUT', body: { numbers: rows } });
      setRows(r.data || []); setSaved(r.data || []);
      toast.ok('Test numbers saved');
    } catch (e) { toast.err((e as Error).message); } finally { setSaving(false); }
  };

  return (
    <div style={{ maxWidth: 920 }}><Card title="🧪 Test phone numbers"
      subtitle="For testing login and number change: these numbers get no SMS; the fixed 6-digit code works instead. Max 10. Never use a real customer's number.">
      {loading ? <Spinner label="Loading…" /> : (
        <div className="ds-stack">
          {rows.length === 0 && <span className="ds-muted" style={{ fontSize: 13 }}>No test numbers yet.</span>}
          {rows.map((r, i) => (
            <div key={i} className="ds-row" style={{ flexWrap: 'nowrap', gap: 8 }}>
              <Input aria-label="Mobile number" placeholder="10-digit mobile or +country number" value={r.phone} onChange={e => edit(i, 'phone', e.target.value)} />
              <Input aria-label="Fixed code" placeholder="6-digit code" inputMode="numeric" maxLength={6} value={r.code}
                onChange={e => edit(i, 'code', e.target.value.replace(/\D/g, ''))} style={{ maxWidth: 140 }} />
              <Button variant="icon" aria-label="Remove number" onClick={() => setRows(rs => rs.filter((_, j) => j !== i))}>✕</Button>
            </div>
          ))}
          <div className="ds-row" style={{ gap: 8 }}>
            <Button variant="ghost" disabled={rows.length >= 10} onClick={() => setRows(rs => [...rs, { phone: '', code: '000000' }])}>+ Add number</Button>
            <span style={{ marginLeft: 'auto' }} />
            <Button variant="ghost" disabled={!dirty || saving} onClick={() => setRows(saved)}>Cancel</Button>
            <Button variant="gold" loading={saving} disabled={!dirty} onClick={save}>Save numbers</Button>
          </div>
        </div>
      )}
    </Card></div>
  );
}
