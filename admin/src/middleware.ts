import { NextResponse } from 'next/server';
import type { NextRequest } from 'next/server';
import { jwtVerify } from 'jose';
import { managerCanCallApi, managerCanOpenPage } from '@/lib/manager-access';

const JWT_SECRET = new TextEncoder().encode(
  process.env.JWT_SECRET!
);

// Admin-panel-only APIs. Route handlers may also check, but nothing here may ever be reachable without an admin token.
const adminApiPrefixes = [
  '/api/admin/', '/api/finance/', '/api/dashboard/', '/api/reports/summary', '/api/sessions/stats',
  '/api/payments/razorpay/refund', '/api/media/register-external', '/api/users/create', '/api/users/bulk-update',
];
const adminUserTypes = ['administrator', 'admin', 'manager'];
// Admin-only by path + method: user edit/delete by ObjectId, maintenance, monitoring reads, astrologer-option edits.
// The app may still POST error/performance reports and read astrologer options.
const isAdminOnly = (pathname: string, method: string) =>
  // /api/users/<any id>[/audit] (edit/delete by _id or user_id) is admin-only; the app's own named routes and /<id>/profile are not
  /^\/api\/users\/(?!(?:account|bulk-update|certificates|change-phone|contact|create|profile|wallet)(?:\/|$))[^/]+(\/audit)?\/?$/i.test(pathname) ||
  pathname.startsWith('/api/database/') ||
  (/^\/api\/reports\/(errors|performance)\/?$/.test(pathname) && method !== 'POST') ||
  pathname.startsWith('/api/reports/realtime-stats') ||
  (pathname.startsWith('/api/astrologer-options') && method !== 'GET');

// Public routes that don't require authentication
const publicRoutes = ['/', '/login'];

// Admin routes that require authentication - all routes except public ones
const adminRoutes = ['/dashboard', '/accounts', '/sessions', '/products', '/orders', '/finance', '/notifications', '/reports', '/settings', '/maintenance', '/bookings', '/help', '/content', '/pandits', '/sellers'];

// A valid token is not enough: the account must still exist and not be deleted/banned (tokens live 90 days).
// ponytail: per-instance 15s cache; the check is a local call to /api/internal/account-status (middleware runs on
// the edge runtime, which must not touch the DB or buffer request bodies — that broke file uploads).
type Account = { gone: boolean; access?: string[] }; // access is set for managers only
const accountCache = new Map<string, { ok: boolean; access?: string[]; at: number }>();
async function accountOf(token: string, origin: string): Promise<Account> {
  let userId: string, isManager: boolean;
  try {
    const { payload } = await jwtVerify(token, JWT_SECRET);
    userId = String(payload.userId ?? payload.user_id ?? '');
    isManager = payload.user_type === 'manager';
  } catch {
    return { gone: false }; // bad/expired token: the route's own auth answers that
  }
  // until we know a manager's access they get none
  const as = (a: { ok: boolean; access?: string[] }): Account => ({ gone: !a.ok, access: a.access ?? (isManager ? [] : undefined) });
  if (!userId) return as({ ok: true });
  const hit = accountCache.get(userId);
  if (hit && Date.now() - hit.at < 15_000) return as(hit);
  try {
    const r = await fetch(`${origin}/api/internal/account-status`, { headers: { authorization: `Bearer ${token}` }, cache: 'no-store' });
    const d = r.ok ? await r.json() : {};
    const entry = { ok: d.ok === true, access: d.manager_access as string[] | undefined, at: Date.now() };
    accountCache.set(userId, entry);
    return as(entry);
  } catch {
    return as({ ok: true }); // never lock people out because of our own hiccup
  }
}

