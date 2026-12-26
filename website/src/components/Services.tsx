import SectionHeading from "@/components/SectionHeading";
import { Clock } from "lucide-react";
import { useNavigate } from "react-router-dom";
import { usePlans, type PlanService } from "@/hooks/useSupabaseData";
import { useBookingFlow } from "@/hooks/useBookingFlow";
import { usePick, useT } from "@/hooks/useLang";


const Services = () => {
  const navigate = useNavigate();
  const { startBooking } = useBookingFlow();
  const t = useT();
  const pick = usePick();
  const { data: services } = usePlans();

  const book = (service: PlanService) => {
    startBooking({
      serviceType: "consultation",
      serviceId: service.id,
      serviceName: pick(service, "name"),
      amount: Number(service.price),
      packageName: pick(service, "category"),
    });
  };


  if (!services.length) return null;

  return (
    <section id="services" className="py-8 lg:py-12 bg-[#FDF6E3]">
      <div className="container mx-auto px-4">
        <SectionHeading
          text={t("Pricing|Plans", "मूल्य|योजना")}
          subtitle={t("Choose the service that fits your needs", "अपनी आवश्यकताओं के अनुरूप सेवा चुनें")}
        />

        {/* Services Grid */}
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 xl:grid-cols-5 gap-5">
          {services.map((service) => (
            <div
              key={service.id}
              onClick={() => navigate(`/pricing/${service.id}`)}
              className="bg-[#FFFDF5] rounded-[14px] overflow-hidden border border-[hsl(40,50%,85%)] shadow-md hover:shadow-xl hover:-translate-y-1 transition-all duration-300 cursor-pointer flex flex-col"
            >
              {/* Image Header */}
              <div className="relative h-[150px] overflow-hidden bg-gradient-to-br from-red-500 to-red-600">
                {service.image_url && <img src={service.image_url} alt={pick(service, "name")} className="w-full h-full object-cover" />}
                <div className="absolute bottom-0 left-0 right-0 px-3 py-2 bg-gradient-to-t from-black/80 via-black/40 to-transparent z-10">
                  <p className="text-white text-[0.82rem] font-bold leading-tight">{pick(service, "name")}</p>
                  <span className="text-white/80 text-[0.62rem] block mt-0.5">{pick(service, "category")}</span>
                </div>
              </div>

              {/* Card Body */}
              <div className="p-3.5 flex-1 flex flex-col">
                <p className="text-[0.77rem] text-muted-foreground leading-relaxed line-clamp-2 flex-1">{pick(service, "description")}</p>
                <div className="flex items-center gap-3 text-[0.7rem] text-muted-foreground mt-2">
                  <span className="flex items-center gap-1">
                    <Clock className="h-3 w-3" />
                    {pick(service, "duration")}
                  </span>
                </div>
                <div className="flex items-center gap-2 mt-2 flex-wrap">
                  <span className="text-[#FF6B1A] font-bold text-[0.93rem] bg-orange-50 px-2.5 py-0.5 rounded-full border border-orange-200">
                    ₹{Number(service.price).toLocaleString("en-IN")}
                  </span>
                  {Number(service.original_price) > Number(service.price) && (
                    <span className="text-[0.7rem] text-muted-foreground line-through">₹{Number(service.original_price).toLocaleString("en-IN")}</span>
                  )}
                </div>
              </div>

              {/* Card Actions */}
              <div className="flex items-center gap-2.5 px-3.5 py-2.5 border-t border-[hsl(40,50%,90%)]">
                <button
                  onClick={(e) => { e.stopPropagation(); book(service); }}
                  className="flex-1 bg-cta text-cta-foreground py-2 rounded-lg text-[0.86rem] font-semibold hover:bg-cta-hover transition-colors"
                >
                  {t("Book now", "अभी बुक करें")}
                </button>
              </div>

            </div>
          ))}
        </div>
      </div>

    </section>
  );
};

export default Services;
