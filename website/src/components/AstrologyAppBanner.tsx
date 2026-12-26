import SectionHeading from "@/components/SectionHeading";
import { specialtyLabels } from "@/data/astrologySpecialties";
import astrologerWoman from "@/assets/astrologer-woman.webp";
import { useT } from "@/hooks/useLang";
import { useLiveStats } from "@/hooks/useAstrologers";

const specialties = specialtyLabels;

const languages = [
  "हिन्दी",
  "English",
  "தமிழ்",
  "తెలుగు",
  "বাংলা",
  "मराठी",
  "ಕನ್ನಡ",
  "ਪੰਜਾਬੀ",
  "ગુજરાતી",
  "Malayalam",
  "Sindhi",
  "Bhojpuri",
  "Assamese",
  "Sanskrit",
  "Nepali",
];


const Marquee = ({
  items,
  reverse,
  sep,
  className,
}: {
  items: string[];
  reverse?: boolean;
  sep: string;
  className: string;
}) => {
  const doubled = [...items, ...items];
  return (
    <div
      className="relative z-[2] w-full overflow-hidden"
      style={{
        WebkitMaskImage:
          "linear-gradient(90deg, transparent 0, #000 8%, #000 92%, transparent 100%)",
        maskImage:
          "linear-gradient(90deg, transparent 0, #000 8%, #000 92%, transparent 100%)",
      }}
    >
      <div
        className={`flex w-max motion-reduce:animate-none ${reverse ? "animate-[marquee-right_60s_linear_infinite]" : "animate-[marquee-left_64s_linear_infinite]"}`}
      >
        {doubled.map((word, i) => (
          <span key={i} className={`flex items-center gap-3.5 whitespace-nowrap px-3.5 ${className}`}>
            {word}
            <span className="text-[hsl(var(--hero-gold-light))]">{sep}</span>
          </span>
        ))}
      </div>
    </div>
  );
};

