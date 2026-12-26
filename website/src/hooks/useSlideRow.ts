import { useCallback, useEffect, useState } from "react";

/** State for a line of filter chips that slides (components/SlideRow.tsx). The arrows switch off at each end. */
export function useSlideRow() {
  const [el, ref] = useState<HTMLDivElement | null>(null);
  const [can, setCan] = useState({ left: false, right: false });
  const update = useCallback(() => {
    if (el) setCan({ left: el.scrollLeft > 1, right: el.scrollLeft + el.clientWidth < el.scrollWidth - 1 });
  }, [el]);
  useEffect(() => {
    if (!el) return;
    const ro = new ResizeObserver(update); // also fires once at the start
    ro.observe(el);
    return () => ro.disconnect();
  }, [el, update]);
  const slide = (dir: 1 | -1) => el?.scrollBy({ left: dir * el.clientWidth * 0.7, behavior: "smooth" });
  return { el, ref, can, update, slide };
}
export type SlideRowState = ReturnType<typeof useSlideRow>;
