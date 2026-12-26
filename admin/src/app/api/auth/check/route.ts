import { NextRequest, NextResponse } from 'next/server';
import { jwtVerify } from 'jose';
import DatabaseService from '@/lib/database';
import { cleanAccess } from '@/lib/manager-access';

const JWT_SECRET = new TextEncoder().encode(
  process.env.JWT_SECRET!
);

export async function GET(request: NextRequest) {
  try {
    const token = request.cookies.get('auth-token')?.value;

    if (!token) {
      return NextResponse.json({ authenticated: false }, { status: 401 });
    }

    // Verify the JWT token
    const { payload } = await jwtVerify(token, JWT_SECRET);
    
    // Check if user is admin or manager
    const allowedTypes = ['administrator', 'admin', 'manager'];
    if (!allowedTypes.includes(payload.user_type as string)) {
      return NextResponse.json({ authenticated: false }, { status: 401 });
    }

    // Managers: the pages an administrator gave them (read live, so changes show on the next page load)
    const manager = payload.user_type === 'manager'
      ? await (await DatabaseService.getCollection('users')).findOne({ user_id: payload.userId }, { projection: { manager_access: 1, department: 1 } })
      : null;

    // Return user info if authenticated
    return NextResponse.json({
      authenticated: true,
      userId: payload.userId,
      userType: payload.user_type,
      fullName: payload.full_name || 'User',
      email: payload.email,
      ...(payload.user_type === 'manager' && { access: cleanAccess(manager?.manager_access), department: manager?.department || '' }),
    });

  } catch (error) {
    // Only log unexpected errors, not expired tokens (which are normal)
    if (error && typeof error === 'object' && 'code' in error) {
      const err = error as { code?: string };
      if (err.code !== 'ERR_JWT_EXPIRED') {
        console.error('Auth check error:', error);
      }
    } else {
      console.error('Auth check error:', error);
    }
    return NextResponse.json({ authenticated: false }, { status: 401 });
  }
}