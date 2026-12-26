import Navbar from "@/components/Navbar";
import Footer from "@/components/Footer";
import { Mail, MapPin, Phone, Building2 } from "lucide-react";
import { useAboutSections } from "@/hooks/useSupabaseData";
import { usePick, useT } from "@/hooks/useLang";
import { usePageMeta } from "@/hooks/usePageMeta";
import { ADDRESS, COMPANY, CONTACT_EMAIL, SUPPORT_EMAIL, SUPPORT_PHONE, SUPPORT_TEL } from "@/components/LegalPage";

/** /about-us: the sections come from admin (Content → About Us); the company details are the same ones the footer shows. */
const AboutUs = () => {
  const { data, loading } = useAboutSections();
  const t = useT();
  const pick = usePick();
  usePageMeta(t("About Us | Astromate", "हमारे बारे में | Astromate"), t("About Astromate: online Vedic astrology, poojas, mantra jaap and spiritual products.", "Astromate के बारे में: ऑनलाइन वैदिक ज्योतिष, पूजा, मंत्र जाप और आध्यात्मिक उत्पाद।"), "/about-us");

  return (
    <div className="min-h-screen bg-background">
      <Navbar />
      <main className="container mx-auto max-w-4xl px-4 py-8 lg:py-12">
        <div className="rounded-2xl gradient-primary p-6 text-primary-foreground sm:p-8">
          <h1 className="text-3xl font-bold lg:text-4xl">{t("About Astromate", "Astromate के बारे में")}</h1>
          <p className="mt-2 text-primary-foreground/85">{t("Vedic astrology, poojas and spiritual guidance in one place", "वैदिक ज्योतिष, पूजा और आध्यात्मिक मार्गदर्शन एक ही जगह")}</p>
        </div>

        {loading ? (
          <p className="mt-8 text-center text-muted-foreground">{t("Loading…", "लोड हो रहा है…")}</p>
        ) : (
          <div className="mt-8 space-y-4">
            {data.map((s) => (
              <section key={s.id} className="rounded-2xl border border-border bg-card p-5 sm:p-6">
                <h2 className="text-xl font-bold text-foreground">{pick(s, "title")}</h2>
                <p className="mt-2 whitespace-pre-line leading-relaxed text-muted-foreground">{pick(s, "body")}</p>
              </section>
            ))}
          </div>
        )}

        <section className="mt-8 rounded-2xl border border-border bg-secondary/50 p-5 sm:p-6">
          <h2 className="text-xl font-bold text-foreground">{t("Company details", "कंपनी विवरण")}</h2>
          <ul className="mt-4 space-y-3 text-sm text-muted-foreground">
            <li className="flex gap-3"><Building2 className="mt-0.5 h-4 w-4 shrink-0 text-primary" aria-hidden="true" /><span>{t("Astromate is run by", "Astromate का संचालन")} <strong className="text-foreground">{COMPANY}</strong>{t("", " करती है")}</span></li>
            <li className="flex gap-3"><MapPin className="mt-0.5 h-4 w-4 shrink-0 text-primary" aria-hidden="true" /><span>{ADDRESS}</span></li>
            <li className="flex gap-3"><Mail className="mt-0.5 h-4 w-4 shrink-0 text-primary" aria-hidden="true" />
              <span className="min-w-0 break-words"><a className="text-primary hover:underline" href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a> · <a className="text-primary hover:underline" href={`mailto:${CONTACT_EMAIL}`}>{CONTACT_EMAIL}</a></span></li>
            <li className="flex gap-3"><Phone className="mt-0.5 h-4 w-4 shrink-0 text-primary" aria-hidden="true" /><a className="text-primary hover:underline" href={SUPPORT_TEL}>{SUPPORT_PHONE}</a></li>
          </ul>
        </section>
      </main>
      <Footer />
    </div>
  );
};

export default AboutUs;
