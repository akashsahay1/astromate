import { useCallback, useEffect, useState } from "react";
import { useLocation } from "react-router-dom";
import { CitySelect, DatePicker, GenderSelect, TimePicker } from "@/components/BirthInputs";
import Navbar from "@/components/Navbar";
import Footer from "@/components/Footer";
import KundliMilan from "@/components/KundliMilan";
import KundliResult from "@/components/KundliResult";
import { useT } from "@/hooks/useLang";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import type { BirthDetails } from "@/lib/birth";
import { cityByLabel } from "@/lib/cities";
import { fetchKundli, type Kundli } from "@/lib/panchang";

const EMPTY: BirthDetails = { name: "", gender: "", dob: "", tob: "", place: "" };
const complete = (f: BirthDetails) => !!(f.name.trim() && f.gender && f.dob && f.tob !== "partial" && cityByLabel(f.place));

const FreeKundli = () => {
  const tr = useT();
  const fromHome = useLocation().state as { birth?: BirthDetails } | null;
  const [tab, setTab] = useState<"kundli" | "milan">("kundli");
  const [form, setForm] = useState<BirthDetails>(fromHome?.birth ?? EMPTY);
  const set = (part: Partial<BirthDetails>) => setForm((f) => ({ ...f, ...part }));
  const [error, setError] = useState<"" | "missing" | "failed">("");
  const [loading, setLoading] = useState(false);
  const [done, setDone] = useState<{ kundli: Kundli; birth: BirthDetails } | null>(null);

  const make = useCallback(async (birth: BirthDetails) => {
    if (!complete(birth)) return setError("missing");
    setError("");
    setLoading(true);
    try {
      setDone({ kundli: await fetchKundli(birth.dob, birth.tob, cityByLabel(birth.place)!), birth });
    } catch {
      setError("failed");
    } finally {
      setLoading(false);
    }
  }, []);

  // Details already filled on the home page: make the kundli straight away
  const given = fromHome?.birth;
  useEffect(() => { if (given) void make(given); }, [given, make]);

  return (
    <div className="min-h-screen bg-background">
      <Navbar />
      
      <div className="container mx-auto px-4 py-12">
        <div className={tab === "milan" || done ? "max-w-4xl mx-auto" : "max-w-xl mx-auto"}>
          <h1 className="text-3xl font-bold text-center mb-6 text-foreground">
            {tr("Free Kundli", "फ्री कुंडली")}
          </h1>

          <div className="mx-auto mb-8 flex max-w-md gap-2 rounded-full border border-border bg-secondary/50 p-1">
            {[
              { id: "kundli" as const, label: tr("Kundli / Birth Chart", "कुंडली / जन्म पत्रिका") },
              { id: "milan" as const, label: tr("Match Kundli", "कुंडली मिलान") },
            ].map((t) => (
              <button
                key={t.id}
                type="button"
                onClick={() => setTab(t.id)}
                className={`flex-auto whitespace-nowrap rounded-full px-3 py-2 text-xs font-semibold transition-colors sm:flex-1 sm:px-4 sm:text-sm ${
                  tab === t.id ? "bg-primary text-primary-foreground shadow" : "text-muted-foreground hover:text-primary"
                }`}
              >
                {t.label}
              </button>
            ))}
          </div>

          {tab === "milan" ? (
            <KundliMilan />
          ) : done ? (
            <KundliResult kundli={done.kundli} birth={done.birth} onNew={() => { setDone(null); setForm(EMPTY); }} />
          ) : (
          <div className="bg-card rounded-lg shadow-lg p-6 border border-border">
            <form onSubmit={(e) => { e.preventDefault(); void make(form); }} className="space-y-5" noValidate>
              <div className="space-y-2">
                <Label htmlFor="name">{tr("Name", "नाम")}<span className="text-red-500">*</span></Label>
                <Input id="name" placeholder={tr("Full name", "पूरा नाम")} value={form.name} maxLength={60} onChange={(e) => set({ name: e.target.value })} />
              </div>
              <div className="space-y-2">
                <Label>{tr("Gender", "लिंग")}<span className="text-red-500">*</span></Label>
                <GenderSelect value={form.gender} onChange={(gender) => set({ gender })} other />
              </div>
              <div className="space-y-2">
                <Label>{tr("Date of birth", "जन्म तिथि")}<span className="text-red-500">*</span></Label>
                <DatePicker value={form.dob} onChange={(dob) => set({ dob })} label={tr("Choose date", "तिथि चुनें")} />
              </div>
              <div className="space-y-2">
                <Label>{tr("Birth time", "जन्म समय")}</Label>
                <TimePicker value={form.tob} onChange={(tob) => set({ tob })} />
                <p className="text-xs text-muted-foreground">{tr("Leave it empty if you don't know it. 12:00 noon will be used.", "पता न हो तो खाली छोड़ दें। दोपहर 12:00 बजे लिया जाएगा।")}</p>
              </div>
              <div className="space-y-2">
                <Label>{tr("Birth place", "जन्म स्थान")}<span className="text-red-500">*</span></Label>
                <CitySelect value={form.place} onChange={(place) => set({ place })} label={tr("Choose city", "शहर चुनें")} />
                <p className="text-xs text-muted-foreground">{tr("Village or small town? Choose the nearest city.", "गाँव या छोटा कस्बा? नज़दीकी शहर चुनें।")}</p>
              </div>

              {error && (
                <p role="alert" className="text-sm text-destructive">
                  {error === "missing"
                    ? tr("Please fill in all fields marked *. If you choose a birth time, choose the hour, minute and AM/PM.", "कृपया * वाले सभी फ़ील्ड भरें। जन्म समय चुनें तो घंटा, मिनट और AM/PM तीनों चुनें।")
                    : tr("Couldn't make the kundli. Check your internet and try again.", "कुंडली नहीं बन सकी। इंटरनेट जाँचें और फिर कोशिश करें।")}
                </p>
              )}
              <Button
                type="submit"
                disabled={loading}
                className="w-full bg-gradient-to-r from-orange-500 to-red-500 hover:from-orange-600 hover:to-red-600 text-white font-semibold py-6 text-lg rounded-lg"
              >
                {loading ? tr("Making your kundli…", "कुंडली बन रही है…") : tr("Generate the Kundli", "कुंडली बनाएं")}
              </Button>
            </form>
          </div>
          )}
        </div>
      </div>

      <Footer />
    </div>
  );
};

export default FreeKundli;
