import SectionHeading from "@/components/SectionHeading";
import { Star } from "lucide-react";
import { useTestimonials, useSiteContent } from "@/hooks/useSupabaseData";
import { usePick, useT } from "@/hooks/useLang";

const Testimonials = () => {
  const { data } = useTestimonials();
  const { content } = useSiteContent();
  const t = useT();
  const pick = usePick();
  const testimonials = data;
  const eyebrow = content.testimonials_eyebrow || t("What People Say", "लोग क्या कहते हैं");
  const heading = content.testimonials_heading || t("Real Stories", "असली सच");

  if (!testimonials.length) return null;

  return (
    <section className="py-10 lg:py-14 bg-[linear-gradient(135deg,hsl(243_47%_15%)_0%,hsl(243_50%_25%)_100%)]">
      <div className="container mx-auto px-4">
        <SectionHeading text={heading} onDark />

        <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-6">
          {testimonials.map((r) => (
            <div
              key={r.id || r.name + r.location}
              className="rounded-2xl bg-white/5 border border-white/10 backdrop-blur-sm p-6 hover:bg-white/10 transition-colors"
            >
              <div className="flex items-center gap-3">
                <div className="w-11 h-11 rounded-full bg-[radial-gradient(circle_at_30%_30%,hsl(var(--hero-gold-light)),hsl(var(--hero-gold)))] flex items-center justify-center text-[hsl(var(--hero-dark-brown))] font-bold">
                  {String(pick(r, "name") ?? "").charAt(0)}
                </div>
                <div>
                  <div className="font-semibold text-primary-foreground">{pick(r, "name")}</div>
                  <div className="text-xs text-primary-foreground/60">{pick(r, "location")}</div>
                </div>
                <div className="ml-auto flex gap-0.5">
                  {[...Array(5)].map((_, i) => (
                    <Star
                      key={i}
                      className="h-3.5 w-3.5 fill-rating text-rating"
                    />
                  ))}
                </div>
              </div>
              <p className="mt-4 text-sm text-primary-foreground/80 leading-relaxed">
                “{pick(r, "text")}”
              </p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
};

export default Testimonials;
