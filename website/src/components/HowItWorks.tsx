import SectionHeading from "@/components/SectionHeading";
import { useHomepageSteps, useSiteContent } from "@/hooks/useSupabaseData";
import { usePick, useT } from "@/hooks/useLang";

const HowItWorks = () => {
  const { data } = useHomepageSteps();
  const { content } = useSiteContent();
  const t = useT();
  const pick = usePick();
  const steps = data;
  const numWords: Record<number, string> = { 3: "तीन", 4: "चार", 5: "पाँच", 6: "छह" };
  const numWordsEn: Record<number, string> = { 3: "Three", 4: "Four", 5: "Five", 6: "Six" };
  const countWord = t(numWordsEn[steps.length], numWords[steps.length]) || `${steps.length}`;
  const eyebrow = content.howitworks_eyebrow || t("How It Works", "हम कैसे काम करते हैं");
  const heading = (content.howitworks_heading || t("It's Simple — Just {count} Steps", "असली सच — सिर्फ़ {count} चरण")).replace(
    "{count}",
    countWord
  );
  const colsClass =
    steps.length >= 5
      ? "lg:grid-cols-5"
      : steps.length === 4
      ? "lg:grid-cols-4"
      : "lg:grid-cols-3";

  if (!steps.length) return null;

  return (
    <section className="py-10 lg:py-14 bg-background">
      <div className="container mx-auto px-4">
        <SectionHeading text={heading} />

        <div className={`grid sm:grid-cols-2 ${colsClass} gap-x-6 gap-y-12 relative`}>
          {steps.map((step, i) => (
            <div key={step.title} className="flex flex-col items-center text-center">
              <div className="relative mb-6">
                <div className="w-16 h-16 rounded-full bg-[radial-gradient(circle_at_30%_30%,hsl(var(--hero-gold-light)),hsl(var(--hero-gold)))] flex items-center justify-center shadow-lg shadow-[hsl(var(--hero-gold)/0.4)]">
                  <span className="text-2xl font-extrabold text-[hsl(var(--hero-dark-brown))]">
                    {i + 1}
                  </span>
                </div>
              </div>
              <h3 className="font-bold text-lg text-foreground">{pick(step, "title")}</h3>
              <p className="mt-2 text-sm text-muted-foreground leading-relaxed">
                {pick(step, "description")}
              </p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
};

export default HowItWorks;
