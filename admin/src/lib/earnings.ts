import type { Document, ObjectId } from 'mongodb';
import DatabaseService from './database';
import { gstIn } from './gst';
import { alertUser, inr } from './alerts';
import { NotificationType } from './notifications';

// Money earned from bookings (pandits, astrologer price plans) and shop orders (sellers).
// Per-minute sessions are credited in session-billing.ts. Each booking / order item is claimed with a
// conditional update before any wallet moves, so retries and double clicks can never pay twice.

/** upi_id / platform_fee_pct from an admin form: the values to save, or the problem. */
export function payoutFields(body: Record<string, unknown>, userType: string): { set: Record<string, unknown> } | { error: string } {
  const set: Record<string, unknown> = {};
  if (body.upi_id !== undefined) {
    const upi = String(body.upi_id ?? '').trim();
    if (upi && !/^[\w.-]{2,256}@[a-zA-Z]{2,64}$/.test(upi)) return { error: 'Enter a UPI ID like name@bank' };
    set.upi_id = upi;
  }
  if (body.platform_fee_pct !== undefined && (userType === 'pandit' || userType === 'merch')) {
    const raw = String(body.platform_fee_pct ?? '').trim();
    const n = Number(raw);
    if (raw && !(n >= 0 && n <= 100)) return { error: 'Platform fee must be between 0 and 100' };
    set.platform_fee_pct = raw ? n : null; // null = the default in Settings
  }
  return { set };
}

/** Roles that earn money and can withdraw it. */
export const EARNER_ROLES = ['astrologer', 'pandit', 'merch'] as const;
export type EarnerRole = typeof EARNER_ROLES[number];

export const r2 = (n: number) => Math.round(n * 100) / 100;
const pct = (v: unknown, fallback: number) => {
  const n = v === null || v === undefined || v === '' ? NaN : Number(v);
  return Number.isFinite(n) && n >= 0 && n <= 100 ? n : fallback;
};

/** Platform's cut and payout limits: Settings → General. */
export async function moneyRules() {
  const c = (await (await DatabaseService.getCollection('app_settings')).findOne({ type: 'general' }))?.commission ?? {};
  return {
    astrologer: pct(c.defaultRate, 25), pandit: pct(c.panditRate, 10), merch: pct(c.sellerRate, 15),
    minimumPayout: Math.max(1, Number(c.minimumPayout ?? 1000) || 1000),
  };
}
export type MoneyRules = Awaited<ReturnType<typeof moneyRules>>;

/** Platform % for this person: their own rate if an admin set one, else the default for their role. */
export const platformPct = (u: Document | null | undefined, rules: MoneyRules): number => {
  const role = u?.user_type as EarnerRole;
  return role === 'astrologer' ? pct(u?.commission_percentage?.call, rules.astrologer) : pct(u?.platform_fee_pct, rules[role] ?? 0);
};

type Earning = { gross: number; fee: number; net: number; at: Date; reversed_at?: Date };
const split = (gross: number, fee: number): Earning => {
  const f = r2(Math.min(gross, Math.max(0, fee)));
  return { gross: r2(gross), fee: f, net: r2(gross - f), at: new Date() };
};

