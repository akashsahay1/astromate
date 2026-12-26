import type { ReactNode } from "react";
import { Link } from "react-router-dom";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { Button } from "@/components/ui/button";
import { useT } from "@/hooks/useLang";
import type { SlideRowState } from "@/hooks/useSlideRow";

/** Filter chips on one line that slides sideways. */
export const SlideRow = ({ row, children }: { row: SlideRowState; children: ReactNode }) => (
  <div ref={row.ref} onScroll={row.update} className="flex min-w-0 flex-1 gap-3 overflow-x-auto p-1 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
    {children}
  </div>
);

/** The ‹ › buttons of a SlideRow, for the right side of the section heading. */
export const SlideArrows = ({ row }: { row: SlideRowState }) => {
  const t = useT();
  const look = "h-9 w-9 shrink-0 rounded-full";
  return (
    <div className="flex shrink-0 gap-2">
      <Button variant="outline" size="icon" className={look} disabled={!row.can.left} onClick={() => row.slide(-1)} aria-label={t("Previous filters", "पिछले फ़िल्टर")}>
        <ChevronLeft className="h-4 w-4" />
      </Button>
      <Button variant="outline" size="icon" className={look} disabled={!row.can.right} onClick={() => row.slide(1)} aria-label={t("More filters", "और फ़िल्टर")}>
        <ChevronRight className="h-4 w-4" />
      </Button>
    </div>
  );
};

export const FilterChip = ({ active, onClick, children }: { active: boolean; onClick: () => void; children: ReactNode }) => (
  <Button variant={active ? "default" : "outline"} size="sm" aria-pressed={active} className="shrink-0 rounded-full" onClick={onClick}>
    {children}
  </Button>
);

/** A chip that opens its own page. */
export const FilterLink = ({ active, to, children }: { active: boolean; to: string; children: ReactNode }) => (
  <Button asChild variant={active ? "default" : "outline"} size="sm" className="shrink-0 rounded-full">
    <Link to={to} aria-current={active ? "page" : undefined}>{children}</Link>
  </Button>
);
