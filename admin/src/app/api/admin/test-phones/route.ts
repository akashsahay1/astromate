import { NextRequest, NextResponse } from 'next/server';
import { getFirebaseApp } from '@/lib/notifications';

// Staff-only (middleware guards /api/admin/*). Phone-login test numbers: Firebase sends no SMS and
// accepts their fixed 6-digit code. Stored in Firebase itself (Firebase console → Authentication →
// Sign-in method → Phone shows the same list), so there is nothing to keep in sync.
export const dynamic = 'force-dynamic';

async function firebaseConfig(method: 'GET' | 'PATCH', numbers?: Record<string, string>) {
  const app = getFirebaseApp();
  if (!app?.options.credential) throw new Error('Firebase is not configured on the server');
  const { access_token } = await app.options.credential.getAccessToken();
  const url = `https://identitytoolkit.googleapis.com/admin/v2/projects/${process.env.FIREBASE_PROJECT_ID}/config`
    + (method === 'PATCH' ? '?updateMask=signIn.phoneNumber.testPhoneNumbers' : '');
  const r = await fetch(url, {
    method, cache: 'no-store',
    headers: { authorization: `Bearer ${access_token}`, 'content-type': 'application/json' },
    body: numbers ? JSON.stringify({ signIn: { phoneNumber: { testPhoneNumbers: numbers } } }) : undefined,
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(j?.error?.message || `Firebase answered ${r.status}`);
  const map = (j.signIn?.phoneNumber?.testPhoneNumbers || {}) as Record<string, string>;
  return Object.entries(map).map(([phone, code]) => ({ phone, code }));
}

export async function GET() {
  try {
    return NextResponse.json({ success: true, data: await firebaseConfig('GET') });
  } catch (e) {
    return NextResponse.json({ success: false, message: (e as Error).message }, { status: 502 });
  }
}

// body { numbers: [{ phone, code }] } replaces the whole list
export async function PUT(req: NextRequest) {
  const { numbers } = await req.json().catch(() => ({}));
  if (!Array.isArray(numbers)) return NextResponse.json({ success: false, message: 'numbers must be a list' }, { status: 400 });
  if (numbers.length > 10) return NextResponse.json({ success: false, message: 'Firebase allows at most 10 test numbers' }, { status: 400 });
  const map: Record<string, string> = {};
  for (const n of numbers) {
    const d = String(n?.phone ?? '').replace(/\D/g, '');
    const phone = d.length === 10 ? `+91${d}` : `+${d}`; // 10 digits = Indian number
    const code = String(n?.code ?? '').trim();
    if (!/^\+\d{11,15}$/.test(phone)) return NextResponse.json({ success: false, message: `"${n?.phone}" is not a valid mobile number` }, { status: 400 });
    if (!/^\d{6}$/.test(code)) return NextResponse.json({ success: false, message: `Code for ${phone} must be 6 digits` }, { status: 400 });
    map[phone] = code;
  }
  try {
    return NextResponse.json({ success: true, data: await firebaseConfig('PATCH', map) });
  } catch (e) {
    return NextResponse.json({ success: false, message: (e as Error).message }, { status: 502 });
  }
}
