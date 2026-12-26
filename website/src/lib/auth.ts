import type { AuthUser } from "@/hooks/useAuth";

// Where a logged-in user belongs.
export const homeFor = (u: AuthUser) => (u.user_type === "astrologer" ? "/astrologer" : "/account");
