import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import Navbar from "@/components/Navbar";
import Footer from "@/components/Footer";
import { CitySelect, DatePicker } from "@/components/BirthInputs";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { useT } from "@/hooks/useLang";
import { NEW_DELHI, cityByLabel } from "@/lib/cities";
import {
  HINDU_MASA_EN, HINDU_MASA_HI, KARANAS, NAKSHATRAS_EN, NAKSHATRAS_HI, PAKSHA_EN, PAKSHA_HI, RASHIS_EN, RASHIS_HI, TITHIS_EN, TITHIS_HI,
  VARS_EN, VARS_HI, YOGAS, festivals, fetchPanchang, istTime, moonPhase, todayIst, type PanchangDay,
} from "@/lib/panchang";

const VARS_SHORT = [["SUN","रवि"],["MON","सोम"],["TUE","मंगल"],["WED","बुध"],["THU","गुरु"],["FRI","शुक्र"],["SAT","शनि"]];
const MONTHS_EN = ["January","February","March","April","May","June","July","August","September","October","November","December"];
const MONTHS_HI = ["जनवरी","फ़रवरी","मार्च","अप्रैल","मई","जून","जुलाई","अगस्त","सितंबर","अक्टूबर","नवंबर","दिसंबर"];
const iso = (y: number, m: number, d: number) => `${y}-${String(m + 1).padStart(2, "0")}-${String(d).padStart(2, "0")}`;
const selectBox = "h-8 w-auto gap-1 border-0 bg-[#DB0007] px-2 text-[13px] text-white";

