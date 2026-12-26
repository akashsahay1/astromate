// The finished kundli: North Indian chart, planets, dasha. Same content as the app's result screen.
import { Link } from "react-router-dom";
import LagnaChart from "@/components/LagnaChart";
import { Button } from "@/components/ui/button";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useT } from "@/hooks/useLang";
import type { BirthDetails } from "@/lib/birth";
import { isoToDmy } from "@/lib/birth";
import { PLANETS, dms, starIndex } from "@/lib/lagna";
import { NAKSHATRAS_HI, RASHIS_HI, todayIst, type Kundli } from "@/lib/panchang";

const year = (s: string) => s.slice(0, 4);

const KundliResult = ({ kundli, birth, onNew }: { kundli: Kundli; birth: BirthDetails; onNew: () => void }) => {
  const t = useT();
  const name = (p: string) => t(p, PLANETS[p][0]);
  const sign = (p: { rashi: string; sign: number }) => t(p.rashi, RASHIS_HI[p.sign - 1]);
  const star = (n: string) => t(n, NAKSHATRAS_HI[starIndex(n)] ?? n);
  const find = (n: string) => kundli.planets.find((p) => p.name === n)!;
  const today = todayIst();
  const now = kundli.dasha.find((d) => d.from <= today && d.to > today);
  const { present, marsHouse } = kundli.mangalDosha;

  return (
    <div className="space-y-5 rounded-lg border border-border bg-card p-6 shadow-lg">
      <div>
        <h2 className="text-xl font-bold text-foreground">{birth.name}</h2>
        <p className="text-sm text-muted-foreground">
          {[isoToDmy(birth.dob), birth.tob, birth.place].filter(Boolean).join(" · ")}
        </p>
      </div>

      <Tabs defaultValue="chart">
        <TabsList className="grid w-full grid-cols-3">
          <TabsTrigger value="chart">{t("Chart", "कुंडली")}</TabsTrigger>
          <TabsTrigger value="planets">{t("Planets", "ग्रह")}</TabsTrigger>
          <TabsTrigger value="dasha">{t("Dasha", "दशा")}</TabsTrigger>
        </TabsList>

        <TabsContent value="chart" className="space-y-4">
          <LagnaChart kundli={kundli} />
          <div className="flex flex-wrap justify-center gap-2 text-sm font-semibold">
            {[
              `${name("Lagna")}: ${sign(find("Lagna"))}`,
              `${t("Moon sign", "चंद्र राशि")}: ${sign(find("Moon"))}`,
              `${t("Nakshatra", "नक्षत्र")}: ${star(find("Moon").nakshatra)} ${find("Moon").pada}`,
            ].map((x) => <span key={x} className="rounded-full bg-secondary px-3 py-1 text-foreground">{x}</span>)}
          </div>
        </TabsContent>

        <TabsContent value="planets" className="space-y-4">
          <table className="w-full text-left text-sm">
            <thead className="text-xs text-muted-foreground">
              <tr>{[t("Planet", "ग्रह"), t("Sign", "राशि"), t("Nakshatra", "नक्षत्र"), t("House", "भाव")].map((h) => <th key={h} className="py-2 font-semibold">{h}</th>)}</tr>
            </thead>
            <tbody>
              {kundli.planets.map((p) => (
                <tr key={p.name} className="border-t border-border">
                  <td className="py-2 font-bold" style={{ color: PLANETS[p.name][1] }}>{name(p.name)}{p.retro && <span className="font-normal text-muted-foreground"> ({t("R", "वक्री")})</span>}</td>
                  <td className="py-2">{sign(p)} {dms(p.deg)}</td>
                  <td className="py-2">{star(p.nakshatra)} {p.pada}</td>
                  <td className="py-2">{p.house}</td>
                </tr>
              ))}
            </tbody>
          </table>
          <p className="rounded-lg bg-secondary p-3 text-sm">
            <strong>{t("Mangal dosha", "मंगल दोष")}: {present ? t("Yes", "है") : t("No", "नहीं है")}</strong> · {t(`Mars in house ${marsHouse}`, `मंगल भाव ${marsHouse} में`)}
          </p>
        </TabsContent>

        <TabsContent value="dasha">
          <ul className="text-sm">
            {kundli.dasha.map((d) => (
              <li key={d.from} className={`flex justify-between border-b border-border px-2 py-2.5 ${d === now ? "rounded bg-secondary font-bold text-primary" : ""}`}>
                <span>{name(d.lord)} {t("mahadasha", "महादशा")}{d === now && ` · ${t("running now", "अभी चल रही है")}`}</span>
                <span>{year(d.from)} – {year(d.to)}</span>
              </li>
            ))}
          </ul>
        </TabsContent>
      </Tabs>

      {!birth.tob && (
        <p className="rounded-lg bg-secondary p-3 text-sm text-muted-foreground">
          {t("Birth time was not given, so 12:00 noon was used. The lagna and houses depend on the exact time.", "जन्म समय नहीं दिया गया, इसलिए दोपहर 12:00 बजे लिया गया है। लग्न और भाव सही समय पर निर्भर करते हैं।")}
        </p>
      )}
      <div className="grid gap-3 sm:grid-cols-2">
        <Button asChild><Link to="/astrologers">{t("Talk to an astrologer", "ज्योतिषी से बात करें")}</Link></Button>
        <Button variant="outline" onClick={onNew}>{t("Make another kundli", "दूसरी कुंडली बनाएं")}</Button>
      </div>
    </div>
  );
};

export default KundliResult;