/** Wallet credit + the two ledger rows. Call only after the booking / item was claimed. */
async function pay(user: Document, e: Earning, key: string, what: string, extra: Document) {
  await (await DatabaseService.getCollection('users')).updateOne({ user_id: user.user_id }, { $inc: { wallet_balance: e.net }, $currentDate: { updated_at: true } });
  const id = () => `txn_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const row = { earning_key: key, gross_amount: e.gross, platform_fee: e.fee, payment_method: 'wallet', status: 'completed', created_at: e.at, updated_at: e.at, ...extra };
  await (await DatabaseService.getCollection('transactions')).insertMany([
    { ...row, transaction_id: id(), user_id: user.user_id, user_type: user.user_type, transaction_type: 'credit', amount: e.net, description: `Earnings: ${what}` },
    { ...row, transaction_id: id(), earner_user_id: user.user_id, user_type: 'platform', transaction_type: 'commission', payment_method: 'internal', amount: e.fee, description: `Commission: ${what}` },
  ]);
  alertUser(String(user.user_id), 'Earnings added', `${inr(e.net)} was added to your balance for ${what}.`, { type: 'earning' }, NotificationType.ACCOUNT_UPDATE);
}

const earner = async (userId: unknown) =>
  (await DatabaseService.getCollection('users')).findOne({ user_id: String(userId) }, { projection: { user_id: 1, user_type: 1, commission_percentage: 1, platform_fee_pct: 1 } });

/**
 * A completed, paid booking: credit the pandit / astrologer once. The ₹ fee set on the service wins;
 * without one the percentage applies.
 */
export async function creditBooking(b: Document): Promise<Earning | null> {
  if (b.status !== 'completed' || b.payment_status !== 'paid' || !b.assigned_to || b.earning || !(Number(b.amount) > 0)) return null;
  const user = await earner(b.assigned_to);
  if (!user) return null;
  const amount = Number(b.amount);
  const fee = Number(b.platform_fee) > 0 ? Number(b.platform_fee) : amount * platformPct(user, await moneyRules()) / 100;
  const e = split(amount, fee);
  const claimed = await (await DatabaseService.getCollection('bookings')).updateOne(
    { _id: b._id, status: 'completed', payment_status: 'paid', earning: { $exists: false } }, { $set: { earning: e } });
  if (!claimed.modifiedCount) return null;
  await pay(user, e, `booking:${b.booking_id}`, `${b.service_name} (${b.booking_id})`, { booking_id: b.booking_id, reference_id: b.booking_id, service_type: b.booking_type });
  return e;
}

/**
 * Bring sellers' wallets in line with an order; call after any change of order status, payment or fulfilment.
 * Delivered + paid items are credited once; a refunded / cancelled order takes the credit back once.
 * Sellers earn on the item price without the GST inside it; GST and delivery are not theirs.
 */
export async function syncSellerEarnings(orderId: ObjectId): Promise<void> {
  const orders = await DatabaseService.getCollection('orders');
  const o = await orders.findOne({ _id: orderId });
  if (!o) return;
  const off = o.payment_status === 'refunded' || ['cancelled', 'refunded'].includes(o.status);
  const paid = ['paid', 'completed'].includes(o.payment_status);
  const rules = await moneyRules();
  for (const [i, item] of ((o.items || []) as Document[]).entries()) {
    if (!item.seller_id) continue;
    const at = `items.${i}`;
    const same = { _id: o._id, [`${at}.product_id`]: item.product_id, [`${at}.seller_id`]: item.seller_id };
    const key = `order:${o._id}:${i}`;
    const what = `${item.product_name || 'product'} × ${item.quantity} (${o.order_number})`;
    const now = new Date();

    if (off) {
      const e = item.earning as Earning | undefined;
      if (!e || e.reversed_at) continue;
      // a part refund takes back the same share of every item
      const share = Number(o.refund_amount) > 0 && Number(o.total_amount) > 0 ? Math.min(1, Number(o.refund_amount) / Number(o.total_amount)) : 1;
      const back = r2(e.net * share);
      const claimed = await orders.updateOne({ ...same, [`${at}.earning`]: { $exists: true }, [`${at}.earning.reversed_at`]: { $exists: false } },
        { $set: { [`${at}.earning.reversed_at`]: now, [`${at}.earning.reversed`]: back, updated_at: now } });
      if (!claimed.modifiedCount) continue;
      // may go below zero when already withdrawn: the next earnings make it up
      await (await DatabaseService.getCollection('users')).updateOne({ user_id: item.seller_id }, { $inc: { wallet_balance: -back }, $currentDate: { updated_at: true } });
      const txns = await DatabaseService.getCollection('transactions');
      await txns.insertOne({
        transaction_id: `txn_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`, user_id: item.seller_id, user_type: 'merch', transaction_type: 'debit',
        amount: back, gross_amount: r2(e.gross * share), platform_fee: r2(e.fee * share), earning_key: key, order_id: String(o._id), reference_id: o.order_number,
        description: `Taken back, order refunded: ${what}`, payment_method: 'wallet', status: 'completed', created_at: now, updated_at: now,
      });
      await txns.updateOne({ earning_key: key, transaction_type: 'commission' }, { $set: { amount: r2(e.fee * (1 - share)), updated_at: now, ...(share === 1 && { status: 'cancelled' }) } });
      alertUser(String(item.seller_id), 'Order refunded', `${inr(back)} was taken back for ${what} because the customer was refunded.`, { order_id: String(o._id) }, NotificationType.ORDER_UPDATE);
      continue;
    }

    if (!paid || item.earning || !(o.status === 'delivered' || item.fulfilment_status === 'delivered')) continue;
    const price = Number(item.total_price ?? Number(item.price_at_time || 0) * Number(item.quantity || 0));
    // new orders: prices are before GST; old ones (no gst_mode) had the GST inside
    const gross = o.gst_mode ? r2(price) : r2(price - gstIn(price, Number(o.gst_rate) || 0));
    const user = gross > 0 ? await earner(item.seller_id) : null;
    if (!user) continue;
    const e = split(gross, gross * platformPct(user, rules) / 100);
    // updated_at moves too: the seller's own screen saves the whole item list and checks it
    const claimed = await orders.updateOne({ ...same, payment_status: o.payment_status, [`${at}.earning`]: { $exists: false } },
      { $set: { [`${at}.earning`]: e, [`${at}.fulfilment_status`]: 'delivered', [`${at}.delivered_at`]: item.delivered_at || now, updated_at: now } });
    if (claimed.modifiedCount) await pay(user, e, key, what, { order_id: String(o._id), reference_id: o.order_number, service_type: 'product' });
  }
}
