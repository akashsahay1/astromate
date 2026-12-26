import { useState } from "react";
import { Camera, Loader2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { api, ApiError } from "@/lib/api";
import { InputOTP, InputOTPGroup, InputOTPSlot } from "@/components/ui/input-otp";
import { useAuth, type AuthUser } from "@/hooks/useAuth";
import { useT } from "@/hooks/useLang";
import { useToast } from "@/hooks/use-toast";
import { Panel } from "./shared";

// The app stores birth time as "hh:mm AM" and date of birth as an ISO string; <input> wants "HH:mm" and "YYYY-MM-DD".
const toInputTime = (s = "") => {
  const m = s.match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i);
  if (!m) return "";
  let h = +m[1] % 12;
  if (m[3]?.toUpperCase() === "PM") h += 12;
  else if (!m[3]) h = +m[1];
  return `${String(h).padStart(2, "0")}:${m[2]}`;
};
const toAppTime = (s: string) => {
  if (!s) return "";
  const [h, m] = s.split(":").map(Number);
  return `${String(h % 12 || 12).padStart(2, "0")}:${String(m).padStart(2, "0")} ${h < 12 ? "AM" : "PM"}`;
};

const fromUser = (u: AuthUser) => ({
  full_name: u.full_name || "", gender: u.gender || "", date_of_birth: String(u.date_of_birth || "").slice(0, 10),
  birth_time: toInputTime(u.birth_time), birth_place: u.birth_place || "",
  address: u.address || "", city: u.city || "", state: u.state || "", zip: u.zip || "",
});

const selectCls = "flex h-10 w-full rounded-md border border-input bg-background px-3 py-2 text-sm ring-offset-background focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring";

const Profile = () => {
  const t = useT();
  const { toast } = useToast();
  const { user, refreshUser } = useAuth();
  const [form, setForm] = useState(() => fromUser(user!));
  const [saving, setSaving] = useState(false);
  const [uploading, setUploading] = useState(false);
  const set = (k: keyof typeof form) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement>) => setForm({ ...form, [k]: e.target.value });

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!form.full_name.trim()) return toast({ title: t("Please enter your name", "कृपया अपना नाम लिखें"), variant: "destructive" });
    setSaving(true);
    try {
      await api("/users/profile", {
        method: "PUT",
        body: {
          ...form, full_name: form.full_name.trim(),
          date_of_birth: form.date_of_birth ? `${form.date_of_birth}T00:00:00.000` : "",
          birth_time: toAppTime(form.birth_time),
        },
      });
      const u = await refreshUser();
      if (u) setForm(fromUser(u));
      toast({ title: t("Profile saved", "प्रोफ़ाइल सेव हो गई") });
    } catch (err) {
      toast({ title: t("Could not save", "सेव नहीं हो सका"), description: (err as Error).message, variant: "destructive" });
    } finally { setSaving(false); }
  };

  const upload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    if (file.size > 10 * 1024 * 1024) return toast({ title: t("Image must be under 10 MB", "फ़ोटो 10 MB से छोटी होनी चाहिए"), variant: "destructive" });
    setUploading(true);
    try {
      const fd = new FormData();
      fd.append("profile_image", file);
      await api("/users/profile", { method: "PUT", body: fd });
      await refreshUser();
      toast({ title: t("Photo updated", "फ़ोटो बदल गई") });
    } catch (err) {
      toast({ title: t("Upload failed", "अपलोड नहीं हुआ"), description: (err as Error).message, variant: "destructive" });
    } finally { setUploading(false); }
  };

  const field = (k: keyof typeof form, label: string, type = "text") => (
    <div className="space-y-1.5">
      <Label htmlFor={k}>{label}</Label>
      <Input id={k} type={type} value={form[k]} onChange={set(k)} />
    </div>
  );

  return (
    <div className="space-y-6">
    <Panel title={t("My profile", "मेरी प्रोफ़ाइल")}>
      <div className="flex items-center gap-4 mb-6">
        {user?.profile_image
          ? <img src={user.profile_image} alt="" className="w-20 h-20 rounded-full object-cover border" />
          : <div className="w-20 h-20 rounded-full bg-primary/10 text-primary flex items-center justify-center text-2xl font-bold">{(user?.full_name || "?")[0].toUpperCase()}</div>}
        <Button asChild variant="outline" size="sm" disabled={uploading}>
          <label className="cursor-pointer">
            {uploading ? <Loader2 className="w-4 h-4 animate-spin" /> : <Camera className="w-4 h-4" />}
            {t("Change photo", "फ़ोटो बदलें")}
            <input type="file" accept="image/jpeg,image/png,image/webp" className="hidden" onChange={upload} disabled={uploading} />
          </label>
        </Button>
      </div>

      <form onSubmit={save} className="grid sm:grid-cols-2 gap-4">
        {field("full_name", t("Full name", "पूरा नाम"))}
        <div className="space-y-1.5">
          <Label htmlFor="gender">{t("Gender", "लिंग")}</Label>
          <select id="gender" value={form.gender} onChange={set("gender")} className={selectCls}>
            <option value="">{t("Select", "चुनें")}</option>
            <option value="male">{t("Male", "पुरुष")}</option>
            <option value="female">{t("Female", "महिला")}</option>
            <option value="other">{t("Other", "अन्य")}</option>
          </select>
        </div>
        <ContactField channel="phone" current={user?.phone_number || ""} />
        <ContactField channel="email" current={user?.email_address || ""} />
        {field("date_of_birth", t("Date of birth", "जन्म तिथि"), "date")}
        {field("birth_time", t("Time of birth", "जन्म समय"), "time")}
        {field("birth_place", t("Place of birth", "जन्म स्थान"))}
        {field("city", t("City", "शहर"))}
        {field("state", t("State", "राज्य"))}
        {field("zip", t("PIN code", "पिन कोड"))}
        <div className="sm:col-span-2">{field("address", t("Address", "पता"))}</div>
        <div className="sm:col-span-2">
          <Button type="submit" disabled={saving} className="w-full sm:w-auto">
            {saving && <Loader2 className="w-4 h-4 animate-spin" />}{t("Save changes", "बदलाव सेव करें")}
          </Button>
        </div>
      </form>
    </Panel>
    </div>
  );
};

