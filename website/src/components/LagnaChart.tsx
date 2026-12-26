// लग्न कुंडली the way pandits draw it (client's sample, 2026-12-19): planet name in colour with its degree, nakshatra and pada;
// a red minus marks a retrograde planet. One wide layout, and a tall one for phones so the text stays readable.
import { useT } from "@/hooks/useLang";
import { HOUSES, NUM, PLANETS, STAR_EN, STAR_HI, dms, place, starIndex } from "@/lib/lagna";
import type { Kundli } from "@/lib/panchang";

type Planet = Kundli["planets"][number];

const Chart = ({ kundli, W, H, tall, className }: { kundli: Kundli; W: number; H: number; tall?: boolean; className: string }) => {
  const t = useT();
  const hw = W / 2, hh = H / 2;
  const [w, h] = tall ? [t("en", "hi") === "en" ? 56 : 50, 37] : [t("en", "hi") === "en" ? 134 : 118, 31];
  const label = (p: Planet) => t(p.name, PLANETS[p.name][0]);
  return (
    <svg viewBox={`-1.5 -1.5 ${W + 3} ${H + 3}`} role="img" aria-label={t("North Indian birth chart", "उत्तर भारतीय लग्न कुंडली")} className={className}>
      <path d={`M0 0H${W}V${H}H0ZM0 0L${W} ${H}M${W} 0L0 ${H}M${hw} 0L${W} ${hh}L${hw} ${H}L0 ${hh}Z`} fill="#FFFDF5" stroke="#1A1A1A" strokeWidth="1.2" />
      {HOUSES.map(([shape, cx, cy], i) => {
        const here = kundli.planets.filter((p) => p.house === i + 1);
        const { s, spots } = place(shape, here.length, hw, hh, w, h);
        return (
          <g key={i}>
            <text x={NUM[i][0] * hw} y={NUM[i][1] * hh} fontSize={tall ? 14 : 20} fill="#1A1A1A" textAnchor="middle" dominantBaseline="central">{((kundli.lagnaSign + i - 1) % 12) + 1}</text>
            {here.map((p, k) => {
              const star = `${t(STAR_EN[starIndex(p.nakshatra)], STAR_HI[starIndex(p.nakshatra)])} ${p.pada}`;
              const name = <>{p.retro && <tspan fill="#E00000">-</tspan>}{label(p)}</>;
              return (
                <g key={p.name} transform={`translate(${cx * hw + spots[k][0]} ${cy * hh + spots[k][1]}) scale(${s})`}>
                  {tall ? (
                    <g textAnchor="middle">
                      <text y="-5" fontSize="13" fontWeight="600" fill={PLANETS[p.name][1]}>{name}</text>
                      <text y="4.5" fontSize="8.5" fill="#1A1A1A">{dms(p.deg)}</text>
                      <text y="14" fontSize="8.5" fill="#1F2A8C">{star}</text>
                    </g>
                  ) : (
                    <>
                      <text x={w / 2 - 63} y="6" textAnchor="end" fontSize="18" fontWeight="600" fill={PLANETS[p.name][1]}>{name}</text>
                      <text x={w / 2 - 57} y="-2" fontSize="11" fill="#1A1A1A">{dms(p.deg)}</text>
                      <text x={w / 2 - 57} y="11" fontSize="11" fill="#1F2A8C">{star}</text>
                    </>
                  )}
                </g>
              );
            })}
          </g>
        );
      })}
    </svg>
  );
};

const LagnaChart = ({ kundli }: { kundli: Kundli }) => {
  const t = useT();
  return (
    <div>
      <p className="mb-2 text-center text-base font-bold text-foreground">{t("Lagna Kundli", "लग्न कुंडली")}</p>
      <Chart kundli={kundli} W={720} H={470} className="hidden w-full sm:block" />
      <Chart kundli={kundli} W={360} H={480} tall className="w-full sm:hidden" />
      <p className="mt-2 text-center text-xs text-muted-foreground">
        <span className="font-bold text-red-600">-</span> {t("retrograde planet. Numbers are the signs; beside each planet: degree, nakshatra and pada.", "वक्री ग्रह। अंक राशि बताते हैं; ग्रह के साथ: अंश, नक्षत्र और चरण।")}
      </p>
    </div>
  );
};

export default LagnaChart;
