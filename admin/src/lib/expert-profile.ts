// ONE definition of "an astrologer/pandit application is complete". Used when the app submits the profile,
// when the admin approves, and sent to the app (profile_missing) so its checklist can never disagree.
// Client-safe (no DB imports).

const blank = (v: unknown) => v === undefined || v === null || String(v).trim() === '' || (Array.isArray(v) && v.length === 0);
const count = (v: unknown) => (Array.isArray(v) ? v.filter(x => !blank(x)).length : blank(v) ? 0 : String(v).split(',').filter(s => s.trim()).length);
const MIN_BIO = 50;

/** Every item of an astrologer/pandit application with whether it's done (the admin checklist shows all of them). */
export function expertChecklist(u: Record<string, unknown>): { label: string; ok: boolean }[] {
  const pandit = u.user_type === 'pandit';
  const bank = (u.bank_details || {}) as Record<string, unknown>;
  const b = (k: string) => bank[k] ?? u[k];
  const rate = (k: string) => Number(u[k]) > 0;
  const need: [string, boolean][] = [
    ['Full name', !blank(u.full_name)],
    ['Email address', !blank(u.email_address)],
    ['Email verification', u.email_verified === true],
    ['Phone number', String(u.phone_number ?? '').replace(/\D/g, '').length >= 10],
    ['Address', !blank(u.address)],
    ['City', !blank(u.city)],
    ['State', !blank(u.state)],
    ['PIN code', !blank(u.zip)],
    [`About you (at least ${MIN_BIO} characters)`, String(u.bio ?? '').trim().length >= MIN_BIO],
    ['Years of experience', Number(u.experience_years) > 0],
    ['Languages', count(u.languages) >= 1],
    [pandit ? 'Puja specialties' : 'Skills (at least 2)', count(u.skills) >= (pandit ? 1 : 2)],
    ...(pandit ? [] : [['Qualifications (at least 1)', count(u.qualifications) >= 1] as [string, boolean]]),
    ['At least one consultation rate', pandit || rate('chat_rate') || rate('call_rate') || rate('video_rate')],
    ['Account holder name', !blank(b('account_holder_name'))],
    ['Account number', !blank(b('account_number'))],
    ['Bank name', !blank(b('bank_name'))],
    ['IFSC code', !blank(b('ifsc_code'))],
    ['PAN card photo', !blank(u.pan_card_id)],
  ];
  return need.map(([label, ok]) => ({ label, ok }));
}

/** Missing items for an astrologer/pandit application, in plain words; [] = ready for review. */
export function expertMissing(u: Record<string, unknown>): string[] {
  return expertChecklist(u).filter(c => !c.ok).map(c => c.label);
}
