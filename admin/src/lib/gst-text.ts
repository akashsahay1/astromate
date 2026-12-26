// How a saved payment's GST reads on admin screens (no server imports, safe in client pages). Modes: lib/gst.ts.
export type GstInfo = { gst_mode?: string; gst_rate?: number; gst_amount?: number; base_amount?: number; total_amount?: number };
const inr = (n?: number) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;

/** Rows for a detail card. */
export function gstLines(g: GstInfo): [string, string][] {
  if (g.gst_mode === 'exclusive') return [['Before GST', inr(g.base_amount)], [`GST (${g.gst_rate}%)`, inr(g.gst_amount)], ['Total paid', inr(g.total_amount)]];
  if (g.gst_mode === 'wallet') return [['GST', 'Paid at wallet recharge']];
  return g.gst_amount ? [[`Includes GST (${g.gst_rate ?? 18}%)`, inr(g.gst_amount)]] : [];
}

/** One short line under an amount in a table. */
export const gstShort = (g: GstInfo) =>
  g.gst_mode === 'exclusive' ? `+ ${inr(g.gst_amount)} GST = ${inr(g.total_amount)} paid`
  : g.gst_mode === 'wallet' ? 'GST paid at recharge'
  : g.gst_amount ? `incl. ${inr(g.gst_amount)} GST` : '';
