// GST rate from Settings → General, and GST on top of a base amount (components: lib/gst.tsx).
import { useQuery } from "@tanstack/react-query";
import { api } from "@/lib/api";

/** GST on top of a base amount, rounded like the server: ₹100 at 18% → ₹18. */
export const gstOn = (base: number, rate: number) => Math.round(base * rate) / 100;

export const useGstRate = () =>
  useQuery({ queryKey: ["gst"], queryFn: async () => (await api<{ rate: number }>("/public/gst")).rate, staleTime: 10 * 60_000 }).data;

