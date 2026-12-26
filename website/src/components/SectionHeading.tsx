import type { ReactNode } from "react";

type Props = {
  /** "Our|Expert Astrologers": the part after "|" is in the brand colour. Without "|", the part after a dash or the last word is. */
  text: string;
  subtitle?: string;
  id?: string;
  as?: "h1" | "h2" | "h3";
  /** On a dark or red background: white + yellow, because black and red cannot be read there. */
  onDark?: boolean;
  className?: string;
  /** Shown on the right side of the heading (arrows, a link). */
  children?: ReactNode;
};

/** The one heading style for homepage sections: left-aligned, black + brand red. */
const SectionHeading = ({ text, subtitle, id, as: Tag = "h2", onDark, className = "mb-8", children }: Props) => {
  // Headings written in admin have no "|": split after a dash, else before the last word
  const at = text.includes("|") ? text.indexOf("|") : text.includes("— ") ? text.indexOf("— ") + 1 : text.trim().lastIndexOf(" ");
  const first = text.slice(0, Math.max(at, 0)).trim();
  const accent = text.slice(at + 1).trim();
  return (
    <div className={`flex items-center justify-between gap-4 text-left ${className}`}>
      <div className="min-w-0">
        <Tag id={id} className={`font-sans text-2xl font-bold lg:text-3xl ${onDark ? "text-white" : "text-foreground"}`}>
          {first} <span className={onDark ? "text-[hsl(var(--hero-gold-light))]" : "text-primary"}>{accent}</span>
        </Tag>
        {subtitle && <p className={`mt-1 text-sm ${onDark ? "text-white/80" : "text-muted-foreground"}`}>{subtitle}</p>}
      </div>
      {children}
    </div>
  );
};

export default SectionHeading;