const Panchang = () => {
  const t = useT();
  const todayKey = todayIst();
  const [tY, tM] = todayKey.split("-").map(Number);
  const [curY, setCurY] = useState(tY);
  const [curM, setCurM] = useState(tM - 1);
  const [selKey, setSelKey] = useState<string | null>(todayKey);
  const [city, setCity] = useState(NEW_DELHI.label);
  const at = cityByLabel(city) ?? NEW_DELHI;

  const go = (by: number) => {
    const d = new Date(curY, curM + by, 1);
    if (d.getFullYear() < 2020 || d.getFullYear() > 2099) return;
    setCurY(d.getFullYear()); setCurM(d.getMonth());
  };
  const goDate = (key: string) => {
    const [y, m] = key.split("-").map(Number);
    setCurY(y); setCurM(m - 1); setSelKey(key);
  };

  const firstDay = new Date(curY, curM, 1).getDay();
  const dim = new Date(curY, curM + 1, 0).getDate();
  // The day before the 1st comes along too: festivals() needs it
  const { data, isError, refetch } = useQuery({
    queryKey: ["panchang", curY, curM, at.label],
    queryFn: () => fetchPanchang(iso(new Date(curY, curM, 0).getFullYear(), new Date(curY, curM, 0).getMonth(), new Date(curY, curM, 0).getDate()), at, dim + 1),
    staleTime: Infinity,
  });
  const day = (d: number): PanchangDay | undefined => data?.[d];
  const fests = (d: number) => (data ? festivals(data[d], data[d - 1]) : []);

  const inMonth = !!selKey?.startsWith(iso(curY, curM, 1).slice(0, 8));
  const hd = inMonth ? +selKey!.slice(8) : 1;
  const hp = day(hd), p1 = day(1), p28 = day(28);
  const selDetail = inMonth ? hp : undefined;
  const months = t(MONTHS_EN[curM], MONTHS_HI[curM]);
  const masa = (p: PanchangDay) => t(HINDU_MASA_EN[p.masa], HINDU_MASA_HI[p.masa]);
  const tithi = (p: PanchangDay) => t(TITHIS_EN[p.tithi.index], TITHIS_HI[p.tithi.index]);
  const rashi = (p: PanchangDay) => { const i = Math.floor(p.moonLon / 30); return t(RASHIS_EN[i], RASHIS_HI[i]); };
  const nakshatra = (p: PanchangDay) => t(NAKSHATRAS_EN[p.nakshatra.index], NAKSHATRAS_HI[p.nakshatra.index]);
  const weekday = (p: PanchangDay) => t(VARS_EN[p.weekday], VARS_HI[p.weekday]);
  /** " (till 22:10)" with the date when it ends on a later day. */
  const till = (p: PanchangDay, ends: string) => {
    const d = new Date(Date.parse(ends) + 5.5 * 3600e3).toISOString().slice(0, 10);
    const when = istTime(ends) + (d === p.date ? "" : `, ${+d.slice(8)} ${t(MONTHS_EN[+d.slice(5, 7) - 1].slice(0, 3), MONTHS_HI[+d.slice(5, 7) - 1])}`);
    return t(`till ${when}`, `${when} तक`);
  };

  // build week rows
  const rows = useMemo(() => {
    const cells: (number | null)[] = [];
    for (let i = 0; i < firstDay; i++) cells.push(null);
    for (let d = 1; d <= dim; d++) cells.push(d);
    while (cells.length % 7 !== 0) cells.push(null);
    const out: (number | null)[][] = [];
    for (let i = 0; i < cells.length; i += 7) out.push(cells.slice(i, i + 7));
    return out;
  }, [firstDay, dim]);

  return (
    <div className="min-h-screen bg-background">
      <Navbar />
      <main className="panchang-app" style={{ background: "#FFF6E0", fontSize: 12, color: "#DB0007" }}>
        {/* TOP NAV */}
        <div style={{ background: "#DB0007", color: "#fff", display: "flex", alignItems: "center", justifyContent: "space-between", padding: "6px 12px" }}>
          <button onClick={() => go(-1)} aria-label={t("Previous month", "पिछला महीना")} style={{ fontSize: 20, padding: "0 10px" }}>‹</button>
          <div style={{ textAlign: "center", lineHeight: 1.3 }}>
            <div style={{ fontSize: 18, fontWeight: 700 }}>{months} {curY}</div>
            <div style={{ fontSize: 12, opacity: 0.85 }}>{p1 && p28 ? `${masa(p1)}${p1.masa === p28.masa ? "" : ` – ${masa(p28)}`} ${p1.samvat}` : "…"}</div>
          </div>
          <button onClick={() => go(1)} aria-label={t("Next month", "अगला महीना")} style={{ fontSize: 20, padding: "0 10px" }}>›</button>
        </div>

        {/* SELECTORS */}
        <div style={{ display: "flex", gap: 8, alignItems: "center", background: "#c8a040", padding: "4px 10px", flexWrap: "wrap" }}>
          <label style={{ fontSize: 12, color: "#DB0007", fontWeight: 600 }}>{t("Year:", "वर्ष:")}</label>
          <Select value={String(curY)} onValueChange={(v) => setCurY(+v)}>
            <SelectTrigger className={selectBox} aria-label={t("Year", "वर्ष")}><SelectValue /></SelectTrigger>
            <SelectContent className="max-h-64">{Array.from({ length: 80 }, (_, i) => 2020 + i).map((y) => <SelectItem key={y} value={String(y)}>{y}</SelectItem>)}</SelectContent>
          </Select>
          <label style={{ fontSize: 12, color: "#DB0007", fontWeight: 600 }}>{t("Month:", "माह:")}</label>
          <Select value={String(curM)} onValueChange={(v) => setCurM(+v)}>
            <SelectTrigger className={selectBox} aria-label={t("Month", "माह")}><SelectValue /></SelectTrigger>
            <SelectContent className="max-h-64">{MONTHS_EN.map((m, i) => <SelectItem key={m} value={String(i)}>{t(m, MONTHS_HI[i])}</SelectItem>)}</SelectContent>
          </Select>
          <button onClick={() => goDate(todayIst())} style={ctrlBtn}>{t("Today", "आज")}</button>
        </div>

        {/* CONTROLS */}
        <div style={{ background: "#c8a040", padding: "6px 10px", display: "flex", gap: 8, flexWrap: "wrap", alignItems: "center" }}>
          <div style={{ width: 220 }}>
            <CitySelect value={city} onChange={setCity} label={t("City", "शहर")} className="h-9 bg-white text-[13px] text-[#333]" />
          </div>
          <div style={{ width: 170 }}>
            <DatePicker value={inMonth ? selKey! : ""} onChange={goDate} label={t("Go to date", "तिथि चुनें")} minYear={2020} maxYear={2099} className="h-9 bg-white text-[13px] text-[#333]" />
          </div>
        </div>

        {isError && (
          <div role="alert" style={{ padding: "10px 12px", fontSize: 13 }}>
            {t("Couldn't load the panchang.", "पंचांग लोड नहीं हो सका।")} <button onClick={() => refetch()} style={ctrlBtn}>{t("Try again", "फिर कोशिश करें")}</button>
          </div>
        )}

        {/* PANCHANG HEADER */}
        <div style={{ background: "#8b6914", color: "#fff", padding: "8px 12px", display: "flex", justifyContent: "space-between", alignItems: "flex-start", flexWrap: "wrap", gap: 8 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
            <div style={{ fontSize: 32 }}>{hp ? moonPhase(hp.tithi.index) : "🌑"}</div>
            <div>
              <div style={{ fontSize: 16, fontWeight: 700, color: "#ffe080" }}>{hp ? masa(hp) : "…"}</div>
              <div style={{ fontSize: 12, color: "#ffe0a0" }}>{hp && `${t(PAKSHA_EN[hp.paksha], PAKSHA_HI[hp.paksha])}, ${tithi(hp)}`}</div>
              <div style={{ fontSize: 11, color: "#ffd080" }}>{hp && `${hp.samvat} ${t("Vikram Samvat", "विक्रम संवत")}`}</div>
              <div style={{ fontSize: 11, color: "#ffd080" }}>{city}</div>
            </div>
          </div>
          <div style={{ textAlign: "right" }}>
            <div style={{ fontSize: 22, fontWeight: 700, color: "#ffe080" }}>{hd}</div>
            <div style={{ fontSize: 14, color: "#ffe0a0" }}>{months} {curY}</div>
            <div style={{ fontSize: 12, color: "#ffd080" }}>{hp && weekday(hp)}</div>
          </div>
        </div>

        {/* CALENDAR TABLE */}
        <div style={{ overflowX: "auto" }}>
          <table style={{ width: "100%", borderCollapse: "collapse", minWidth: 700 }}>
            <thead>
              <tr>
                {VARS_SHORT.map(([en, hi], i) => (
                  <th key={en} style={{ background: "#DB0007", color: "#fff", textAlign: "center", padding: "5px 3px", fontWeight: 600, border: "1px solid #252270", width: "14.28%" }}>
                    <span style={{ fontSize: 10, opacity: 0.8 }}>{en}</span><br /><span style={{ fontSize: 13 }}>{t(VARS_EN[i], hi)}</span>
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {rows.map((week, ri) => (
                <tr key={ri}>
                  {week.map((d, ci) => {
                    if (!d) return <td key={ci} style={{ border: "1px solid #c8a040", background: "#F7EBD0", width: "14.28%" }} />;
                    const p = day(d), f = fests(d);
                    const key = iso(curY, curM, d);
                    const isToday = key === todayKey, isSel = selKey === key;
                    const tdStyle: React.CSSProperties = {
                      border: isToday ? "2px solid #DB0007" : isSel ? "2px solid #DB0007" : "1px solid #c8a040",
                      verticalAlign: "top", padding: 0, width: "14.28%",
                      background: isSel ? "#FFF6E0" : isToday ? "#FFFDF7" : "#FFFBF0",
                    };
                    return (
                      <td key={ci} style={tdStyle}>
                        <div style={{ padding: "3px 4px", minHeight: 100 }} onClick={() => setSelKey(key)}>
                          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", marginBottom: 2 }}>
                            <span style={{ fontSize: 18, fontWeight: 700, color: "#DB0007", cursor: "pointer", lineHeight: 1 }}>{d}</span>
                            <span style={{ fontSize: 11, color: "#666", fontWeight: 600, lineHeight: 1, marginTop: 3 }}>{p && (p.tithi.index % 15) + 1}</span>
                          </div>
                          {p && <>
                            <div style={{ display: "flex", justifyContent: "space-between", fontSize: 9, color: "#DB0007", marginBottom: 2 }}>
                              <span>☀ {istTime(p.sunrise)}</span><span>{istTime(p.sunset)} ☀</span>
                            </div>
                            <div style={{ fontSize: 9, color: "#DB0007", fontWeight: 600, marginBottom: 1 }}>{t(PAKSHA_EN[p.paksha].split(" ")[0], PAKSHA_HI[p.paksha].split(" ")[0])} {tithi(p)}</div>
                            {f.length > 0 && (
                              <div style={{ fontSize: 9, color: "#DB0007", fontWeight: 700, marginBottom: 1, lineHeight: 1.3 }}>
                                {f.slice(0, 2).map((x) => <div key={x}>{x}</div>)}
                              </div>
                            )}
                            <div style={{ fontSize: 9, color: "#444", marginTop: 1 }}>{moonPhase(p.tithi.index)} {rashi(p)}</div>
                            <div style={{ fontSize: 9, color: "#555", marginTop: 1 }}>☆ {nakshatra(p)} {till(p, p.nakshatra.ends)}</div>
                          </>}
                        </div>
                      </td>
                    );
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        {/* DETAIL PANEL */}
        {selDetail && (
          <div style={{ background: "#FFFBF0", borderTop: "3px solid #DB0007" }}>
            <div style={{ background: "#DB0007", color: "#fff", padding: "8px 12px", fontSize: 14, fontWeight: 700, display: "flex", justifyContent: "space-between", alignItems: "center" }}>
              <span>{hd} {months} {curY} — {weekday(selDetail)} — {t("Detailed Panchang", "विस्तृत पंचांग")}</span>
              <button onClick={() => setSelKey(null)} aria-label={t("Close", "बंद करें")} style={{ fontSize: 18, padding: "0 4px" }}>✕</button>
            </div>
            <div style={{ padding: "10px 12px" }}>
              <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill,minmax(150px,1fr))", gap: 8, marginBottom: 10 }}>
                {([
                  [t("Day (Vaar)", "वार"), weekday(selDetail)],
                  [t("Tithi", "तिथि"), `${t(PAKSHA_EN[selDetail.paksha], PAKSHA_HI[selDetail.paksha])} ${tithi(selDetail)}, ${till(selDetail, selDetail.tithi.ends)}`],
                  [t("Nakshatra", "नक्षत्र"), `${nakshatra(selDetail)}, ${till(selDetail, selDetail.nakshatra.ends)}`],
                  [t("Moon Sign (Rashi)", "राशि"), `${rashi(selDetail)} ${Math.floor(selDetail.moonLon % 30)}°`],
                  [t("Yoga", "योग"), `${YOGAS[selDetail.yoga.index]}, ${till(selDetail, selDetail.yoga.ends)}`],
                  [t("Karana", "करण"), `${KARANAS[selDetail.karana.index]}, ${till(selDetail, selDetail.karana.ends)}`],
                  [t("Hindu Month", "हिंदी मास"), masa(selDetail)],
                  [t("Vikram Samvat", "विक्रम संवत"), `${selDetail.samvat}`],
                  [t("Sunrise", "सूर्योदय"), istTime(selDetail.sunrise)],
                  [t("Sunset", "सूर्यास्त"), istTime(selDetail.sunset)],
                  [t("Moon Age", "चंद्र आयु"), t(`${selDetail.moonAge} days`, `${selDetail.moonAge} दिन`)],
                  [t("Moon Phase", "चंद्र चिह्न"), moonPhase(selDetail.tithi.index)],
                ] as [string, string][]).map(([l, v]) => (
                  <div key={l} style={{ background: "#DB0007", color: "#fff", borderRadius: 6, padding: "8px 10px" }}>
                    <div style={{ fontSize: 10, opacity: 0.8, marginBottom: 3, textTransform: "uppercase" }}>{l}</div>
                    <div style={{ fontSize: 13, fontWeight: 600, color: "#ffe080" }}>{v}</div>
                  </div>
                ))}
              </div>
              <div style={{ marginTop: 8 }}>
                {fests(hd).length > 0 ? (
                  <>
                    <div style={{ fontSize: 13, fontWeight: 700, color: "#DB0007", marginBottom: 5 }}>🎉 {t("Festivals / Special Days", "त्यौहार / विशेष दिन")}</div>
                    {fests(hd).map((f, i) => (
                      <div key={i} style={{ padding: "5px 8px", borderLeft: "3px solid #DB0007", marginBottom: 4, background: "#FFF6E0", fontSize: 12, color: "#DB0007" }}>{f}</div>
                    ))}
                  </>
                ) : (
                  <div style={{ fontSize: 12, color: "#888", fontStyle: "italic" }}>{t("No special festivals.", "कोई विशेष त्यौहार नहीं।")}</div>
                )}
              </div>
              <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 8, marginTop: 8 }}>
                {[[t("Rahu Kaal", "राहु काल"), `${selDetail.rahuKaal.from}–${selDetail.rahuKaal.to}`], [t("Abhijit Muhurat", "अभिजित मुहूर्त"), `${selDetail.abhijit.from}–${selDetail.abhijit.to}`]].map(([l, v]) => (
                  <div key={l} style={{ background: "#F2DDA6", borderRadius: 6, padding: "7px 10px" }}>
                    <div style={{ fontSize: 10, color: "#DB0007", marginBottom: 2, textTransform: "uppercase", fontWeight: 600 }}>{l}</div>
                    <div style={{ fontSize: 12, color: "#DB0007", fontWeight: 600 }}>{v}</div>
                  </div>
                ))}
              </div>
            </div>
          </div>
        )}
      </main>
      <Footer />
    </div>
  );
};

const ctrlBtn: React.CSSProperties = {
  background: "#DB0007", color: "#fff", border: "none", borderRadius: 4,
  padding: "5px 10px", cursor: "pointer", fontSize: 11, textAlign: "center",
  lineHeight: 1.3, minWidth: 60,
};

export default Panchang;
