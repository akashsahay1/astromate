import { NextRequest, NextResponse } from 'next/server';
import { SecurityMiddleware } from '@/lib/security';

export const fail = (status: number, error: string, message: string) => NextResponse.json({ success: false, error, message }, { status });

export async function customer(request: NextRequest) {
  try {
    const { user } = await SecurityMiddleware.authenticateAndVerifyUser(request);
    return user.user_type === 'customer' ? user : null;
  } catch {
    return null;
  }
}
