import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser } from '@/lib/security';
import { canManageType, cleanAccess } from '@/lib/manager-access';

/** null = allowed. Administrators may work on every account; managers only on the account types assigned to them. */
export async function denyAccountAccess(request: NextRequest, userTypes: unknown[]): Promise<NextResponse | null> {
  const me = await getAuthUser(request);
  if (me && ['administrator', 'admin'].includes(me.userType)) return null;
  if (me?.userType === 'manager') {
    const u = await (await DatabaseService.getCollection('users')).findOne({ user_id: me.userId }, { projection: { manager_access: 1 } });
    const access = cleanAccess(u?.manager_access);
    if (userTypes.length && userTypes.every(t => canManageType(access, t))) return null;
  }
  const message = 'You do not have access to this type of account';
  return NextResponse.json({ success: false, error: message, message }, { status: 403 });
}
