import { useState, type ReactNode } from "react";
import { useNavigate } from "react-router-dom";
import { useQuery } from "@tanstack/react-query";
import { CitySelect, DatePicker, GenderSelect, TimePicker } from "@/components/BirthInputs";
import SectionHeading from "@/components/SectionHeading";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { useT } from "@/hooks/useLang";
import { isoToDmy, type BirthDetails } from "@/lib/birth";
import { NEW_DELHI } from "@/lib/cities";
import { cn } from "@/lib/utils";
import {
  HINDU_MASA_EN, HINDU_MASA_HI, NAKSHATRAS_EN, NAKSHATRAS_HI, PAKSHA_EN, PAKSHA_HI, TITHIS_EN, TITHIS_HI, VARS_EN, VARS_HI, fetchPanchang, todayIst,
} from "@/lib/panchang";

const ORANGE = "h-10 border-0 bg-orange-300/50 text-white placeholder:text-orange-100";
const RED = "h-10 border-0 bg-red-400/50 text-white placeholder:text-red-200";

/** One tool card. The button sits at the bottom, so the buttons of a row line up whatever is above them. */
const ToolCard = ({ title, subtitle, look, titleClass = "text-white", button, buttonClass, onGo, missing, children }: {
  title: string; subtitle: ReactNode; look: string; titleClass?: string; button: string; buttonClass: string;
  onGo: () => void; missing?: string[]; children: ReactNode;
}) => {
  const t = useT();
  const [tried, setTried] = useState(false);
  return (
    <div className={cn("flex flex-col overflow-hidden rounded-xl bg-gradient-to-b shadow-lg", look)}>
      <div className="px-5 py-4">
        <h3 className={cn("text-xl font-bold", titleClass)}>{title}</h3>
        <div className="text-sm text-white/80">{subtitle}</div>
      </div>
      <div className="flex flex-1 flex-col gap-3 px-5 pb-5">
        {children}
        <div className="mt-auto pt-2">
          {tried && !!missing?.length && (
            <p role="alert" className="mb-2 rounded-md bg-white/90 px-2 py-1.5 text-xs font-medium text-red-700">
              {t("Please fill in: ", "कृपया भरें: ")}{missing.join(", ")}
            </p>
          )}
          <Button className={cn("w-full font-bold", buttonClass)} onClick={() => (missing?.length ? setTried(true) : onGo())}>{button}</Button>
        </div>
      </div>
    </div>
  );
};

