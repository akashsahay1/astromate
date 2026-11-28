import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { isUsernameTaken, validateUsername } from '@/lib/user-identity';

// Expert sign-up: GET ?username=… → { available, reason? } (case-insensitive). No auth.
export const dynamic = 'force-dynamic';

export async function GET(req: NextRequest) {
  const u = (req.nextUrl.searchParams.get('username') || '').trim();
  const reason = validateUsername(u);
  if (reason) return NextResponse.json({ success: true, available: false, reason });
  if (await isUsernameTaken(await DatabaseService.getCollection('users'), u)) {
    return NextResponse.json({ success: true, available: false, reason: 'That username is already taken.' });
  }
  return NextResponse.json({ success: true, available: true });
}
