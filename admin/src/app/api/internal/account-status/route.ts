import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser } from '@/lib/security';

// Used by middleware: does the caller's account (from their own token) still exist and isn't deleted/banned?
export async function GET(request: NextRequest) {
  const auth = await getAuthUser(request);
  if (!auth) return NextResponse.json({ ok: false }, { status: 401 });
  const user = await (await DatabaseService.getCollection('users')).findOne({ user_id: auth.userId }, { projection: { account_status: 1 } });
  return NextResponse.json({ ok: !!user && !['deleted', 'banned'].includes(String(user.account_status)) });
}
