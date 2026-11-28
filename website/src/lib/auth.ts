import type { AuthUser } from "@/hooks/useAuth";

// Where a logged-in user belongs.
export const homeFor = (u: AuthUser) => (u.user_type === "astrologer" ? "/astrologer" : "/account");

// Same rules as the backend (PasswordSecurity.validatePasswordStrength).
export const passwordRules = (p: string) => [
  { ok: p.length >= 8, en: "At least 8 characters", hi: "कम से कम 8 अक्षर" },
  { ok: /[A-Z]/.test(p), en: "An uppercase letter", hi: "एक बड़ा अक्षर (A-Z)" },
  { ok: /[a-z]/.test(p), en: "A lowercase letter", hi: "एक छोटा अक्षर (a-z)" },
  { ok: /\d/.test(p), en: "A number", hi: "एक अंक" },
  { ok: /[!@#$%^&*()_+\-=[\]{};':"\\|,.<>/?]/.test(p), en: "A special character (e.g. @ # !)", hi: "एक विशेष चिह्न (जैसे @ # !)" },
];
