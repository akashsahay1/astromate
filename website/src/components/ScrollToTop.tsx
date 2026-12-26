import { useLayoutEffect } from "react";
import { useLocation, useNavigationType } from "react-router-dom";

/** A new page opens at its top. Back / forward keep the browser's own position, and #links go to their section. */
const ScrollToTop = () => {
  const { pathname, hash, key } = useLocation();
  const type = useNavigationType();
  useLayoutEffect(() => {
    if (type === "POP") return;
    if (!hash) {
      window.scrollTo({ top: 0, behavior: "instant" });
      return;
    }
    // Home sections load their data after the page opens, so the section appears late and the ones above it
    // grow: re-align it below the sticky navbar every time the page changes size, for up to 10 s,
    // unless the visitor scrolls first. (Stopping once it "looked still" missed slow loads on the live site.)
    const align = () => {
      const el = document.getElementById(decodeURIComponent(hash.slice(1)));
      if (!el) return;
      const off = el.getBoundingClientRect().top - 72;
      if (Math.abs(off) >= 4) window.scrollTo({ top: window.scrollY + off, behavior: "instant" });
    };
    const events = ["wheel", "touchstart", "keydown", "mousedown"];
    const ro = new ResizeObserver(align);
    const stop = () => { ro.disconnect(); window.clearTimeout(timer); events.forEach((e) => window.removeEventListener(e, stop)); };
    events.forEach((e) => window.addEventListener(e, stop, { passive: true }));
    ro.observe(document.body);
    const timer = window.setTimeout(stop, 10_000);
    align();
    return stop;
  }, [pathname, hash, key, type]);
  return null;
};

export default ScrollToTop;
