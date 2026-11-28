import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser } from '@/lib/security';
import { baseUrl } from '@/lib/seller';
import { DEFAULT_BANNER_SETTINGS, pickBanner, type BannerSettings, type BannerTarget, type HomeBanner } from '@/lib/home-banners';

// The app's Home banner. Bearer token optional: a customer under the low-balance threshold gets the recharge banner.
// Otherwise the active banner whose dates include now (lowest sort wins), else the active default, else null.
export const dynamic = 'force-dynamic';

export async function GET(request: NextRequest) {
  const abs = (u: string) => (u.startsWith('/') ? baseUrl(request) + u : u);
  const out = (banner: { id: string; image_url: string; target: BannerTarget; kind: string } | null) =>
    NextResponse.json({ success: true, data: { banner: banner && { ...banner, image_url: abs(banner.image_url) } } }, { headers: { 'Cache-Control': 'no-store' } });

  const me = await getAuthUser(request);
  if (me?.userType === 'customer') {
    const s = { ...DEFAULT_BANNER_SETTINGS, ...(await (await DatabaseService.getCollection('app_settings')).findOne({ type: 'home_banner' })) } as BannerSettings;
    if (s.low_balance_image_url) {
      const u = await (await DatabaseService.getCollection('users')).findOne({ user_id: me.userId }, { projection: { wallet_balance: 1 } });
      if (u && Number(u.wallet_balance || 0) < Number(s.low_balance_threshold)) {
        return out({ id: 'low_balance', image_url: s.low_balance_image_url, target: s.low_balance_target, kind: 'low_balance' });
      }
    }
  }
  const rows = await (await DatabaseService.getCollection('home_banners'))
    .find({ active: true }, { projection: { _id: 0 } }).sort({ sort: 1, created_at: 1 }).toArray() as unknown as HomeBanner[];
  const hit = pickBanner(rows);
  return out(hit && { id: hit.banner.id, image_url: hit.banner.image_url, target: hit.banner.target, kind: hit.kind });
}