/**
 * Mobile number or email on the profile: shown read-only with Add / Change. A change is proved with the same
 * 6-digit code as login (POST users/contact send → verify); one used by another account is refused.
 */
const ContactField = ({ channel, current }: { channel: "phone" | "email"; current: string }) => {
  const t = useT();
  const { toast } = useToast();
  const { refreshUser } = useAuth();
  const [step, setStep] = useState<"view" | "enter" | "code">("view");
  const [value, setValue] = useState("");
  const [code, setCode] = useState("");
  const [fixed, setFixed] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const phone = channel === "phone";
  const shown = phone ? current.replace(/^\+?91(?=\d{10}$)/, "") : current;
  const target = phone ? `+91${value.replace(/\D/g, "")}` : value.trim().toLowerCase();
  const valid = phone ? /^[6-9]\d{9}$/.test(value.replace(/\D/g, "")) : /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(target);

  const message = (err: unknown) => {
    const c = err instanceof ApiError ? err.code : "";
    return c === "IN_USE" ? (phone ? t("This number is already used by another Astromate account.", "यह नंबर किसी दूसरे Astromate खाते में पहले से है।") : t("This email is already used by another Astromate account.", "यह ईमेल किसी दूसरे Astromate खाते में पहले से है।"))
      : c === "SAME" ? (phone ? t("This is already your number.", "यह पहले से आपका नंबर है।") : t("This is already your email.", "यह पहले से आपका ईमेल है।"))
      : c === "WRONG" ? t("That code is not right. Please check and try again.", "यह कोड सही नहीं है। कृपया जाँचकर फिर से डालें।")
      : c === "EXPIRED" || c === "TOO_MANY" ? t("This code can't be used any more. Please ask for a new one.", "यह कोड अब काम नहीं करेगा। कृपया नया कोड मँगाएँ।")
      : c === "RATE_LIMITED" ? t("Too many codes requested. Please try again later.", "बहुत सारे कोड माँगे गए। कृपया बाद में प्रयास करें।")
      : err instanceof Error ? err.message : String(err);
  };
  const run = async (fn: () => Promise<void>) => {
    setBusy(true); setError("");
    try { await fn(); } catch (err) { setError(message(err)); } finally { setBusy(false); }
  };
  const send = () => run(async () => {
    const j = await api<{ data: { fixed_code: boolean } }>("/users/contact", { body: { action: "send", channel, value: target } });
    setFixed(j.data.fixed_code); setCode(""); setStep("code");
  });
  const verify = () => run(async () => {
    await api("/users/contact", { body: { action: "verify", channel, value: target, code } });
    await refreshUser();
    setStep("view"); setValue("");
    toast({ title: phone ? t("Mobile number saved", "मोबाइल नंबर सेव हो गया") : t("Email saved", "ईमेल सेव हो गया") });
  });
  const cancel = () => { setStep("view"); setValue(""); setError(""); };

  return (
    <div className="space-y-1.5">
      <div className="flex items-center justify-between gap-2">
        <Label htmlFor={`contact-${channel}`}>{phone ? t("Phone number", "फ़ोन नंबर") : t("Email", "ईमेल")}</Label>
        {step === "view" && (
          <button type="button" onClick={() => setStep("enter")} className="text-sm font-medium text-primary hover:underline">
            {current ? t("Change", "बदलें") : t("Add", "जोड़ें")}
          </button>
        )}
      </div>
      {step === "view" && <Input id={`contact-${channel}`} value={shown} readOnly disabled placeholder={t("Not added", "नहीं जोड़ा गया")} />}
      {step !== "view" && (
        <div className="space-y-3 rounded-lg border bg-secondary/40 p-3">
          {step === "enter" ? (
            <div className="flex gap-2">
              {phone && <span className="flex items-center rounded-md border bg-background px-3 text-sm">+91</span>}
              <Input id={`contact-${channel}`} autoFocus value={value} onChange={(e) => setValue(phone ? e.target.value.replace(/\D/g, "").slice(0, 10) : e.target.value)}
                type={phone ? "tel" : "email"} inputMode={phone ? "numeric" : "email"} placeholder={phone ? t("New mobile number", "नया मोबाइल नंबर") : t("New email", "नया ईमेल")}
                onKeyDown={(e) => { if (e.key === "Enter") { e.preventDefault(); if (valid && !busy) send(); } }} />
            </div>
          ) : (
            <>
              <p className="text-sm text-muted-foreground">{t("Code sent to ", "कोड भेजा गया: ")}<b className="text-foreground">{target}</b></p>
              <InputOTP maxLength={6} value={code} onChange={setCode} onComplete={() => !busy && verify()} autoFocus>
                <InputOTPGroup>{[0, 1, 2, 3, 4, 5].map((i) => <InputOTPSlot key={i} index={i} className="bg-background" />)}</InputOTPGroup>
              </InputOTP>
              <p className="text-xs text-muted-foreground">
                {fixed ? t("Testing: phone codes are 000000 for now.", "टेस्टिंग: अभी फ़ोन कोड 000000 है।") : t("Check your inbox (and spam) for the code.", "कोड के लिए अपना इनबॉक्स (और स्पैम) देखें।")}
              </p>
            </>
          )}
          {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
          <div className="flex flex-wrap gap-2">
            {step === "enter"
              ? <Button type="button" size="sm" disabled={!valid || busy} onClick={send}>{busy && <Loader2 className="w-4 h-4 animate-spin" />}{t("Send code", "कोड भेजें")}</Button>
              : <Button type="button" size="sm" disabled={code.length !== 6 || busy} onClick={verify}>{busy && <Loader2 className="w-4 h-4 animate-spin" />}{t("Verify", "सत्यापित करें")}</Button>}
            <Button type="button" size="sm" variant="outline" onClick={cancel}>{t("Cancel", "रद्द करें")}</Button>
          </div>
        </div>
      )}
    </div>
  );
};

export default Profile;
