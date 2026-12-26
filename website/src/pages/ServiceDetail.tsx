import { GstNote } from "@/lib/gst";
import { SUPPORT_PHONE, SUPPORT_TEL } from "@/components/LegalPage";
import { useParams, useNavigate } from "react-router-dom";
import { ArrowLeft, Phone, MessageCircle, Clock } from "lucide-react";
import { usePlans } from "@/hooks/useSupabaseData";
import { useBookingFlow } from "@/hooks/useBookingFlow";
import { useAuth } from "@/hooks/useAuth";
import { usePick, useT } from "@/hooks/useLang";
import Navbar from "@/components/Navbar";
import Footer from "@/components/Footer";

const ServiceDetail = () => {
  const { slug } = useParams<{ slug: string }>();
  const navigate = useNavigate();
  const { user } = useAuth();
  const { startBooking } = useBookingFlow();
  const t = useT();
  const pick = usePick();

  const { data: plans, loading } = usePlans();
  const service = plans.find((p) => p.id === slug);

  if (loading) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#FDF6E3]">
        <div className="text-muted-foreground">{t("Loading...", "लोड हो रहा है...")}</div>
      </div>
    );
  }

  if (!service) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#FDF6E3]">
        <div className="text-center">
          <h2 className="text-2xl font-bold text-[#1A1A1A] mb-4">{t("Service not found", "सेवा नहीं मिली")}</h2>
          <button onClick={() => navigate("/pricing")} className="text-[#1A1A1A] underline">{t("Go back", "वापस जाएं")}</button>
        </div>
      </div>
    );
  }

  const handleBooking = () => {
    if (!user) { navigate("/auth"); return; }
    startBooking({
      serviceType: "consultation",
      serviceId: service.id,
      serviceName: pick(service, "name"),
      amount: Number(service.price),
      packageName: pick(service, "category"),
    });
  };

  return (
    <div className="min-h-screen bg-[#FDF6E3]">
      <Navbar />

      <div className="max-w-[1200px] mx-auto px-6">
        <button onClick={() => navigate(-1)} className="inline-flex items-center gap-1.5 text-[#1A1A1A] text-sm font-semibold py-3 hover:underline">
          <ArrowLeft className="h-4 w-4" /> {t("Go back", "वापस जाएं")}
        </button>
      </div>

      <div className="max-w-[1200px] mx-auto px-6 pb-12 grid grid-cols-1 lg:grid-cols-[1fr_340px] gap-8">
        {/* LEFT */}
        <div>
          <div className="relative rounded-2xl overflow-hidden h-[280px] lg:h-[340px] bg-gradient-to-br from-red-500 to-red-600 flex items-end">
            {service.image_url && <img src={service.image_url} alt={pick(service, "name")} className="absolute inset-0 w-full h-full object-cover" />}
            <div className="relative z-10 px-6 pb-6 pt-14 lg:px-7 lg:pb-7 bg-gradient-to-t from-black/90 via-black/70 to-transparent w-full">
              <h1 className="text-2xl lg:text-3xl font-bold text-[#FFD700] leading-tight drop-shadow-lg">{pick(service, "name")}</h1>
              <p className="text-white/90 text-sm mt-1.5">{pick(service, "category")}</p>
            </div>
          </div>

          <div className="mt-5 space-y-4">
            <div className="bg-white rounded-[14px] p-5 border border-[hsl(40,50%,90%)] shadow-sm">
              <h3 className="text-[1.05rem] font-bold text-[#1A1A1A] mb-3">{t("About this service", "इस सेवा के बारे में")}</h3>
              <p className="text-sm text-muted-foreground leading-relaxed whitespace-pre-line">{pick(service, "description")}</p>
            </div>

            <div className="bg-white rounded-[14px] p-5 border border-[hsl(40,50%,90%)] shadow-sm">
              <h3 className="text-[1.05rem] font-bold text-[#1A1A1A] mb-3">{t("Service details", "सेवा विवरण")}</h3>
              <div className="grid grid-cols-2 gap-3">
                <div className="bg-[#FFF8E7] rounded-[10px] p-3.5">
                  <p className="text-[0.75rem] text-muted-foreground">{t("Category", "श्रेणी")}</p>
                  <p className="font-bold text-sm text-[#2C1010]">{pick(service, "category")}</p>
                </div>
                <div className="bg-[#FFF8E7] rounded-[10px] p-3.5">
                  <p className="text-[0.75rem] text-muted-foreground">{t("Duration", "अवधि")}</p>
                  <p className="font-bold text-sm text-[#2C1010] flex items-center gap-1"><Clock className="h-3.5 w-3.5" /> {pick(service, "duration")}</p>
                </div>
              </div>
            </div>
          </div>
        </div>

        {/* RIGHT */}
        <div className="space-y-4">
          <div className="bg-white rounded-[14px] p-5 border border-[hsl(40,50%,85%)] shadow-md sticky top-5">
            <h3 className="text-lg font-bold text-[#2C1010] mb-3.5">{t("Book a consultation", "परामर्श बुक करें")}</h3>

            <div className="border-2 border-[#1A1A1A] bg-[#FFF5F5] rounded-xl p-4 mb-4">
              <span className="inline-block bg-orange-50 text-[#FF6B1A] text-[0.72rem] font-bold px-2 py-0.5 rounded-[10px] border border-orange-200 mb-1.5">
                Standard Package
              </span>
              <span className="float-right font-bold text-lg text-[#2C1010]">₹{Number(service.price).toLocaleString("en-IN")}</span>
              <span className="font-bold text-sm text-[#1A1A1A] block clear-both">{pick(service, "name")}</span>
              {Number(service.original_price) > Number(service.price) && (
                <span className="text-[0.78rem] text-muted-foreground mt-0.5 block line-through">₹{Number(service.original_price).toLocaleString("en-IN")}</span>
              )}
              <GstNote wallet />
            </div>

            <button
              onClick={handleBooking}
              className="w-full bg-cta text-cta-foreground py-3.5 rounded-[10px] text-[0.95rem] font-bold hover:bg-cta-hover transition-colors mt-2"
            >
              {user ? t("Book now", "अभी बुक करें") : t("Log in to book", "लॉगिन करके बुक करें")}
            </button>
          </div>

          <div className="bg-white rounded-[14px] p-4 border border-[hsl(40,50%,85%)] shadow-sm">
            <h4 className="text-[0.95rem] font-bold mb-2.5">{t("Need help?", "सहायता चाहिए?")}</h4>
            <div className="space-y-2">
              <div className="flex items-center gap-2.5 text-sm text-muted-foreground"><Phone className="h-4 w-4" /> <a href={SUPPORT_TEL} className="hover:text-primary">{SUPPORT_PHONE}</a></div>
              <div className="flex items-center gap-2.5 text-sm text-muted-foreground"><MessageCircle className="h-4 w-4" /> {t("Chat on WhatsApp", "WhatsApp पर चैट करें")}</div>
            </div>
          </div>
        </div>
      </div>

      <Footer />
    </div>
  );
};

export default ServiceDetail;
