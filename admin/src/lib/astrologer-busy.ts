import { NextResponse } from 'next/server';
import DatabaseService from './database';

// Live astrologer status kept by server.mjs (same process): 'online' | 'busy' | 'offline'.
// Busy = on a call or chat, or their phone is ringing for one. server.mjs re-checks when the call/chat starts.
export const BUSY_MESSAGE = 'The astrologer is busy with another consultation. Please try again in a few minutes.';

/** 409 response when the astrologer is busy with someone other than this customer, else null. */
export async function busyResponse(astrologerId: string, customerId: string) {
  const status = (globalThis as { __astromateStatus?: Map<string, string> }).__astromateStatus?.get(astrologerId);
  if (status !== 'busy') return null;
  // the customer's own open call/chat with them is what makes them busy → not someone else (resume it)
  const own = await (await DatabaseService.getCollection('sessions')).findOne(
    { astrologer_id: astrologerId, user_id: customerId, status: { $in: ['ringing', 'active', 'connected'] } });
  if (own) return null;
  return NextResponse.json({ success: false, error: BUSY_MESSAGE, error_code: 'ASTROLOGER_BUSY', message: BUSY_MESSAGE }, { status: 409 });
}
