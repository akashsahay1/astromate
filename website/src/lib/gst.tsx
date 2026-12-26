// GST "Option A" (admin/src/lib/gst.ts): prices are before GST. GST is added on top when paying by card/UPI
// (wallet recharge, shop order); anything paid from the wallet adds none, because its GST was paid at recharge.
// Old records (no gst_mode) had the GST inside the price and still read "incl. … GST".
import { gstOn, useGstRate } from "@/lib/gst-rate";
import { useT } from "@/hooks/useLang";
import { inr } from "@/lib/cart";

/** The GST row of a cart or checkout summary: "GST (18%) ₹108", or "GST · paid at wallet recharge" when paying from the wallet. */
export const GstRow = ({ base, wallet = false }: { base: number; wallet?: boolean }) => {
  const t = useT();
  const rate = useGstRate();
  if (rate === undefined) return null;
  return (
    <div className="flex justify-between gap-2 text-sm">
      <span>{wallet ? "GST" : `GST (${rate}%)`}</span>
      <span className={wallet ? "text-muted-foreground text-right" : ""}>{wallet ? t("Paid at wallet recharge", "वॉलेट रिचार्ज पर दिया गया") : inr(gstOn(base, rate))}</span>
    </div>
  );
};

/** Small line under a price. Shop: "+ 18% GST at checkout". Wallet-paid pujas and plans: GST was paid at recharge. */
export const GstNote = ({ wallet = false }: { wallet?: boolean }) => {
  const t = useT();
  const rate = useGstRate();
  if (rate === undefined) return null;
  return (
    <span className="mt-1 block text-xs text-muted-foreground">
      {wallet ? t(`Paid from your wallet. ${rate}% GST is added when you recharge.`, `वॉलेट से भुगतान। ${rate}% GST रिचार्ज पर जुड़ता है।`)
        : t(`+ ${rate}% GST at checkout (none if you pay from your wallet)`, `+ ${rate}% GST चेकआउट पर (वॉलेट से भुगतान पर नहीं)`)}
    </span>
  );
};

export type GstInfo = { gst_mode?: string; gst_rate?: number; gst_amount?: number; base_amount?: number; total_amount?: number };

/** The GST saved with a past payment, under its amount. */
export const GstPaid = ({ g }: { g: GstInfo }) => {
  const t = useT();
  const line = g.gst_mode === "exclusive"
    ? t(`${inr(g.base_amount ?? 0)} + ${inr(g.gst_amount ?? 0)} GST (${g.gst_rate}%) = ${inr(g.total_amount ?? 0)} paid`,
      `${inr(g.base_amount ?? 0)} + ${inr(g.gst_amount ?? 0)} GST (${g.gst_rate}%) = ${inr(g.total_amount ?? 0)} भुगतान`)
    : g.gst_mode === "wallet" ? t("GST paid at recharge", "GST रिचार्ज पर दिया गया")
    : g.gst_amount ? t(`incl. ${inr(g.gst_amount)} GST (${g.gst_rate}%)`, `${inr(g.gst_amount)} GST (${g.gst_rate}%) शामिल`) : "";
  return line ? <span className="block text-xs font-normal text-muted-foreground">{line}</span> : null;
};
