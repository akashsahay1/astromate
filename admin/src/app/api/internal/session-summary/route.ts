import { NextRequest, NextResponse } from 'next/server';
import { jwtVerify } from 'jose';
import { scheduleSessionSummary } from '@/lib/session-summary';

const JWT_SECRET = new TextEncoder().encode(process.env.JWT_SECRET!);

// Called by the socket server (server.mjs) when it ends a call/chat; the token is signed with
// JWT_SECRET for this purpose only, so nobody outside the server can trigger emails.
export async function POST(request: NextRequest) {
  try {
    const token = request.headers.get('authorization')?.replace('Bearer ', '') || '';
    const { payload } = await jwtVerify(token, JWT_SECRET);
    if (payload.purpose !== 'session-summary') throw new Error('wrong purpose');
  } catch {
    return NextResponse.json({ ok: false }, { status: 401 });
  }
  const { sessionId } = await request.json().catch(() => ({}));
  if (typeof sessionId !== 'string') return NextResponse.json({ ok: false }, { status: 400 });
  scheduleSessionSummary(sessionId);
  return NextResponse.json({ ok: true });
}
