import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser } from '@/lib/security';
import { cleanAccess } from '@/lib/manager-access';

// Used by middleware: does the caller's account (from their own token) still exist and isn't deleted/banned?
export async function GET(request: NextRequest) {
  const auth = await getAuthUser(request);
  if (!auth) return NextResponse.json({ ok: false }, { status: 401 });
  const user = await (await DatabaseService.getCollection('users')).findOne({ user_id: auth.userId }, { projection: { account_status: 1, user_type: 1, manager_access: 1 } });
  const isManager = user?.user_type === 'manager';
  // a suspended manager is signed out at once, not when their 90-day token ends
  const closed = isManager ? ['deleted', 'banned', 'inactive'] : ['deleted', 'banned'];
  return NextResponse.json({
    ok: !!user && !closed.includes(String(user.account_status)),
    ...(isManager && { manager_access: cleanAccess(user.manager_access) }),
  });
}
