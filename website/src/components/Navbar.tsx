import { useState } from "react";
import { Menu, X, User, LogOut, ChevronDown, ArrowRight, ShoppingCart } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Link, useNavigate } from "react-router-dom";
import { useAuth } from "@/hooks/useAuth";
import { homeFor } from "@/lib/auth";
import { useLang } from "@/hooks/useLang";
import logoIcon from "@/assets/logo-icon.png";
import logoText from "@/assets/logo-text.png";
import langIcon from "@/assets/lang-icon.png";
import loginIcon from "@/assets/login-icon.png";
import { categoryPath, useCartCount, useShopCategories } from "@/lib/cart";

type NavItem = {
  name: string;
  nameEn: string;
  href?: string;
  children?: { name: string; nameEn: string; href: string }[];
};

const fixedLinks: NavItem[] = [
  { name: "ज्योतिषी", nameEn: "Astrologers", href: "/astrologers" },
  {
    name: "सेवाएं",
    nameEn: "Services",
    children: [
      { name: "पूजा सेवाएं", nameEn: "Pooja Services", href: "/pooja-services" },
      { name: "वेद मंत्र जाप", nameEn: "Ved Mantra Jaap", href: "/ved-mantra" },
      { name: "मूल्य योजना", nameEn: "Pricing Plans", href: "/pricing" },
      { name: "ज्योतिष ज्ञान", nameEn: "About Astrology", href: "/about-astrology" },
    ],
  },
  {
    name: "राशिफल",
    nameEn: "Horoscope",
    children: [
      { name: "राशिफल", nameEn: "Horoscope", href: "/horoscope" },
      { name: "नक्षत्र", nameEn: "Nakshatra", href: "/nakshatra" },
      { name: "पंचांग", nameEn: "Panchang", href: "/panchang" },
    ],
  },
  { name: "फ्री कुंडली", nameEn: "Free Kundli", href: "/free-kundli" },
  {
    name: "अंक ज्योतिष",
    nameEn: "Numerology",
    children: [
      { name: "लव कैलकुलेटर", nameEn: "Love Calculator", href: "/love-calculator" },
      { name: "मोबाइल न्यूमेरोलॉजी", nameEn: "Mobile Numerology", href: "/numerology" },
      { name: "लो शू ग्रिड", nameEn: "Lo Shu Grid", href: "/loshu-grid" },
      { name: "लकी नंबर", nameEn: "Lucky Number", href: "/lucky-number" },
      { name: "कैल्डियन नाम कैलकुलेटर", nameEn: "Chaldean Name Calculator", href: "/chaldean-numerology" },
    ],
  },
  { name: "ब्लॉग", nameEn: "Blog", href: "/blog" },
  { name: "शॉप", nameEn: "Shop", href: "/shop" },
];


