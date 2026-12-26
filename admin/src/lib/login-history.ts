import DatabaseService from './database';

// One row per sign-in (and wrong-password try), for the Login tab on expert profiles in admin.
// Never throws: a failed write must not block a login.
export function deviceLabel(ua: string) {
  if (/dart|okhttp|astromate/i.test(ua)) return /ios|iphone|darwin/i.test(ua) ? 'Astromate app (iPhone)' : 'Astromate app';
  const os = /iphone|ipad/i.test(ua) ? 'iPhone' : /android/i.test(ua) ? 'Android' : /mac os/i.test(ua) ? 'Mac' : /windows/i.test(ua) ? 'Windows' : /linux/i.test(ua) ? 'Linux' : '';
  const br = /edg\//i.test(ua) ? 'Edge' : /chrome|crios/i.test(ua) ? 'Chrome' : /firefox|fxios/i.test(ua) ? 'Firefox' : /safari/i.test(ua) ? 'Safari' : '';
  return [br, os].filter(Boolean).join(' on ') || 'Unknown device';
}

export async function recordLogin(req: Request, userId: unknown, method: string, ok = true) {
  if (!userId) return;
  try {
    const ua = req.headers.get('user-agent') || '';
    await (await DatabaseService.getCollection('login_history')).insertOne({
      user_id: String(userId), at: new Date(), ok, method,
      ip: (req.headers.get('x-forwarded-for')?.split(',')[0] || req.headers.get('x-real-ip') || '').trim().slice(0, 64),
      device: deviceLabel(ua), user_agent: ua.slice(0, 300),
    });
  } catch (e) { console.error('login history write failed:', e); }
}
