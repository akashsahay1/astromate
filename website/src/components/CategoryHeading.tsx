import { useEffect, type ReactNode } from "react";
import SectionHeading from "@/components/SectionHeading";
import { SlideArrows, SlideRow } from "@/components/SlideRow";
import { useSlideRow } from "@/hooks/useSlideRow";

type Props = { text: string; subtitle?: string; as?: "h1" | "h2"; /** SlideRow chips; the chosen one has aria-current or aria-pressed. */ children: ReactNode };

/** A shop heading with the category buttons on its right. However many there are, they stay on one line and slide. On a phone they go under the heading. */
const CategoryHeading = ({ text, subtitle, as, children }: Props) => {
  const row = useSlideRow();
  const el = row.el;
  // A category page opens with its own button in view
  useEffect(() => {
    const on = el?.querySelector<HTMLElement>('[aria-current="page"]');
    if (el && on) el.scrollLeft = on.offsetLeft - el.offsetLeft - (el.clientWidth - on.offsetWidth) / 2;
  }, [el, children]);
  return (
    <SectionHeading as={as} text={text} subtitle={subtitle} className="mb-5 flex-col !items-stretch md:flex-row md:!items-center md:gap-10 md:[&>div:first-child]:shrink-0">
      <div className="flex min-w-0 items-center gap-3 md:flex-1 md:[&>div:first-child>*:first-child]:ml-auto">
        <SlideRow row={row}>{children}</SlideRow>
        {(row.can.left || row.can.right) && <div className="hidden md:block"><SlideArrows row={row} /></div>}
      </div>
    </SectionHeading>
  );
};

export default CategoryHeading;