const ToolsSection = () => {
  const navigate = useNavigate();
  const t = useT();
  const today = todayIst();
  const { data: p, isError } = useQuery({
    queryKey: ["panchang-today", today],
    queryFn: async () => (await fetchPanchang(today, NEW_DELHI))[0],
    staleTime: Infinity,
  });
  const [kundli, setKundli] = useState<BirthDetails>({ name: "", gender: "", dob: "", tob: "", place: "" });
  const [loshu, setLoshu] = useState({ name: "", gender: "", dob: "" });
  const [mobile, setMobile] = useState({ name: "", dob: "", mobile: "" });
  const [luckyDob, setLuckyDob] = useState("");

  const L = { name: t("Name", "नाम"), dob: t("Date of Birth", "जन्म तिथि"), gender: t("Gender", "लिंग"), place: t("Birth Place", "जन्म स्थान") };
  const need = (...rules: [boolean, string][]) => rules.filter(([ok]) => !ok).map(([, label]) => label);
  const open = (path: string, q: Record<string, string>) => navigate(`${path}?${new URLSearchParams(q)}`);
  const weekday = new Date(`${today}T00:00:00Z`).getUTCDay();
  const go = t("CONTINUE", "आगे बढ़ें");
  const white = "bg-white hover:bg-gray-100";

  return (
    <section className="py-8 lg:py-10 bg-secondary/20" aria-labelledby="tools-section-title">
      <div className="container mx-auto px-4">
        <SectionHeading
          id="tools-section-title"
          text={t("Astrology &|Numerology", "ज्योतिष और|अंकज्योतिष")}
          subtitle={t("Kundli, Panchang, Lo Shu Grid, mobile number and lucky number — get instant reports from your birth details.", "कुंडली, पंचांग, लो शू ग्रिड, मोबाइल नंबर और लकी नंबर — अपनी जन्म जानकारी से तुरंत रिपोर्ट पाएँ।")}
        />
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 xl:grid-cols-5 gap-6">
          <ToolCard
            title={t("Kundli / Birth Chart", "कुंडली / जन्म पत्रिका")} subtitle={t("Enter Birth Details", "जन्म विवरण भरें")}
            look="from-orange-400 to-orange-500" button={go} buttonClass={`${white} text-orange-600`}
            missing={need([!!kundli.name.trim(), L.name], [!!kundli.dob, L.dob], [kundli.tob !== "partial", t("Birth Time (hour, minute, AM/PM)", "जन्म समय (घंटा, मिनट, AM/PM)")], [!!kundli.place, L.place], [!!kundli.gender, L.gender])}
            onGo={() => navigate("/free-kundli", { state: { birth: kundli } })}
          >
            <Input placeholder={L.name} aria-label={L.name} maxLength={60} value={kundli.name} onChange={(e) => setKundli({ ...kundli, name: e.target.value })} className={ORANGE} />
            <DatePicker label={L.dob} value={kundli.dob} onChange={(dob) => setKundli({ ...kundli, dob })} className={ORANGE} />
            <div className="space-y-1">
              <p className="text-sm text-orange-100">{t("Birth Time", "जन्म समय")}</p>
              <TimePicker value={kundli.tob} onChange={(tob) => setKundli({ ...kundli, tob })} className={ORANGE} />
            </div>
            <CitySelect label={L.place} value={kundli.place} onChange={(place) => setKundli({ ...kundli, place })} className={ORANGE} />
            <GenderSelect value={kundli.gender} onChange={(gender) => setKundli({ ...kundli, gender })} className={ORANGE} />
          </ToolCard>

          <ToolCard
            title={t("Panchang", "पंचांग")} titleClass="text-[#ffe080]" look="from-[#8b1a1a] to-[#6b1010]"
            subtitle={<>{isoToDmy(today)} · {t(VARS_EN[weekday], VARS_HI[weekday])}<br /><span className="text-xs text-amber-200/90">{t("New Delhi, India", "नई दिल्ली, भारत")}</span></>}
            button={t("View Panchang", "पंचांग देखें")} buttonClass="bg-[#c8a040] hover:bg-[#b8902f] text-[#4a1010]" onGo={() => navigate("/panchang")}
          >
            <dl className="space-y-2 rounded-lg bg-[#c8a040]/20 p-3 text-sm text-amber-50">
              {[
                [t("Day", "वार"), t(VARS_EN[weekday], VARS_HI[weekday])],
                [t("Month", "मास"), p && t(HINDU_MASA_EN[p.masa], HINDU_MASA_HI[p.masa])],
                [t("Tithi", "तिथि"), p && t(TITHIS_EN[p.tithi.index], TITHIS_HI[p.tithi.index])],
                [t("Paksha", "पक्ष"), p && t(PAKSHA_EN[p.paksha], PAKSHA_HI[p.paksha])],
                [t("Nakshatra", "नक्षत्र"), p && t(NAKSHATRAS_EN[p.nakshatra.index], NAKSHATRAS_HI[p.nakshatra.index])],
                [t("Samvat", "संवत्"), p?.samvat],
              ].map(([k, v]) => (
                <div key={k} className="flex justify-between gap-2"><dt className="text-amber-200">{k}</dt><dd className="text-right">{v ?? (isError ? "—" : "…")}</dd></div>
              ))}
            </dl>
          </ToolCard>

          <ToolCard
            title={t("Lo Shu Grid Calculator", "लो शू ग्रिड कैलकुलेटर")} subtitle={t("Enter your birth date", "अपनी जन्म तिथि चुनें")}
            look="from-red-500 to-red-600" button={go} buttonClass={`${white} text-red-600`}
            missing={need([!!loshu.name.trim(), L.name], [!!loshu.dob, L.dob], [!!loshu.gender, L.gender])}
            onGo={() => open("/loshu-grid", { name: loshu.name.trim(), dob: isoToDmy(loshu.dob), gender: loshu.gender })}
          >
            <Input placeholder={L.name} aria-label={L.name} maxLength={60} value={loshu.name} onChange={(e) => setLoshu({ ...loshu, name: e.target.value })} className={RED} />
            <DatePicker label={L.dob} value={loshu.dob} onChange={(dob) => setLoshu({ ...loshu, dob })} className={RED} />
            <GenderSelect value={loshu.gender} onChange={(gender) => setLoshu({ ...loshu, gender })} className={RED} />
          </ToolCard>

          <ToolCard
            title={t("Mobile Numerology Calculator", "मोबाइल न्यूमेरोलॉजी कैलकुलेटर")}
            subtitle={t("Detailed numerology reading for your number and birth date", "आपके नंबर और जन्म तिथि की विस्तृत न्यूमेरोलॉजी रीडिंग")}
            look="from-red-500 to-red-600" button={go} buttonClass={`${white} text-red-600`}
            missing={need([!!mobile.name.trim(), L.name], [!!mobile.dob, L.dob], [mobile.mobile.length === 10, t("10-digit Mobile Number", "10 अंकों का मोबाइल नंबर")])}
            onGo={() => open("/numerology", { name: mobile.name.trim(), dob: isoToDmy(mobile.dob), mobile: mobile.mobile })}
          >
            <Input placeholder={L.name} aria-label={L.name} maxLength={60} value={mobile.name} onChange={(e) => setMobile({ ...mobile, name: e.target.value })} className={RED} />
            <DatePicker label={L.dob} value={mobile.dob} onChange={(dob) => setMobile({ ...mobile, dob })} className={RED} />
            <Input
              placeholder={t("Mobile Number", "मोबाइल नंबर")} aria-label={t("Mobile Number", "मोबाइल नंबर")} type="tel" inputMode="numeric" value={mobile.mobile}
              onChange={(e) => setMobile({ ...mobile, mobile: e.target.value.replace(/\D/g, "").slice(0, 10) })} className={RED}
            />
          </ToolCard>

          <ToolCard
            title={t("Lucky number Calculator", "लकी नंबर कैलकुलेटर")} subtitle={t("Find your lucky number from your date of birth", "जन्म तिथि से अपना भाग्यशाली अंक जानें")}
            look="from-[#A30005] to-[#6a2fb5]" button={go} buttonClass={`${white} text-[#A30005]`}
            missing={need([!!luckyDob, L.dob])}
            onGo={() => open("/lucky-number", { dob: isoToDmy(luckyDob) })}
          >
            <DatePicker label={L.dob} value={luckyDob} onChange={setLuckyDob} className={RED} />
            <div className="rounded-lg bg-white/10 p-3 text-xs text-red-100 leading-relaxed">
              {t("Your lucky number — from the first digit of your birth date and the last digit of your birth year — with its meaning, lucky colour and lucky day.", "जन्म तिथि के पहले अंक और जन्म वर्ष के अंतिम अंक से बना आपका लकी नंबर, उसका अर्थ, शुभ रंग और शुभ दिन।")}
            </div>
          </ToolCard>
        </div>
      </div>
    </section>
  );
};

export default ToolsSection;
