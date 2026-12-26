import { useState } from "react";
import Navbar from "@/components/Navbar";
import Footer from "@/components/Footer";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { DatePicker } from "@/components/BirthInputs";
import { useT } from "@/hooks/useLang";
import { usePageMeta } from "@/hooks/usePageMeta";
import { CH, MEAN, chaldeanCheck } from "@/lib/chaldean";


const TONE = ["border-green-300 bg-green-50 text-green-900", "border-red-300 bg-red-50 text-red-900", "border-amber-300 bg-amber-50 text-amber-900"];

const ChaldeanNumerology = () => {
  const t = useT();
  usePageMeta("Chaldean Name Calculator | Astromate", "Check whether your name number suits your Bhagyank with Chaldean numerology.", "/chaldean-numerology");
  const [name, setName] = useState("");
  const [iso, setIso] = useState("");
  const [error, setError] = useState("");
  const [r, setR] = useState<ReturnType<typeof chaldeanCheck> | null>(null);

  const calculate = () => {
    if (!/[A-Za-z]/.test(name) || !iso) {
      setR(null);
      return setError(t("Enter your name (in English letters) and date of birth.", "Name (English letters) aur date of birth dono daalein."));
    }
    setError("");
    setR(chaldeanCheck(name, iso));
  };

  const pair = r && `Name Number ${r.nameNumber}, Bhagyank ${r.bhagyank} ka `;
  const fix = r && `🔧 Kya karein: Naam ki spelling mein thoda badlaav karein (jaise ek letter jodna ya spelling badalna), taaki naam ka total single digit mein ${r.friends.join(", ")} mein se koi ek aaye.`;
  const verdict = r && [
    { head: "✅ Aapka naam Bhagyank ke anukool hai", text: `${pair}Mitra (Friend) ank hai. Numerology ke anusaar ye shubh sanyog hai, isliye naam mein koi badlaav karne ki zaroorat nahi.` },
    { head: "⚠️ Naam mein sudhaar ki zaroorat hai", text: `${pair}Shatru (Enemy) ank hai. Numerology ke anusaar ye sanyog aapke Bhagyank ki shakti ko kam karta hai, isliye naam ko sudhaarna behtar rahega.` },
    { head: "ℹ️ Naam se poora fayda nahi mil raha", text: `${pair}Sam (Neutral) ank hai, yaani ye na madad karta hai na rukawat. Is naam total se aapko koi khaas fayda nahi mil raha, isliye ise change karein.` },
  ][r.match];

  return (
    <div className="min-h-screen bg-background">
      <Navbar />
      <main className="py-10 px-4">
        <div className="max-w-[640px] mx-auto">
          <div className="gradient-primary rounded-[20px] px-6 py-9 text-center shadow-lg">
            <h1 className="text-2xl font-bold text-primary-foreground m-0">Chaldean Name Calculator</h1>
            <p className="text-sm text-primary-foreground/80 mt-1">{t("Name aur date of birth daalein", "कैल्डियन नाम कैलकुलेटर")}</p>
          </div>

          <div className="bg-card rounded-[20px] mt-5 px-6 py-8 shadow-md border border-border">
            <label htmlFor="chaldean-name" className="block text-[0.95rem] font-semibold text-primary mb-2.5">{t("Full name", "पूरा नाम")}</label>
            <Input id="chaldean-name" value={name} autoComplete="name" placeholder={t("e.g. Rahul Sharma", "जैसे Rahul Sharma")}
              onChange={(e) => { setName(e.target.value); setR(null); }} onKeyDown={(e) => e.key === "Enter" && calculate()} className="h-12 rounded-xl text-base" />

            <p className="text-[0.95rem] font-semibold text-primary mt-5 mb-2.5">{t("Date of birth", "जन्म तिथि")}</p>
            <DatePicker value={iso} onChange={(v) => { setIso(v); setR(null); }} label={t("Choose date", "तिथि चुनें")}
              className="h-12 rounded-xl border-0 bg-primary/80 px-4 text-lg font-semibold text-primary-foreground" />
            {error && <p role="alert" className="text-destructive text-[13px] mt-2.5">{error}</p>}

            <Button onClick={calculate} className="w-full mt-6 py-6 text-base font-semibold gradient-primary text-primary-foreground hover:opacity-90">
              {t("Calculate", "गणना करें")}
            </Button>

            {r && verdict && (
              <div className="mt-6 space-y-4">
                <p className="font-bold text-lg">⭐ Complete Analysis of Your Numbers</p>
                <div className="grid grid-cols-2 gap-3">
                  {[["Name Number", r.nameNumber], ["Bhagyank (Destiny No.)", r.bhagyank]].map(([label, n]) => (
                    <div key={label} className="gradient-primary rounded-xl p-4 text-center">
                      <p className="text-primary-foreground/85 text-[13px] m-0">{label}</p>
                      <p className="text-primary-foreground text-4xl font-bold mt-1">{n}</p>
                    </div>
                  ))}
                </div>
                <div className="bg-secondary/40 rounded-xl px-4 py-3 text-sm leading-relaxed break-words">
                  <p>✏️ Name total: {r.letters.map((c) => `${c} (${CH[c]})`).join(" + ")} = <b>{r.nameTotal}</b> (single digit: <b>{r.nameNumber}</b>)</p>
                  <p className="mt-2">📅 Date of birth total: {r.digits.join(" + ")} = <b>{r.dobTotal}</b> (single digit: <b>{r.bhagyank}</b>)</p>
                </div>
                <p className="font-bold">💡 Suggestions for Bhagyank {r.bhagyank}</p>
                <div className={`border rounded-xl px-4 py-3 text-sm leading-relaxed ${TONE[r.match]}`}>
                  <p className="font-bold mb-1">{verdict.head}</p>
                  <p>{verdict.text}</p>
                  {r.match > 0 && <p className="mt-2">{fix}</p>}
                </div>
                {r.match > 0 && (
                  <div className="text-sm">
                    <p className="mb-2">Bhagyank {r.bhagyank} ke Mitra (friendly) ank:</p>
                    <div className="flex flex-wrap gap-2">
                      {r.friends.map((n) => <span key={n} className="w-9 h-9 rounded-full bg-green-100 text-green-900 font-bold flex items-center justify-center">{n}</span>)}
                    </div>
                  </div>
                )}
                <p className="text-sm text-muted-foreground"><b>Bhagyank {r.bhagyank}:</b> {MEAN[r.bhagyank]}</p>
              </div>
            )}
          </div>
        </div>
      </main>
      <Footer />
    </div>
  );
};

export default ChaldeanNumerology;
