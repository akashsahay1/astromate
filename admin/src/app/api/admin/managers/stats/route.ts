import { NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest } from '@/lib/api-security';
import { periodRange, growth } from '@/lib/periods';
import { MANAGER_MODULES } from '@/lib/manager-access';

// Managers page banner (Arvind's design, period buttons). Admin only: managers have no module for this path.
// ponytail: his "Actions Today" needs an action log we don't keep; sign-ins (login_history) stand in for activity.
async function handleGET(req: AuthenticatedNextRequest) {
  const r = periodRange(req.nextUrl.searchParams.get('period') || 'Today');
  const [users, logins] = await Promise.all([DatabaseService.getCollection('users'), DatabaseService.getCollection('login_history')]);
  const managers = await users.find({ user_type: 'manager', account_status: { $ne: 'deleted' } }, { projection: { user_id: 1, account_status: 1, manager_access: 1 } }).toArray();
  const ids = managers.map(m => String(m.user_id));
  const signins = (from: Date, to: Date) => logins.find({ user_id: { $in: ids }, ok: true, at: { $gte: from, $lt: to } }, { projection: { user_id: 1 } }).toArray();
  const [now, before] = await Promise.all([signins(r.from, r.to), signins(r.prevFrom, r.prevTo)]);
  const known = new Set(MANAGER_MODULES.map(m => m.id));
  const modules = new Set(managers.flatMap(m => (m.manager_access as string[] | undefined) || []).filter(m => known.has(m)));
  const active = managers.filter(m => m.account_status === 'active').length;
  return NextResponse.json({
    success: true,
    banner: [
      { label: 'Total Managers', value: managers.length, note: `${active} active`, icon: '👤' },
      { label: 'Signed In', value: new Set(now.map(l => l.user_id)).size, note: `of ${managers.length}`, icon: '🟢' },
      { label: 'Sign-ins', value: now.length, note: growth(now.length, before.length), icon: '⚡' },
      { label: 'Modules Managed', value: modules.size, note: `of ${known.size}`, icon: '🔐' },
    ],
  });
}

export const GET = withSecurity(handleGET, SecurityPresets.manager);