const AstrologyAppBanner = () => {
  const t = useT();
  const live = useLiveStats();
  const stats = [
    ...(live.total ? [{ num: String(live.total), label: "प्रमाणित ज्योतिषी", labelEn: "Verified astrologers" }] : []),
    ...(live.rating ? [{ num: `${live.rating.toFixed(1)}★`, label: "रेटिंग", labelEn: "Rating" }] : []),
    { num: "15", label: "भाषाएँ", labelEn: "Languages" },
  ];
  return (
    <section id="app-download" className="container mx-auto px-4 py-8 lg:py-12">
      <style>{`
        @keyframes marquee-left { from { transform: translateX(0); } to { transform: translateX(-50%); } }
        @keyframes marquee-right { from { transform: translateX(-50%); } to { transform: translateX(0); } }
      `}</style>

      {/* Hero */}
      <div
        className="relative flex flex-wrap items-center justify-between gap-10 overflow-hidden rounded-3xl px-8 py-12 lg:px-14"
        style={{
          background:
            "radial-gradient(ellipse at 15% 20%, hsl(var(--primary) / 0.55) 0%, transparent 45%), radial-gradient(ellipse at 55% 75%, hsl(var(--hero-saffron) / 0.45) 0%, transparent 55%), radial-gradient(ellipse at 90% 40%, hsl(358 100% 8% / 0.9) 0%, transparent 60%), hsl(0 0% 9%)",
        }}
      >
        {/* Text */}
        <div className="relative z-[2] max-w-[480px]">
          <div className="mb-4 text-xs font-bold uppercase tracking-[2.5px] text-primary-foreground/60">
            Astromate for iOS &amp; Android
          </div>
          <SectionHeading onDark className="mb-4" text={t("India's|Astrology App", "भारत का|ज्योतिष ऐप")} />
          <p className="mb-7 max-w-[420px] text-sm leading-relaxed text-primary-foreground/70">
            {t(
              "Predictions 24/7: Kundli, horoscopes and live chat with astrologers! Your first chat for just ₹1, plus free Kundli and Muhurat alerts — all in one app!",
              "भविष्यवाणी 24/7: कुंडली, राशिफल और लाइव ज्योतिषियों से चैट! पहली चैट मात्र ₹1 में या फ्री कुंडली व मुहूर्त अलर्ट्स — सब कुछ एक ही ऐप पर!",
            )}
          </p>

          <div className="mb-8 flex flex-wrap gap-3.5">
            <a
              href="#"
              className="flex items-center gap-2.5 rounded-xl border border-primary-foreground/25 bg-[hsl(243_55%_6%)] px-4 py-2 text-primary-foreground transition-colors hover:border-[hsl(var(--hero-gold))]"
            >
              {/* Apple's own logo (the lucide outline is a generic apple) */}
              <svg viewBox="0 0 24 24" className="h-6 w-6" fill="currentColor" aria-hidden="true">
                <path d="M12.152 6.896c-.948 0-2.415-1.078-3.96-1.04-2.04.027-3.91 1.183-4.961 3.014-2.117 3.675-.546 9.103 1.519 12.09 1.013 1.454 2.208 3.09 3.792 3.039 1.52-.065 2.09-.987 3.935-.987 1.831 0 2.35.987 3.96.948 1.637-.026 2.676-1.48 3.676-2.948 1.156-1.688 1.636-3.325 1.662-3.415-.039-.013-3.182-1.221-3.22-4.857-.026-3.04 2.48-4.494 2.597-4.559-1.429-2.09-3.623-2.324-4.39-2.376-2-.156-3.675 1.09-4.61 1.09zM15.53 3.83c.843-1.012 1.4-2.427 1.245-3.83-1.207.052-2.662.805-3.532 1.818-.78.896-1.454 2.338-1.273 3.714 1.338.104 2.715-.688 3.559-1.701" />
              </svg>
              <span className="flex flex-col leading-tight">
                <span className="text-[9px] uppercase tracking-wide opacity-80">Download on the</span>
                <span className="text-[15px] font-bold">App Store</span>
              </span>
            </a>
            <a
              href="#"
              className="flex items-center gap-2.5 rounded-xl border border-primary-foreground/25 bg-[hsl(243_55%_6%)] px-4 py-2 text-primary-foreground transition-colors hover:border-[hsl(var(--hero-gold))]"
            >
              {/* Google Play logo in its own four colours */}
              <svg viewBox="0 0 24 24" className="h-6 w-6" aria-hidden="true">
                <path fill="#4285F4" d="M3.6 2.2c-.37.2-.6.6-.6 1.1v17.4c0 .5.23.9.6 1.1L13.2 12z" />
                <path fill="#34A853" d="M3.6 2.2 13.2 12l3.3-3.3L5.1 2.2c-.5-.3-1.08-.3-1.5 0z" />
                <path fill="#EA4335" d="M3.6 21.8c.42.3 1 .3 1.5 0l11.4-6.5-3.3-3.3z" />
                <path fill="#FBBC04" d="m16.5 8.7-3.3 3.3 3.3 3.3 3.8-2.15c.9-.52.9-1.78 0-2.3z" />
              </svg>
              <span className="flex flex-col leading-tight">
                <span className="text-[9px] uppercase tracking-wide opacity-80">Get it on</span>
                <span className="text-[15px] font-bold">Google Play</span>
              </span>
            </a>
          </div>

          <div className="flex flex-wrap gap-10">
            {stats.map((s) => (
              <div key={s.label}>
                <div className="mb-1 text-xl font-extrabold text-primary-foreground">{s.num}</div>
                <div className="text-xs text-primary-foreground/55">{t(s.labelEn, s.label)}</div>
              </div>
            ))}
          </div>
        </div>

        {/* Phone */}
        <div className="relative z-[2] hidden shrink-0 sm:block">
          <div className="relative rounded-[38px] border-[3px] border-[hsl(243_30%_20%)] bg-[hsl(243_40%_10%)] p-2.5 shadow-2xl">
            <div className="absolute left-1/2 top-4 z-10 h-2 w-16 -translate-x-1/2 rounded-md bg-[hsl(243_55%_6%)]" />
            <div
              className="relative flex h-[490px] w-[240px] flex-col items-center justify-end overflow-hidden rounded-[28px]"
              style={{
                background:
                  "radial-gradient(ellipse at 30% 20%, hsl(var(--hero-gold) / 0.35) 0%, transparent 50%), radial-gradient(circle, hsl(358 100% 14%) 0%, hsl(0 0% 6%) 80%)",
              }}
            >
              <div className="absolute left-[18px] right-[18px] top-9 z-[3] text-sm font-semibold leading-snug text-primary-foreground">
                {t("India's", "भारत का")}
                <br />
                {t("Astrology App", "ज्योतिष ऐप")}
              </div>
              <img
                src={astrologerWoman}
                alt={t("Expert astrologer", "विशेषज्ञ ज्योतिषी")}
                className="absolute inset-0 z-[1] h-full w-full object-cover"
              />
              <div className="pointer-events-none absolute inset-x-0 bottom-0 z-[3] h-24 bg-gradient-to-t from-[hsl(243_55%_6%)] to-transparent" />
            </div>
          </div>
        </div>
      </div>

      {/* Marquee banner */}
      <div
        className="relative mt-6 flex min-h-[230px] flex-col items-center justify-center overflow-hidden rounded-3xl px-5 py-8"
        style={{
          background:
            "radial-gradient(ellipse at 8% 30%, hsl(var(--primary) / 0.55) 0%, hsl(var(--primary) / 0.2) 30%, transparent 60%), radial-gradient(ellipse at 50% 60%, hsl(var(--hero-saffron) / 0.45) 0%, hsl(var(--hero-saffron) / 0.2) 40%, transparent 70%), hsl(0 0% 7%)",
        }}
      >
        <div className="relative z-[2] mb-6 text-center text-xs font-semibold uppercase tracking-[3px] text-primary-foreground/60">
          {t(
            `${languages.length} languages & ${specialties.length} specialities • India's app with 24/7 live chat!`,
            `${languages.length} भाषाएँ और ${specialties.length} विशेषज्ञताएँ • 24/7 लाइव चैट के साथ भारत का ऐप!`,
          )}
        </div>

        <Marquee
          items={specialties}
          sep="✦"
          className="text-xl font-bold text-primary-foreground lg:text-3xl"
        />
        <div className="h-6" />
        <Marquee
          items={languages}
          reverse
          sep="·"
          className="text-base font-medium text-primary-foreground/80 lg:text-xl"
        />
      </div>
    </section>
  );
};

export default AstrologyAppBanner;
