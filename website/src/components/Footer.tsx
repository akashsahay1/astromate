import { Mail, Phone, MapPin, Youtube, Instagram, Facebook } from "lucide-react";
import { Link } from "react-router-dom";
import { CONTACT_EMAIL, SUPPORT_EMAIL, SUPPORT_PHONE, SUPPORT_TEL } from "@/components/LegalPage";
import { useT } from "@/hooks/useLang";
import logoIconWhite from "@/assets/logo-icon-white.png";
import logoTextWhite from "@/assets/logo-text-white.png";

const quickLinks = [
  { name: "होम", nameEn: "Home", href: "/" },
  { name: "पूजा सेवाएं", nameEn: "Pooja Services", href: "/pooja-services" },
  { name: "मंत्र जाप", nameEn: "Mantra Jaap", href: "/ved-mantra" },
  { name: "उत्पाद", nameEn: "Products", href: "/shop" },
  { name: "राशिफल", nameEn: "Horoscope", href: "/horoscope" },
  { name: "हमारे बारे में", nameEn: "About Us", href: "/about-us" },
];

const serviceLinks = [
  { name: "कुंडली विश्लेषण", nameEn: "Kundli Analysis", href: "/free-kundli" },
  { name: "न्यूमेरोलॉजी", nameEn: "Numerology", href: "/numerology" },
  { name: "Lo Shu Grid Calculator", nameEn: "Lo Shu Grid Calculator", href: "/loshu-grid" },
  { name: "सेवाएं", nameEn: "Services", href: "/pricing" },
  { name: "वास्तु शास्त्र", nameEn: "Vastu Shastra", href: "/pricing/1fb18471-5420-462f-90c2-2928ad21d231" },
];

const legalLinks = [
  { name: "गोपनीयता नीति", nameEn: "Privacy Policy", href: "/privacy-policy" },
  { name: "नियम और शर्तें", nameEn: "Terms of Use", href: "/terms-of-service" },
  { name: "अस्वीकरण", nameEn: "Disclaimer", href: "/disclaimer" },
  { name: "ज्योतिषी शर्तें", nameEn: "Astrologer Terms", href: "/astrologer-terms" },
  { name: "रिफंड नीति", nameEn: "Refund & Cancellation", href: "/refund-policy" },
  { name: "शिपिंग नीति", nameEn: "Shipping & Delivery", href: "/shipping-policy" },
  { name: "कुकी नीति", nameEn: "Cookie Policy", href: "/cookie-policy" },
  { name: "संपर्क करें", nameEn: "Contact Us", href: "/contact" },
];

// X's own logo (lucide's Twitter icon is the old bird)
const XLogo = ({ className }: { className?: string }) => (
  <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true" className={className}>
    <path d="M18.244 2.25h3.308l-7.227 8.26 8.502 11.24H16.17l-5.214-6.817L4.99 21.75H1.68l7.73-8.835L1.254 2.25H8.08l4.713 6.231zm-1.161 17.52h1.833L7.084 4.126H5.117z" />
  </svg>
);

const socialLinks = [
  { name: "YouTube", icon: Youtube, href: "https://www.youtube.com/@astromatein" },
  { name: "Instagram", icon: Instagram, href: "https://www.instagram.com/astromatein/" },
  { name: "Facebook", icon: Facebook, href: "https://www.facebook.com/people/Astromate/61597059502879/" },
  { name: "X", icon: XLogo, href: "https://x.com/astromatein" },
];

