import type { Collection, Document, ObjectId } from 'mongodb';
import DatabaseService from './database';
import { nextCode } from './counters';

// Public IDs in the client design's format: AST001, PND001, USR001, MRC001, MGR001, ADM001.
// display_id is system-assigned and never user-editable. username is the short, unique,
// editable name shown in the app instead of a (possibly long) full name.
export const ID_PREFIX: Record<string, string> = {
  astrologer: 'AST', pandit: 'PND', customer: 'USR', merch: 'MRC', manager: 'MGR', administrator: 'ADM',
};
export const USERNAME_ROLES = ['astrologer', 'pandit'];
export const USERNAME_RULE = '3–15 characters: letters, numbers, dot or underscore; must start with a letter';
const USERNAME_RE = /^[A-Za-z][A-Za-z0-9._]{2,14}$/;
const HONORIFICS = /^(smt|shri|shree|sri|pt|pandit|pandita|acharya|dr|mr|mrs|ms|miss|guru|swami|astro|jyotishi)\.?$/i;

export function validateUsername(u: unknown): string | null {
  if (typeof u !== 'string' || !USERNAME_RE.test(u)) return `Username must be ${USERNAME_RULE}.`;
  if (/[._]{2}/.test(u) || /[._]$/.test(u)) return 'Username cannot end with, or repeat, dots/underscores.';
  return null;
}

/** "Smt. Hena Devi" -> "HenaDevi"; non-Latin names fall back to "Astro". */
export function usernameBase(fullName: string | undefined, role: string): string {
  const words = (fullName || '').split(/\s+/).map(w => w.replace(/[^A-Za-z]/g, '')).filter(w => w && !HONORIFICS.test(w));
  const [first = '', last = ''] = words.map(w => w[0].toUpperCase() + w.slice(1).toLowerCase());
  // ManoharSharma if it fits in 15, else ManoharS (a clash suffix trims the base itself)
  const base = (first + last).length <= 15 ? first + last : (first.slice(0, 12) + last.slice(0, 1));
  return base.length >= 3 ? base : role === 'pandit' ? 'Pandit' : 'Astro';
}


export async function isUsernameTaken(users: Collection<Document>, username: string, exceptId?: ObjectId) {
  return !!(await users.findOne({ username_lc: username.toLowerCase(), ...(exceptId && { _id: { $ne: exceptId } }) }, { projection: { _id: 1 } }));
}

async function freeUsername(users: Collection<Document>, base: string, selfId: ObjectId): Promise<string> {
  if (!(await isUsernameTaken(users, base, selfId))) return base;
  for (let i = 0; i < 50; i++) {
    const cand = `${base.slice(0, 11)}${Math.floor(100 + Math.random() * 9900)}`;
    if (!(await isUsernameTaken(users, cand, selfId))) return cand;
  }
  return `${base.slice(0, 8)}${Date.now().toString().slice(-7)}`;
}

/**
 * Gives a user a display_id (and a username for astrologers/pandits) if missing.
 * Call after creating a user or changing its user_type. Safe to call repeatedly.
 * ponytail: a role change re-issues display_id with the new prefix (AST… for a USR… who becomes an astrologer).
 */
export async function ensureUserIdentity(_id: ObjectId): Promise<{ display_id?: string; username?: string } | null> {
  const users = await DatabaseService.getCollection('users');
  const u = await users.findOne({ _id }, { projection: { user_type: 1, display_id: 1, username: 1, full_name: 1 } });
  if (!u?.user_type) return null;
  const prefix = ID_PREFIX[u.user_type as string];
  const set: Record<string, string> = {};
  if (prefix && !(typeof u.display_id === 'string' && u.display_id.startsWith(prefix))) set.display_id = await nextCode(prefix);
  if (USERNAME_ROLES.includes(u.user_type) && !u.username) {
    set.username = await freeUsername(users, usernameBase(u.full_name, u.user_type), _id);
    set.username_lc = set.username.toLowerCase();
  }
  if (Object.keys(set).length) await users.updateOne({ _id }, { $set: set });
  return { display_id: set.display_id ?? u.display_id, username: set.username ?? u.username };
}

/** Unique indexes; idempotent. */
export async function ensureIdentityIndexes() {
  const users = await DatabaseService.getCollection('users');
  await users.createIndex({ display_id: 1 }, { unique: true, partialFilterExpression: { display_id: { $type: 'string' } } });
  await users.createIndex({ username_lc: 1 }, { unique: true, partialFilterExpression: { username_lc: { $type: 'string' } } });
}

/** Validates a requested username change. Returns the $set fields, or an error message. */
export async function usernameUpdate(requested: unknown, existing: Document): Promise<{ set?: Record<string, string>; error?: string }> {
  if (requested === undefined || requested === null || requested === existing.username) return {};
  if (!USERNAME_ROLES.includes(existing.user_type)) return { error: 'Only astrologers and pandits have a username.' };
  const u = String(requested).trim();
  const err = validateUsername(u);
  if (err) return { error: err };
  const users = await DatabaseService.getCollection('users');
  if (await isUsernameTaken(users, u, existing._id)) return { error: 'That username is already taken.' };
  return { set: { username: u, username_lc: u.toLowerCase() } };
}
