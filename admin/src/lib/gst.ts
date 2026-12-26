import DatabaseService from './database';

// GST, "Option A" (user decision 2026-12-26): prices are before GST, and GST is added on top when money comes in
// through Razorpay: a wallet recharge (₹100 + ₹18 GST = ₹118 paid, ₹100 in the wallet) or a shop order paid by card/UPI.
// Money in the wallet has already paid its GST, so calls, chats, bookings and orders paid from the wallet add none.
// Records from before this have no gst_mode: their gst_amount is the GST inside the amount (gstIn), shown as "Includes GST".

/** GST contained in an amount that includes it: ₹118 at 18% → ₹18. */
export const gstIn = (amount: number, rate: number) => Math.round((amount * rate / (100 + rate)) * 100) / 100;

/** GST % from Settings → General. */
export async function gstRate(): Promise<number> {
  const c = (await (await DatabaseService.getCollection('app_settings')).findOne({ type: 'general' }))?.commission;
  const n = Number(c?.gstRate ?? 18);
  return Number.isFinite(n) && n >= 0 && n <= 100 ? n : 18;
}

const r2 = (n: number) => Math.round(n * 100) / 100;

/** GST added on top of a base amount, saved with the payment: ₹100 at 18% → ₹18 GST, ₹118 total. */
export const gstOnTop = (base: number, rate: number) => {
  const gst = r2(base * rate / 100);
  return { base_amount: r2(base), gst_rate: rate, gst_amount: gst, total_amount: r2(base + gst), gst_mode: 'exclusive' as const };
};

/** Paid from the wallet: the GST was already paid when the wallet was recharged. */
export const GST_PAID_AT_RECHARGE = { gst_mode: 'wallet' as const };

/** Old records only (prices included GST). Saved with each sale, so a later change of the rate never rewrites old bills. */
export const gstFields = (amount: number, rate: number) => ({ gst_rate: rate, gst_amount: gstIn(amount, rate) });
