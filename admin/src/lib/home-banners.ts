// Home banner rules shared by the admin page (client) and the API routes. Keep this file free of server imports.

// label: admin-only display name of the record behind `id` (e.g. the puja's name)
export type BannerTarget = { type: 'screen'; screen: string; id?: string; label?: string } | { type: 'url'; url: string };
export type HomeBanner = {
  id: string; name: string; image_url: string; target: BannerTarget;
  starts_at: string | Date | null; ends_at: string | Date | null;
  sort: number; active: boolean; is_default: boolean; created_at?: string | Date; updated_at?: string | Date;
};
export type BannerSettings = { low_balance_threshold: number; low_balance_image_url: string; low_balance_target: BannerTarget };

// App screens a banner may open (the Flutter app maps these). `needsId`: which record to open.
export const BANNER_SCREENS: { value: string; label: string; needsId?: 'puja' | 'mantra' | 'product' | 'astrologer' }[] = [
  { value: 'wallet', label: 'Wallet' },
  { value: 'wallet_add_money', label: 'Wallet → Add money' },
  { value: 'free_kundli', label: 'Free kundli' },
  { value: 'kundli_milan', label: 'Kundli milan' },
  { value: 'horoscope', label: 'Horoscope' },
  { value: 'lucky_number', label: 'Lucky number' },
  { value: 'lucky_mobile', label: 'Lucky mobile number' },
  { value: 'lo_shu', label: 'Lo Shu grid' },
  { value: 'panchang', label: 'Panchang' },
  { value: 'call_list', label: 'Call an astrologer (list)' },
  { value: 'chat_list', label: 'Chat with an astrologer (list)' },
  { value: 'shop', label: 'Shop' },
  { value: 'product', label: 'A product', needsId: 'product' },
  { value: 'puja_list', label: 'Puja services (list)' },
  { value: 'puja', label: 'A puja', needsId: 'puja' },
  { value: 'mantra', label: 'A mantra jaap', needsId: 'mantra' },
  { value: 'astrologer', label: 'An astrologer profile', needsId: 'astrologer' },
  { value: 'bookings', label: 'My bookings' },
  { value: 'notifications', label: 'Notifications' },
];

export const DEFAULT_BANNER_SETTINGS: BannerSettings = {
  low_balance_threshold: 100, low_balance_image_url: '', low_balance_target: { type: 'screen', screen: 'wallet_add_money' },
};

/** Validates a target from the request; returns the clean target or an error message. */
export function cleanTarget(t: unknown): { target?: BannerTarget; error?: string } {
  const o = (t && typeof t === 'object' ? t : {}) as Record<string, unknown>;
  if (o.type === 'url') {
    const url = String(o.url ?? '').trim();
    try { if (new URL(url).protocol === 'https:') return { target: { type: 'url', url } }; } catch { /* fallthrough */ }
    return { error: 'The link must be a full https:// address.' };
  }
  if (o.type === 'screen') {
    const s = BANNER_SCREENS.find(x => x.value === o.screen);
    if (!s) return { error: 'Choose which app screen the banner opens.' };
    if (!s.needsId) return { target: { type: 'screen', screen: s.value } };
    const id = String(o.id ?? '').trim();
    if (!id) return { error: `Choose which ${s.needsId} the banner opens.` };
    const label = typeof o.label === 'string' && o.label.trim() ? o.label.trim().slice(0, 120) : undefined;
    return { target: { type: 'screen', screen: s.value, id, ...(label && { label }) } };
  }
  return { error: 'Choose what tapping the banner opens.' };
}

const ms = (d: string | Date | null | undefined) => (d ? new Date(d).getTime() : null);
export const inWindow = (b: Pick<HomeBanner, 'starts_at' | 'ends_at'>, now: number) => {
  const s = ms(b.starts_at), e = ms(b.ends_at);
  return (s === null || s <= now) && (e === null || now <= e);
};

/** The app's pick, minus the low-balance case. `banners` must be sorted by sort ascending. */
export function pickBanner(banners: HomeBanner[], now = Date.now()): { banner: HomeBanner; kind: 'scheduled' | 'default' | 'last_ended' } | null {
  const scheduled = banners.find(b => b.active && !b.is_default && inWindow(b, now));
  if (scheduled) return { banner: scheduled, kind: 'scheduled' };
  const def = banners.find(b => b.active && b.is_default);
  if (def) return { banner: def, kind: 'default' };
  // nothing current and no default: keep showing the banner that ended most recently (never a blank slot)
  const ended = banners
    .filter(b => b.active && !b.is_default && ms(b.ends_at) !== null && ms(b.ends_at)! < now)
    .sort((x, y) => ms(y.ends_at)! - ms(x.ends_at)!)[0];
  return ended ? { banner: ended, kind: 'last_ended' } : null;
}

/** Admin list badge, computed like the app. */
export function bannerStatus(b: HomeBanner, all: HomeBanner[], now = Date.now()): 'Showing' | 'Scheduled' | 'Ended' | 'Default' | 'Off' {
  if (!b.active) return 'Off';
  if (b.is_default) return 'Default';
  const shown = pickBanner(all, now)?.banner.id === b.id;
  const e = ms(b.ends_at);
  if (e !== null && now > e) return shown ? 'Showing' : 'Ended'; // last-ended fallback still shows
  return shown ? 'Showing' : 'Scheduled';
}

export function targetLabel(t: BannerTarget | undefined): string {
  if (!t) return '—';
  if (t.type === 'url') return t.url.replace(/^https:\/\//, '');
  const s = BANNER_SCREENS.find(x => x.value === t.screen);
  return `${s?.label ?? t.screen}${t.id ? `: ${t.label || t.id}` : ''}`;
}

/** Validates a full banner (create, or existing merged with an update). */
export function cleanBanner(b: Record<string, unknown>): { doc?: Omit<HomeBanner, 'id' | 'sort'>; error?: string } {
  const image_url = String(b.image_url ?? '').trim();
  if (!image_url) return { error: 'Upload the banner image.' };
  if (!/^(https?:\/\/|\/uploads\/)/.test(image_url)) return { error: 'The image must be an uploaded file or an http(s) link.' };
  const { target, error } = cleanTarget(b.target);
  if (error) return { error };
  const date = (v: unknown) => {
    if (v === null || v === undefined || v === '') return null;
    const d = new Date(v as string);
    return isNaN(d.getTime()) ? undefined : d;
  };
  const starts_at = date(b.starts_at), ends_at = date(b.ends_at);
  if (starts_at === undefined || ends_at === undefined) return { error: 'Dates are not valid.' };
  if (starts_at && ends_at && ends_at < starts_at) return { error: 'The end date must be on or after the start date.' };
  return {
    doc: {
      name: String(b.name ?? '').trim().slice(0, 120) || 'Untitled banner', image_url, target: target!, starts_at, ends_at,
      active: b.active !== false, is_default: b.is_default === true,
    },
  };
}
