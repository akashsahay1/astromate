import SectionHeading from "@/components/SectionHeading";
import { Link } from "react-router-dom";
import { ArrowRight, Heart, BriefcaseBusiness, House, ChartLine, HeartPulse, Sparkle, type LucideProps } from "lucide-react";
import type { ReactNode } from "react";
import { Button } from "@/components/ui/button";
import { consultationTopics, matchesConsultationTopic } from "@/data/consultationTopics";
import { useAstrologers } from "@/hooks/useAstrologers";
import { useT } from "@/hooks/useLang";

// Arvind ji's card design (WhatsApp, 2026-12-26): one colour per topic, a solid icon chip, a large line drawing on the right,
// and how many of our astrologers cover the topic (real count, same matching as the /astrologers?topic= filter).
const art = (c: string): Record<string, ReactNode> => ({
  love: (
    <>
      <path d="M30 70 12 52a12 12 0 0 1 17-17l1 1 1-1a12 12 0 0 1 17 17Z" fill={`${c}26`} stroke={c} strokeWidth="3" strokeLinejoin="round" />
      <path d="M55 64 41 50a10 10 0 0 1 14-14l1 1 1-1a10 10 0 0 1 14 14Z" fill={`${c}BB`} />
    </>
  ),
  marriage: (
    <g fill="none" stroke={c} strokeWidth="2.5">
      <rect x="12" y="14" width="56" height="56" fill={`${c}22`} />
      <path d="M12 14l56 56M68 14 12 70M40 14 68 42 40 70 12 42Z" />
      <rect x="37" y="39" width="6" height="6" fill={c} stroke="none" />
    </g>
  ),
  career: (
    <g stroke={c} strokeWidth="3" strokeLinejoin="round">
      <rect x="12" y="28" width="56" height="38" rx="5" fill={`${c}22`} />
      <path d="M31 28v-6a4 4 0 0 1 4-4h10a4 4 0 0 1 4 4v6M12 44h56" fill="none" />
      <rect x="34" y="40" width="12" height="8" rx="2" fill={c} />
    </g>
  ),
  vastu: (
    <g stroke={c} strokeWidth="3" strokeLinejoin="round">
      <path d="M10 40 40 14l30 26" fill="none" />
      <path d="M18 34v34h44V34" fill={`${c}22`} />
      <circle cx="40" cy="36" r="4.5" fill="none" />
      <rect x="33" y="50" width="14" height="18" fill={c} />
    </g>
  ),
  business: (
    <g stroke={c} strokeWidth="3" strokeLinejoin="round">
      <rect x="14" y="48" width="11" height="20" rx="2" fill={`${c}22`} />
      <rect x="33" y="38" width="11" height="30" rx="2" fill={`${c}22`} />
      <rect x="52" y="26" width="11" height="42" rx="2" fill={c} />
      <path d="M14 36 34 22l10 8 22-18M56 12h10v10" fill="none" />
    </g>
  ),
  family: (
    <g stroke={c} strokeWidth="3">
      <circle cx="26" cy="36" r="8" fill="none" />
      <path d="M10 68a16 16 0 0 1 32 0Z" fill={`${c}22`} />
      <circle cx="54" cy="34" r="8" fill={c} stroke="none" />
      <path d="M38 68a16 16 0 0 1 32 0Z" fill={c} stroke="none" />
      <path d="M40 24 35 19a3.5 3.5 0 0 1 5-5 3.5 3.5 0 0 1 5 5Z" fill={c} stroke="none" />
    </g>
  ),
});

// Two linked rings, for the marriage chip (lucide has none)
const Rings = (props: LucideProps) => (
  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" {...props}><circle cx="9" cy="12" r="5" /><circle cx="15" cy="12" r="5" /></svg>
);

const topicStyle: Record<string, { c: string; icon: (p: LucideProps) => ReactNode }> = {
  love: { c: "#E11D58", icon: Heart },
  marriage: { c: "#EA8A0C", icon: Rings },
  career: { c: "#16A34A", icon: BriefcaseBusiness },
  vastu: { c: "#7C3AED", icon: House },
  business: { c: "#0E8FB5", icon: ChartLine },
  family: { c: "#E0245E", icon: HeartPulse },
};

const ConsultationTopics = () => {
  const t = useT();
  const { data: astrologers = [] } = useAstrologers();
  return (
  <section className="bg-background py-10 lg:py-14" aria-labelledby="consultation-topics-title">
    <div className="container mx-auto px-4">
      <SectionHeading
        id="consultation-topics-title"
        className="mb-8 flex-wrap"
        text={t("Talk to an|Expert Astrologer Today", "आज ही बात करें|विशेषज्ञ ज्योतिषी से")}
      >
        <Button asChild variant="outline" className="border-primary/25 text-primary hover:bg-secondary hover:text-primary">
          <Link to="/astrologers">{t("View all astrologers", "सभी ज्योतिषी देखें")} <ArrowRight aria-hidden="true" /></Link>
        </Button>
      </SectionHeading>
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 lg:gap-5">
        {consultationTopics.map((topic) => {
          const { c, icon: Icon } = topicStyle[topic.id];
          const count = astrologers.filter((a) => matchesConsultationTopic(`${a.specialty} ${a.about}`, topic)).length;
          return (
            <Link
              key={topic.id}
              to={`/astrologers?topic=${topic.id}`}
              style={{ borderColor: `${c}33`, backgroundImage: `linear-gradient(135deg, #FFFFFF 35%, ${c}14 100%)` }}
              className="group relative flex min-h-[156px] flex-col justify-between overflow-hidden rounded-2xl border p-4 transition-all duration-300 hover:-translate-y-1 hover:shadow-lg sm:p-5"
            >
              <span className="flex h-8 w-8 items-center justify-center rounded-lg text-white shadow-sm" style={{ backgroundColor: c }}>
                <Icon aria-hidden="true" className="h-4 w-4" />
              </span>
              <span aria-hidden="true" className="pointer-events-none absolute right-5 top-3 h-[84px] w-[84px] transition-transform duration-300 group-hover:scale-105">
                <span className="absolute inset-1 rounded-full" style={{ backgroundColor: `${c}12` }} />
                <svg viewBox="0 0 80 80" className="relative h-full w-full">{art(c)[topic.id]}</svg>
                {topic.id !== "marriage" && topic.id !== "business" && (
                  <Sparkle className="absolute -right-3 -top-1 h-4 w-4" style={{ color: c, fill: c }} />
                )}
              </span>
              <span className="relative mt-8 flex w-full items-end justify-between gap-3">
                <span className="min-w-0">
                  <span className="block text-base font-semibold text-card-foreground">{t(topic.labelEn, topic.label)}</span>
                  {count > 0 && (
                    <span className="mt-1 flex items-center gap-1.5 text-xs text-muted-foreground">
                      <span className="h-1.5 w-1.5 rounded-full" style={{ backgroundColor: c }} />
                      {t(`${count} astrologer${count === 1 ? "" : "s"}`, `${count} ज्योतिषी`)}
                    </span>
                  )}
                </span>
                <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full border bg-white transition-colors" style={{ borderColor: `${c}55`, color: c }}>
                  <ArrowRight aria-hidden="true" className="h-4 w-4 transition-transform motion-safe:group-hover:translate-x-0.5" />
                </span>
              </span>
            </Link>
          );
        })}
      </div>
    </div>
  </section>
  );
};

export default ConsultationTopics;
