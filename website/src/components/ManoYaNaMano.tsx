import SectionHeading from "@/components/SectionHeading";
import { useEffect, useState } from "react";
import { fetchSite, type BeliefPoint as Point, type ManoBelief } from "@/hooks/useSupabaseData";
import { usePick, useT } from "@/hooks/useLang";

type Belief = { id?: string; title: string; title_en?: string; points: Point[]; points_en?: Point[] };

const ManoYaNaMano = () => {
  const [beliefs, setBeliefs] = useState<Belief[]>([]);
  const t = useT();
  const pick = usePick();

  useEffect(() => {
    (async () => {
      const data = await fetchSite<ManoBelief[]>("mano_beliefs").catch(() => null);
      if (data && data.length) {
        setBeliefs(data.map((r) => ({ id: r.id, title: r.title, title_en: r.title_en, points: r.points || [], points_en: r.points_en })));
      }
    })();
  }, []);

  if (!beliefs.length) return null;

  return (
    <section id="mano-ya-na-mano" className="py-8 lg:py-12 bg-[#FDF6E3]">
      <div className="container mx-auto px-4">
        <SectionHeading
          text={t("Believe It|or Not", "मानो या|ना मानो")}
          subtitle={t("Simple remedies rooted in traditional Vastu and astrology beliefs", "परंपरागत वास्तु और ज्योतिष मान्यताओं पर आधारित सरल उपाय")}
        />

        {/* Cards */}
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 xl:grid-cols-5 gap-5">
          {beliefs.map((belief, idx) => (
            <div
              key={belief.id || idx}
              className="relative bg-[#FFFDF5] rounded-[14px] border border-[hsl(40,50%,85%)] shadow-md hover:shadow-xl hover:-translate-y-1 transition-all duration-300 p-5 pt-6 overflow-hidden"
            >
              {/* Folded corner */}
              <div className="absolute top-0 right-0 w-0 h-0 border-t-[26px] border-l-[26px] border-t-primary border-l-transparent" />

              <h3 className="text-lg font-bold text-primary mb-4 pr-6 leading-snug">
                {pick(belief, "title")}
              </h3>

              <div className="space-y-3">
                {(pick(belief, "points") as Point[]).map((point, i) => (
                  <p key={i} className="text-[0.8rem] text-muted-foreground leading-relaxed">
                    <span className="font-semibold text-foreground">{point.heading} </span>
                    {point.text}
                  </p>
                ))}
              </div>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
};

export default ManoYaNaMano;
