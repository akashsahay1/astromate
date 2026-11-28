// Formatting helpers shared by the account pages.

export const rupees = (n?: number) => `₹${Number(n || 0).toLocaleString("en-IN", { maximumFractionDigits: 2 })}`;

export const when = (d?: string) => {
  const date = d ? new Date(d) : null;
  return date && !isNaN(+date) ? date.toLocaleString("en-IN", { dateStyle: "medium", timeStyle: "short" }) : "";
};

const STATUS: Record<string, [string, string]> = {
  pending: ["Pending", "लंबित"], confirmed: ["Confirmed", "कन्फ़र्म"], processing: ["Processing", "तैयार हो रहा है"],
  shipped: ["Shipped", "भेज दिया गया"], out_for_delivery: ["Out for delivery", "डिलीवरी के लिए निकला"], delivered: ["Delivered", "डिलीवर हो गया"],
  cancelled: ["Cancelled", "रद्द"], refunded: ["Refunded", "रिफ़ंड हो गया"], payment_failed: ["Payment failed", "भुगतान विफल"],
  failed: ["Failed", "विफल"], awaiting_payment: ["Awaiting payment", "भुगतान बाकी"], paid: ["Paid", "भुगतान हो गया"], completed: ["Completed", "पूरा हुआ"],
};
/** Translated label for an API status value (falls back to the raw value). */
export const statusLabel = (t: (en: string, hi: string) => string, s?: string) =>
  s && STATUS[s] ? t(...STATUS[s]) : (s || "").replace(/_/g, " ");