export async function middleware(request: NextRequest) {
  const { pathname } = request.nextUrl;
  const method = request.method;

  // Both tokens count: a manager must not get past the check by adding some other account's token
  const bearer = request.headers.get('authorization')?.match(/^Bearer (.+)$/)?.[1];
  const tokens = [...new Set([bearer, request.cookies.get('auth-token')?.value].filter((t): t is string => !!t))];
  if (!pathname.startsWith('/api/auth/') && !pathname.startsWith('/_next/') && !pathname.startsWith('/api/internal/')) {
    const origin = `http://127.0.0.1:${process.env.PORT || 4001}`;
    const isApi = pathname.startsWith('/api/');
    for (const [i, token] of tokens.entries()) {
      const { gone, access } = await accountOf(token, origin);
      if (gone && i === 0) {
        if (isApi) {
          return NextResponse.json({ success: false, error: 'USER_NOT_FOUND', message: 'This account no longer exists' }, { status: 401 });
        }
        const response = NextResponse.redirect(new URL('/login', request.url));
        response.cookies.delete('auth-token');
        return response;
      }
      if (!access || method === 'OPTIONS') continue;
      // Managers: only the pages (and their APIs) an administrator assigned
      if (isApi && !managerCanCallApi(access, pathname, method, request.nextUrl.searchParams.get('type'))) {
        return NextResponse.json({ success: false, error: 'ACCESS_DENIED', message: 'This page is not assigned to you. Ask an administrator for access.' }, { status: 403 });
      }
      if (!isApi && !pathname.includes('.') && !managerCanOpenPage(access, pathname)) {
        return NextResponse.redirect(new URL('/dashboard', request.url));
      }
    }
  }

  // Block POST requests probing for Server Actions (scanner/bot attacks)
  if (method === 'POST') {
    // Block all POST to root - this is an admin panel, no forms POST to root
    if (pathname === '/') {
      return new NextResponse(null, { status: 404 });
    }
    const serverActionProbes = [
      '/_next/data', '/_next/refresh', '/_next/redirect', '/_next/turbopack',
      '/_next/webpack-hmr', '/_next/server-actions', '/_next/flight',
      '/_next/static', '/_next/server', '/_react/flight', '/_react_server'
    ];
    if (serverActionProbes.some(path => pathname.startsWith(path))) {
      return new NextResponse(null, { status: 404 });
    }
  }

  // Block common bot/scanner paths immediately (reduce log noise)
  const botPaths = ['/blogs', '/buy', '/cart', '/goods', '/information', '/mails', '/more', '/news', '/shoppings', '/shops', '/wp-admin', '/wp-login', '/admin.php', '/.env', '/phpinfo'];
  if (botPaths.some(path => pathname.startsWith(path))) {
    return new NextResponse(null, { status: 404 });
  }

  if (method !== 'OPTIONS' && (adminApiPrefixes.some(p => pathname.startsWith(p)) || isAdminOnly(pathname, method))) {
    const auth = request.headers.get('authorization');
    const apiToken = auth?.startsWith('Bearer ') ? auth.slice(7) : request.cookies.get('auth-token')?.value;
    try {
      if (!apiToken) throw new Error('no token');
      const { payload } = await jwtVerify(apiToken, JWT_SECRET);
      if (!adminUserTypes.includes(payload.user_type as string)) throw new Error('not admin');
    } catch {
      return NextResponse.json({ success: false, error: 'UNAUTHORIZED', message: 'Admin authentication required' }, { status: 401 });
    }
    return NextResponse.next();
  }

  // Skip middleware for static files and API routes
  if (
    pathname.startsWith('/_next/') ||
    pathname.startsWith('/assets/') ||
    pathname.startsWith('/api/') ||
    pathname.includes('.')
  ) {
    return NextResponse.next();
  }

  // Get the token from cookies
  const token = request.cookies.get('auth-token')?.value;

  // Check if it's a public route
  if (publicRoutes.includes(pathname)) {
    // For root path, let client-side authentication handle the logic
    if (pathname === '/') {
      return NextResponse.next();
    }
    
    // For /login, redirect to dashboard if user is already logged in
    if (pathname === '/login' && token) {
      try {
        await jwtVerify(token, JWT_SECRET);
        return NextResponse.redirect(new URL('/dashboard', request.url));
      } catch (error) {
				console.error('JWT verification failed:', error);
        // Token is invalid, let them access login page
        const response = NextResponse.next();
        response.cookies.delete('auth-token');
        return response;
      }
    }
    return NextResponse.next();
  }

  // Check if it's an admin route
  if (adminRoutes.some(route => pathname.startsWith(route))) {
    if (!token) {
      return NextResponse.redirect(new URL('/login', request.url));
    }

    try {
      const { payload } = await jwtVerify(token, JWT_SECRET);
      
      // Check if user is admin or manager
      const allowedTypes = ['administrator', 'admin', 'manager'];
      if (!allowedTypes.includes(payload.user_type as string)) {
        return NextResponse.redirect(new URL('/login', request.url));
      }

      return NextResponse.next();
    } catch (error) {
			console.error('JWT verification failed:', error);
      // Token is invalid, redirect to login
      const response = NextResponse.redirect(new URL('/login', request.url));
      response.cookies.delete('auth-token');
      return response;
    }
  }

  // Allow root path and other frontend routes to pass through
  // Frontend routes should be handled by Next.js pages

  return NextResponse.next();
}

export const config = {
  matcher: [
    // Match all paths except static assets; admin APIs are gated above, other APIs pass through
    '/((?!_next/static|_next/image|favicon.ico).*)',
  ],
};