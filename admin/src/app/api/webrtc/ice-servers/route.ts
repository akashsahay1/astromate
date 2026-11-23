import { NextRequest, NextResponse } from 'next/server';
import { createHmac } from 'crypto';
import { SecurityMiddleware } from '@/lib/security';

// STUN + our coturn relay. TURN credentials are short-lived (coturn "use-auth-secret" / TURN REST API):
// username = "<expiry>:<userId>", password = base64(HMAC-SHA1(TURN_SECRET, username)).
const TTL_SECONDS = 6 * 3600;

export async function GET(request: NextRequest) {
  let userId: string;
  try {
    const { user } = await SecurityMiddleware.authenticateAndVerifyUser(request);
    userId = String(user.user_id);
  } catch {
    return NextResponse.json({ success: false, error: 'AUTHENTICATION_REQUIRED' }, { status: 401 });
  }

  const iceServers: Record<string, unknown>[] = [{ urls: ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302'] }];
  const secret = process.env.TURN_SECRET;
  const urls = (process.env.TURN_URLS || '').split(',').map(s => s.trim()).filter(Boolean);
  if (secret && urls.length) {
    const username = `${Math.floor(Date.now() / 1000) + TTL_SECONDS}:${userId}`;
    const credential = createHmac('sha1', secret).update(username).digest('base64');
    iceServers.push({ urls, username, credential });
  }

  return NextResponse.json({ success: true, data: { iceServers, ttl: TTL_SECONDS } });
}
