import type { ObjectId } from 'mongodb';
import DatabaseService from './database';

/** Next sequential public code for a prefix: AST001, ORD001, … (atomic; grows past 999 as AST1000). */
export async function nextCode(prefix: string): Promise<string> {
  const counters = await DatabaseService.getCollection('counters');
  const r = await counters.findOneAndUpdate({ _id: `display_id_${prefix}` as unknown as ObjectId }, { $inc: { seq: 1 } }, { upsert: true, returnDocument: 'after' });
  return prefix + String(r?.seq ?? 1).padStart(3, '0');
}