const Footer = () => {
  const t = useT();
  return (
    <footer id="contact" className="bg-navy text-white">
      <div className="container mx-auto px-4 pb-6 pt-16">
        <div className="grid md:grid-cols-2 lg:grid-cols-4 gap-10">
          {/* Brand */}
          <div className="space-y-4">
            <div className="flex items-center gap-2">
              <img src={logoIconWhite} alt="Astromate Logo" className="h-10 w-10" />
              <img src={logoTextWhite} alt="Astromate" className="h-6" />
            </div>
            <p className="text-white/70 text-sm">
              {t(
                "India's most trusted astrology platform. Guide your life through Vedic astrology.",
                "भारत का सबसे भरोसेमंद ज्योतिष मंच। वैदिक ज्योतिष के माध्यम से आपके जीवन को दिशा दें।",
              )}
            </p>
            
            {/* Social Media Links */}
            <div className="flex gap-4 pt-2">
              {socialLinks.map((social) => (
                <a
                  key={social.name}
                  href={social.href}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="text-white/70 hover:text-rating transition-colors"
                  aria-label={social.name}
                >
                  <social.icon className="h-6 w-6" />
                </a>
              ))}
            </div>
          </div>

          {/* Quick Links */}
          <div>
            <h4 className="font-semibold text-lg mb-4 text-rating">{t("Quick Links", "त्वरित लिंक")}</h4>
            <ul className="space-y-2">
              {quickLinks.map((link) => (
                <li key={link.name}>
                  <Link 
                    to={link.href} 
                    className="text-white/70 hover:text-rating transition-colors text-sm"
                  >
                    {t(link.nameEn, link.name)}
                  </Link>
                </li>
              ))}
            </ul>
          </div>

          {/* Services */}
          <div>
            <h4 className="font-semibold text-lg mb-4 text-rating">{t("Services", "सेवाएं")}</h4>
            <ul className="space-y-2">
              {serviceLinks.map((link) => (
                <li key={link.name}>
                  <Link 
                    to={link.href} 
                    className="text-white/70 hover:text-rating transition-colors text-sm"
                  >
                    {t(link.nameEn, link.name)}
                  </Link>
                </li>
              ))}
            </ul>
          </div>

          {/* Contact */}
          <div>
            <h4 className="font-semibold text-lg mb-4 text-rating">{t("Contact Us", "संपर्क करें")}</h4>
            <ul className="space-y-3">
              <li className="flex items-start gap-2 text-white/70 text-sm">
                <Mail className="h-4 w-4 mt-0.5 flex-shrink-0" />
                <span className="space-y-1">
                  <a href={`mailto:${SUPPORT_EMAIL}`} className="block hover:underline">{SUPPORT_EMAIL}</a>
                  <a href={`mailto:${CONTACT_EMAIL}`} className="block hover:underline">{CONTACT_EMAIL}</a>
                </span>
              </li>
              <li className="flex items-start gap-2 text-white/70 text-sm">
                <Phone className="h-4 w-4 mt-0.5 flex-shrink-0" />
                <a href={SUPPORT_TEL} className="font-semibold text-rating hover:underline">{SUPPORT_PHONE}</a>
              </li>
              <li className="flex items-start gap-2 text-white/70 text-sm">
                <MapPin className="h-4 w-4 mt-0.5 flex-shrink-0" />
                <span>
                  Near- DAV Nageswar Public School,<br />
                  Tetri, Chandaghasi,<br />
                  Ranchi-834010, Jharkhand
                </span>
              </li>
            </ul>
          </div>
        </div>

        {/* Policy links */}
        <nav aria-label={t("Policies", "नीतियां")} className="mt-12 flex flex-wrap justify-center gap-x-8 gap-y-3 border-t border-white/10 pt-6">
          {legalLinks.map((link) => (
            <Link key={link.name} to={link.href} className="text-sm text-white/60 transition-colors hover:text-rating">
              {t(link.nameEn, link.name)}
            </Link>
          ))}
        </nav>
      </div>

      {/* Copyright */}
      <div className="border-t border-white/10 bg-black/30">
        <p className="container mx-auto px-4 py-5 text-center text-sm text-white/60">
          © {new Date().getFullYear()} Astromate. {t("Powered by", "संचालक:")} NAAMRE SERVICES (OPC) PRIVATE LIMITED. {t("All rights reserved.", "सर्वाधिकार सुरक्षित।")}
        </p>
      </div>
    </footer>
  );
};

export default Footer;
