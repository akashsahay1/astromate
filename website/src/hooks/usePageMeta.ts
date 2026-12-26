import { useEffect } from "react";

// The site's defaults (same as index.html), put back when the page closes
const TITLE = "Astromate — India's Trusted Astrology Platform";
const DESCRIPTION = "Astromate — Vedic astrology, Kundli, Panchang, horoscopes and consultations with experienced astrologers. India's trusted astrology platform.";

const put = (title: string, description: string, path?: string) => {
  document.title = title;
  document.querySelector('meta[name="description"]')?.setAttribute("content", description);
  let link = document.querySelector<HTMLLinkElement>('link[rel="canonical"]');
  if (!path) return link?.remove();
  if (!link) {
    link = document.createElement("link");
    link.rel = "canonical";
    document.head.append(link);
  }
  link.href = `https://astromate.online${path}`;
};

/** This page's own title, description and main address. The server sends the same for /shop pages on first load (admin/src/lib/shop-page.ts). */
export function usePageMeta(title: string | undefined, description: string | undefined, path: string) {
  useEffect(() => {
    if (!title) return;
    put(title, description || DESCRIPTION, path);
    return () => put(TITLE, DESCRIPTION);
  }, [title, description, path]);
}
