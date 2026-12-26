import { useEffect, useState } from "react";
import { Link, Navigate, useNavigate, useSearchParams } from "react-router-dom";
import { Loader2 } from "lucide-react";
import Navbar from "@/components/Navbar";
import Footer from "@/components/Footer";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Checkbox } from "@/components/ui/checkbox";
import { InputOTP, InputOTPGroup, InputOTPSlot } from "@/components/ui/input-otp";
import { api, ApiError, type Tokens } from "@/lib/api";
import { useAuth } from "@/hooks/useAuth";
import { homeFor } from "@/lib/auth";
import { useT } from "@/hooks/useLang";

type Channel = "phone" | "email";
type VerifyResponse = { data: Partial<Tokens> & { needs_signup?: boolean } };

/**
 * Phone / Email code login and signup in one flow, for customers and astrologers (/auth, /auth?role=astrologer).
 * Same accounts as the app: POST auth/otp/send, then auth/otp/verify (new people add their name first).
 * Phones get the fixed code 000000 until SMS exists; emails get a real code.
 */
const Auth = () => {
  const t = useT();
  const navigate = useNavigate();
  const [params] = useSearchParams();
  const { user, loading, login } = useAuth();
  const role = params.get("role") === "astrologer" ? "astrologer" : "customer";
  const redirect = params.get("redirect");

  const [channel, setChannel] = useState<Channel>("phone");
  const [phone, setPhone] = useState("");
  const [email, setEmail] = useState("");
  const [step, setStep] = useState<"enter" | "code" | "name">("enter");
  const [code, setCode] = useState("");
  const [fixed, setFixed] = useState(false);
  const [name, setName] = useState("");
  const [agree, setAgree] = useState(false);
  const [wait, setWait] = useState(0);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    if (wait <= 0) return;
    const id = setTimeout(() => setWait(wait - 1), 1000);
    return () => clearTimeout(id);
  }, [wait]);

  if (!loading && user) return <Navigate to={redirect || homeFor(user)} replace />;

  const phone10 = phone.replace(/\D/g, "");
  const value = channel === "phone" ? `+91${phone10}` : email.trim().toLowerCase();
  const valueOk = channel === "phone" ? /^[6-9]\d{9}$/.test(phone10) : /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value);
  const shown = channel === "phone" ? `+91 ${phone10.slice(0, 5)} ${phone10.slice(5)}` : value;

  const message = (err: unknown) => {
    const c = err instanceof ApiError ? err.code : "";
    return c === "WRONG" ? t("That code is not right. Please check and try again.", "यह कोड सही नहीं है। कृपया जाँचकर फिर से डालें।")
      : c === "EXPIRED" ? t("This code has expired. Please ask for a new one.", "यह कोड समाप्त हो गया है। कृपया नया कोड मँगाएँ।")
      : c === "TOO_MANY" ? t("Too many wrong tries. Please ask for a new code.", "बहुत सारे गलत प्रयास। कृपया नया कोड मँगाएँ।")
      : c === "RATE_LIMITED" ? t("Too many codes requested. Please try again later.", "बहुत सारे कोड माँगे गए। कृपया बाद में प्रयास करें।")
      : c === "SEND_FAILED" ? t("Could not send the code. Please try again.", "कोड नहीं भेजा जा सका। कृपया पुनः प्रयास करें।")
      : c === "STAFF_ACCOUNT" ? t("Admin and manager accounts use the admin panel.", "एडमिन और मैनेजर खाते एडमिन पैनल का उपयोग करते हैं।")
      : err instanceof Error ? err.message : String(err);
  };

  const run = async (fn: () => Promise<void>) => {
    setBusy(true); setError("");
    try { await fn(); } catch (err) { setError(message(err)); } finally { setBusy(false); }
  };

  const send = () => run(async () => {
    const j = await api<{ data: { fixed_code: boolean } }>("/auth/otp/send", { body: { channel, value } });
    setFixed(j.data.fixed_code); setCode(""); setStep("code"); setWait(30);
  });

  const verify = (fullName?: string) => run(async () => {
    const j = await api<VerifyResponse>("/auth/otp/verify", { body: { channel, value, code, user_type: role, ...(fullName && { full_name: fullName }) } });
    if (j.data.needs_signup) { setStep("name"); return; }
    const u = await login(j.data as Tokens);
    if (!u) throw new Error(t("Could not load your account. Please try again.", "आपका खाता लोड नहीं हो सका। कृपया पुनः प्रयास करें।"));
    navigate(redirect || homeFor(u), { replace: true });
  });

  const title = step === "code" ? t("Enter code", "कोड डालें")
    : step === "name" ? t("Create your account", "अपना खाता बनाएँ")
    : role === "astrologer" ? t("Join Astromate as an Astrologer", "Astromate पर ज्योतिषी के रूप में जुड़ें")
    : t("Log in or sign up", "लॉगिन या साइन अप करें");

  return (
    <div className="min-h-screen bg-background flex flex-col">
      <Navbar />
      <main className="flex-1 container mx-auto px-4 py-10 lg:py-16">
        <div className="mx-auto max-w-md rounded-2xl border bg-card p-6 lg:p-8 shadow-lg">
          <h1 className="text-2xl font-bold text-center">{title}</h1>

          {step === "enter" && (
            <form onSubmit={(e) => { e.preventDefault(); if (valueOk) send(); }} className="mt-2 space-y-4">
              <p className="text-center text-sm text-muted-foreground">{t("We'll send you a 6-digit code", "हम आपको 6 अंकों का कोड भेजेंगे")}</p>
              <div className="grid grid-cols-2 gap-2 rounded-full bg-secondary p-1" role="tablist">
                {(["phone", "email"] as const).map((c) => (
                  <button key={c} type="button" role="tab" aria-selected={channel === c} onClick={() => { setChannel(c); setError(""); }}
                    className={`rounded-full py-2 text-sm font-medium transition-colors ${channel === c ? "bg-card shadow text-foreground" : "text-muted-foreground"}`}>
                    {c === "phone" ? t("Phone", "फ़ोन") : t("Email", "ईमेल")}
                  </button>
                ))}
              </div>
              {channel === "phone" ? (
                <div className="space-y-2">
                  <Label htmlFor="phone">{t("Mobile number", "मोबाइल नंबर")}</Label>
                  <div className="flex gap-2">
                    <span className="flex items-center rounded-md border bg-secondary px-3 text-sm">+91</span>
                    <Input id="phone" type="tel" inputMode="numeric" autoComplete="tel-national" maxLength={10} value={phone} onChange={(e) => setPhone(e.target.value.replace(/\D/g, ""))} placeholder="98XXXXXXXX" />
                  </div>
                </div>
              ) : (
                <div className="space-y-2">
                  <Label htmlFor="email">{t("Email address", "ईमेल पता")}</Label>
                  <Input id="email" type="email" inputMode="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="you@example.com" />
                </div>
              )}
              {error && <p role="alert" className="rounded-md bg-destructive/10 p-3 text-sm text-destructive">{error}</p>}
              <Button type="submit" className="w-full" disabled={busy || !valueOk}>
                {busy && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}{t("Send code", "कोड भेजें")}
              </Button>
            </form>
          )}

          {step === "code" && (
            <form onSubmit={(e) => { e.preventDefault(); if (code.length === 6) verify(); }} className="mt-2 space-y-4">
              <p className="text-center text-sm text-muted-foreground">
                {t("Sent to ", "भेजा गया: ")}<b className="text-foreground">{shown}</b>{" · "}
                <button type="button" className="font-medium text-primary hover:underline" onClick={() => { setStep("enter"); setError(""); }}>{t("Change", "बदलें")}</button>
              </p>
              <div className="flex justify-center">
                <InputOTP maxLength={6} value={code} onChange={setCode} onComplete={() => !busy && verify()} autoFocus>
                  <InputOTPGroup>{[0, 1, 2, 3, 4, 5].map((i) => <InputOTPSlot key={i} index={i} />)}</InputOTPGroup>
                </InputOTP>
              </div>
              <p className={`rounded-md border p-2.5 text-xs ${fixed ? "border-amber-200 bg-amber-50 text-amber-800" : "border-transparent text-muted-foreground"}`}>
                {fixed ? t("Testing: phone codes are 000000 for now.", "टेस्टिंग: अभी फ़ोन कोड 000000 है।")
                  : t("Check your inbox (and spam) for the code.", "कोड के लिए अपना इनबॉक्स (और स्पैम) देखें।")}
              </p>
              {error && <p role="alert" className="rounded-md bg-destructive/10 p-3 text-sm text-destructive">{error}</p>}
              <Button type="submit" className="w-full" disabled={busy || code.length !== 6}>
                {busy && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}{t("Verify", "सत्यापित करें")}
              </Button>
              <p className="text-center text-sm">
                {wait > 0
                  ? <span className="text-muted-foreground">{t(`Resend code in 0:${String(wait).padStart(2, "0")}`, `0:${String(wait).padStart(2, "0")} में दोबारा भेजें`)}</span>
                  : <button type="button" disabled={busy} onClick={send} className="font-medium text-primary hover:underline">{t("Resend code", "कोड दोबारा भेजें")}</button>}
              </p>
            </form>
          )}

          {step === "name" && (
            <form onSubmit={(e) => { e.preventDefault(); if (name.trim().length >= 2 && agree) verify(name.trim()); }} className="mt-2 space-y-4">
              <p className="text-center text-sm text-muted-foreground">
                {role === "astrologer"
                  ? t("Add your name, then complete your profile for approval.", "अपना नाम डालें, फिर स्वीकृति के लिए अपनी प्रोफ़ाइल पूरी करें।")
                  : t("You're new here. Just your name to finish.", "आप नए हैं। बस अपना नाम डालें।")}
              </p>
              <div className="space-y-2">
                <Label htmlFor="name">{t("Full name", "पूरा नाम")}</Label>
                <Input id="name" autoComplete="name" value={name} onChange={(e) => setName(e.target.value)} autoFocus />
              </div>
              <label className="flex items-start gap-2 text-sm text-muted-foreground">
                <Checkbox checked={agree} onCheckedChange={(v) => setAgree(v === true)} className="mt-0.5" />
                <span>
                  {t("I agree to the ", "मैं ")}
                  <Link to={role === "astrologer" ? "/astrologer-terms" : "/terms-of-service"} className="text-primary underline">
                    {role === "astrologer" ? t("Astrologer Terms", "ज्योतिषी शर्तों") : t("Terms of Use", "उपयोग की शर्तों")}
                  </Link>
                  {t(" and ", " और ")}
                  <Link to="/privacy-policy" className="text-primary underline">{t("Privacy Policy", "गोपनीयता नीति")}</Link>
                  {t(".", " से सहमत हूँ।")}
                </span>
              </label>
              {error && <p role="alert" className="rounded-md bg-destructive/10 p-3 text-sm text-destructive">{error}</p>}
              <Button type="submit" className="w-full" disabled={busy || name.trim().length < 2 || !agree}>
                {busy && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}{t("Create account", "खाता बनाएँ")}
              </Button>
            </form>
          )}

          {step === "enter" && (
            <p className="mt-6 text-center text-sm text-muted-foreground">
              {role === "customer"
                ? <>{t("Are you an astrologer? ", "क्या आप ज्योतिषी हैं? ")}<Link to="/auth?role=astrologer" className="text-primary font-medium hover:underline">{t("Join as Astrologer", "ज्योतिषी बनें")}</Link></>
                : <>{t("Looking for a consultation? ", "परामर्श चाहिए? ")}<Link to="/auth" className="text-primary font-medium hover:underline">{t("Customer login", "ग्राहक लॉगिन")}</Link></>}
            </p>
          )}
        </div>
      </main>
      <Footer />
    </div>
  );
};

export default Auth;