const Navbar = () => {
  const [isOpen, setIsOpen] = useState(false);
  const { lang: language, setLang: setLanguage } = useLang();
  const navigate = useNavigate();
  const { user, signOut } = useAuth();
  const cartCount = useCartCount();
  const { data: categories = [] } = useShopCategories();
  // Shop opens a list of every category (in columns when there are many)
  const navLinks = fixedLinks.map((link): NavItem => link.href !== "/shop" || !categories.length ? link : {
    ...link, href: undefined,
    children: [{ name: "सभी उत्पाद", nameEn: "All Products", href: "/shop" }, ...categories.map((c) => ({ name: c.name_hi || c.name, nameEn: c.name, href: categoryPath(c) }))],
  });
  const avatarUrl = user?.profile_image || "";
  const displayName = user?.full_name || user?.email_address || "";



  const AvatarBadge = ({ size = "h-7 w-7" }: { size?: string }) =>
    avatarUrl ? (
      <img src={avatarUrl} alt={language === "hi" ? "प्रोफाइल फोटो" : "Profile photo"} className={`${size} rounded-full object-cover border border-border`} />
    ) : (
      <span className={`${size} rounded-full bg-primary/10 flex items-center justify-center`}>
        <User className="h-4 w-4 text-primary" />
      </span>
    );


  const CartLink = () => (
    <Link
      to="/cart"
      onClick={() => setIsOpen(false)}
      title={language === "hi" ? "कार्ट" : "Cart"}
      aria-label={language === "hi" ? `कार्ट, ${cartCount} आइटम` : `Cart, ${cartCount} items`}
      className="relative flex items-center p-1.5 text-muted-foreground hover:text-foreground"
    >
      <ShoppingCart className="h-6 w-6" />
      {cartCount > 0 && (
        <span className="absolute -top-0.5 -right-1 min-w-[18px] h-[18px] px-1 rounded-full bg-cta text-cta-foreground text-[10px] font-bold flex items-center justify-center">
          {cartCount > 99 ? "99+" : cartCount}
        </span>
      )}
    </Link>
  );

  const toggleLanguage = () => {
    setLanguage(language === "hi" ? "en" : "hi");
  };

  const handleJoinAstrologer = () => {
    setIsOpen(false);
    navigate("/auth?role=astrologer");
  };


  const handleNavClick = (href: string) => {
    setIsOpen(false);
    if (href.startsWith("/#")) {
      if (window.location.pathname === "/") {
        const element = document.querySelector(href.replace("/", ""));
        if (element) element.scrollIntoView({ behavior: "smooth" });
      } else {
        navigate(href);
      }
    } else {
      navigate(href);
    }
  };

  const handleLogout = async () => {
    await signOut();
    navigate("/");
  };

  return (
    <nav className="sticky top-0 z-50 bg-card/95 backdrop-blur-md border-b border-border">
      <div className="container mx-auto px-4">
        <div className="flex items-center justify-between gap-4 h-16">
          <Link to="/" className="flex items-center gap-2 shrink-0">
            <img src={logoIcon} alt="Astromate Logo" className="h-10 xl:h-9 2xl:h-10 w-auto object-contain" />
            <img src={logoText} alt="Astromate" className="h-8 xl:h-7 2xl:h-8 hidden sm:block" />
          </Link>

          <div className="hidden xl:flex items-center gap-3 2xl:gap-5 whitespace-nowrap">
            {navLinks.map((link) =>
              link.children ? (
                <div key={link.name} className="relative group">
                  <button className="flex items-center gap-1 text-sm font-medium text-muted-foreground hover:text-primary transition-colors py-2">
                    {language === "hi" ? link.name : link.nameEn}
                    <ChevronDown className="h-3.5 w-3.5 transition-transform group-hover:rotate-180" />
                  </button>
                  <div className={`invisible opacity-0 group-hover:visible group-hover:opacity-100 group-focus-within:visible group-focus-within:opacity-100 transition-all absolute top-full z-50 rounded-xl border border-border bg-card p-2 shadow-lg ${link.children.length > 10 ? "right-0 grid max-h-[calc(100vh-5rem)] w-[600px] grid-cols-3 overflow-y-auto whitespace-normal" : "left-0 min-w-[220px]"}`}>
                    {link.children.map((child) => (
                      <Link
                        key={child.href}
                        to={child.href}
                        onClick={() => setIsOpen(false)}
                        className="block w-full rounded-lg px-3 py-2 text-left text-sm font-medium text-muted-foreground hover:bg-secondary hover:text-primary transition-colors"
                      >
                        {language === "hi" ? child.name : child.nameEn}
                      </Link>
                    ))}
                  </div>
                </div>
              ) : (
                <button
                  key={link.name}
                  onClick={() => handleNavClick(link.href!)}
                  className="text-sm font-medium text-muted-foreground hover:text-primary transition-colors"
                >
                  {language === "hi" ? link.name : link.nameEn}
                </button>
              )
            )}
          </div>


          <div className="hidden xl:flex items-center gap-3 2xl:gap-4 shrink-0 whitespace-nowrap">
            <button 
              onClick={toggleLanguage}
              title={language === "hi" ? "Switch to English" : "हिंदी में बदलें"}
              className="flex items-center gap-1.5 text-sm text-muted-foreground hover:text-foreground"
            >
              <img src={langIcon} alt="Language" className="h-7 w-7 rounded-full object-contain" />
              <span>{language === "hi" ? "English" : "हिंदी"}</span>
            </button>

            <CartLink />

            {user ? (
              <div className="flex items-center gap-2">
                <button
                  onClick={() => navigate(homeFor(user))}
                  title={language === "hi" ? "मेरा प्रोफाइल" : "My Profile"}
                  className="flex items-center gap-2 bg-secondary rounded-full pl-1 pr-3 py-1 hover:bg-secondary/70 transition-colors"
                >
                  <AvatarBadge />
                  <span className="text-sm font-medium text-foreground truncate max-w-[120px]">
                    {displayName}
                  </span>
                </button>

                <Button variant="destructive" size="icon" onClick={handleLogout} title="Logout">
                  <LogOut className="h-4 w-4" />
                </Button>
              </div>
            ) : (
              <button
                onClick={() => navigate("/auth")}
                title={language === "hi" ? "लॉगिन" : "Login"}
                className="flex items-center gap-1.5 text-sm font-medium text-muted-foreground hover:text-foreground"
              >
                <img src={loginIcon} alt="Login" className="h-7 w-7 rounded-full object-contain" />
                <span>{language === "hi" ? "लॉगिन" : "Login"}</span>
              </button>
            )}



            {!user && (
              <button
                onClick={handleJoinAstrologer}
                className="flex items-center gap-1.5 rounded-full bg-cta px-4 py-2 text-sm font-semibold text-cta-foreground hover:bg-cta-hover transition-colors"
              >
                {language === "hi" ? "ज्योतिषी बनें" : "Join as Astrologer"}
                <ArrowRight className="h-4 w-4" />
              </button>
            )}
          </div>


          <button className="xl:hidden p-2" aria-label="Menu" aria-expanded={isOpen} onClick={() => setIsOpen(!isOpen)}>
            {isOpen ? <X className="h-6 w-6" /> : <Menu className="h-6 w-6" />}
          </button>
        </div>

        {isOpen && (
          <div className="xl:hidden py-4 border-t border-border max-h-[calc(100vh-4rem)] overflow-y-auto">
            <div className="flex flex-col gap-3">
              {navLinks.map((link) =>
                link.children ? (
                  <div key={link.name} className="px-2">
                    <div className="py-1 text-sm font-bold text-foreground">
                      {language === "hi" ? link.name : link.nameEn}
                    </div>
                    <div className="flex flex-col gap-1 border-l border-border pl-3">
                      {link.children.map((child) => (
                        <Link
                          key={child.href}
                          to={child.href}
                          onClick={() => setIsOpen(false)}
                          className="text-sm font-medium text-muted-foreground hover:text-primary transition-colors py-1 text-left"
                        >
                          {language === "hi" ? child.name : child.nameEn}
                        </Link>
                      ))}
                    </div>
                  </div>
                ) : (
                  <button
                    key={link.name}
                    onClick={() => handleNavClick(link.href!)}
                    className="text-sm font-medium text-muted-foreground hover:text-primary transition-colors px-2 py-1 text-left"
                  >
                    {language === "hi" ? link.name : link.nameEn}
                  </button>
                )
              )}

              <div className="flex items-center justify-between gap-2 px-2 py-2">
                <button onClick={toggleLanguage} className="flex items-center gap-2 text-sm text-muted-foreground hover:text-foreground">
                  <img src={langIcon} alt="Language" className="h-7 w-7 rounded-full object-contain" />
                  {language === "hi" ? "English" : "हिंदी"}
                </button>
                <CartLink />
              </div>
              {user ? (
                <div className="flex items-center justify-between px-2 py-2">
                  <button onClick={() => { setIsOpen(false); navigate(homeFor(user)); }} className="flex items-center gap-2">
                    <AvatarBadge />
                    <span className="text-sm font-medium">{displayName}</span>
                  </button>

                  <Button variant="destructive" size="sm" onClick={handleLogout}>
                    <LogOut className="h-4 w-4 mr-1" /> Logout
                  </Button>
                </div>
              ) : (
                <button
                  onClick={() => { setIsOpen(false); navigate("/auth"); }}
                  className="mt-2 flex items-center gap-2 px-2 py-1 text-sm font-medium text-muted-foreground hover:text-foreground"
                >
                  <img src={loginIcon} alt="Login" className="h-7 w-7 rounded-full object-contain" />
                  {language === "hi" ? "लॉगिन / साइन अप" : "Login / Sign Up"}
                </button>

              )}
              {!user && (
                <button
                  onClick={handleJoinAstrologer}
                  className="mt-2 flex items-center justify-center gap-2 rounded-full bg-cta px-4 py-2.5 text-sm font-semibold text-cta-foreground hover:bg-cta-hover"
                >
                  {language === "hi" ? "ज्योतिषी बनें" : "Join as Astrologer"}
                  <ArrowRight className="h-4 w-4" />
                </button>
              )}
            </div>
          </div>
        )}
      </div>
    </nav>
  );
};

export default Navbar;
