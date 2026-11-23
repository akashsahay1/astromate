import { NextRequest, NextResponse } from 'next/server';
import type { ObjectId } from 'mongodb';
import DatabaseService from '@/lib/database';
import { SecurityMiddleware } from '@/lib/security';
import { ensureIdentityIndexes, ensureUserIdentity } from '@/lib/user-identity';
import { nextCode } from '@/lib/counters';

// POST /api/admin/backfill-identity — gives every existing user a display_id (and astrologers a username),
// oldest first so the first astrologer becomes AST001. Idempotent; administrators only.
export async function POST(request: NextRequest) {
  try {
    const me = await SecurityMiddleware.authenticateRequest(request);
    if (me.user_type !== 'administrator') return NextResponse.json({ success: false, message: 'Administrators only' }, { status: 403 });
  } catch {
    return NextResponse.json({ success: false, message: 'Authentication required' }, { status: 401 });
  }
  const users = await DatabaseService.getCollection('users');
  const todo = await users.find({ user_type: { $exists: true } }, { projection: { _id: 1 } }).sort({ created_at: 1, _id: 1 }).toArray();
  let changed = 0;
  for (const u of todo) {
    const before = await users.findOne({ _id: u._id }, { projection: { display_id: 1, username: 1 } });
    const after = await ensureUserIdentity(u._id as ObjectId);
    if (after && (after.display_id !== before?.display_id || after.username !== before?.username)) changed++;
  }
  await ensureIdentityIndexes();

  // Orders: AM-… numbers -> ORD001… (oldest first); the old number is kept as legacy_order_number
  const orders = await DatabaseService.getCollection('orders');
  const old = await orders.find({ order_number: { $not: /^ORD\d+$/ } }, { projection: { order_number: 1 } }).sort({ created_at: 1, _id: 1 }).toArray();
  for (const o of old) await orders.updateOne({ _id: o._id }, { $set: { order_number: await nextCode('ORD'), legacy_order_number: o.order_number ?? null } });

  return NextResponse.json({ success: true, users: todo.length, changed, ordersRenumbered: old.length });
}
