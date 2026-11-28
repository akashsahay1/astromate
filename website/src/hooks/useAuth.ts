import { createContext, useContext } from "react";
import { api, tokens } from "@/lib/api";

// Logged-in Astromate user (same account as the app). Fields as returned by GET /users/profile.
export type AuthUser = {
  id: string;
  user_id: string;
  user_type: "customer" | "astrologer" | string;
  full_name?: string;
  email_address?: string;
  phone_number?: string;
  country_code?: string;
  profile_image?: string | null;
  account_status?: string;
  verification_status?: string;
  rejection_reason?: string;
  wallet_balance?: number;
  email_verified?: boolean;
  phone_verified?: boolean;
  gender?: string;
  date_of_birth?: string;
  birth_time?: string;
  birth_place?: string;
  address?: string;
  city?: string;
  state?: string;
  country?: string;
  zip?: string;
  // astrologer profile
  bio?: string;
  experience_years?: number | string;
  /** array or comma string depending on who wrote them; read with toList() */
  skills?: string[] | string;
  languages?: string[] | string;
  qualifications?: string[] | string;
  chat_rate?: number;
  call_rate?: number;
  video_rate?: number;
  account_holder_name?: string;
  account_number?: string;
  ifsc_code?: string;
  bank_name?: string;
  upi_id?: string;
  pan_card_url?: string;
  profile_submitted_at?: string;
  rating?: number;
  total_reviews?: number;
  total_consultations?: number;
};

type AuthContextType = {
  user: AuthUser | null;
  loading: boolean;
  /** Store tokens from verify-otp / register and load the profile. */
  login: (t: { access_token: string; refresh_token: string }) => Promise<AuthUser | null>;
  /** Re-fetch the profile (after edits, recharge, approval…). */
  refreshUser: () => Promise<AuthUser | null>;
  signOut: () => Promise<void>;
};

export const AuthContext = createContext<AuthContextType>({
  user: null, loading: true, login: async () => null, refreshUser: async () => null, signOut: async () => {},
});

export const fetchProfile = async (): Promise<AuthUser | null> => {
  if (!tokens.get()) return null;
  try {
    const j = await api<{ user?: AuthUser; data?: AuthUser & { user?: AuthUser } }>("/users/profile");
    const u = j.data?.user ?? j.user ?? j.data;
    return u ? { ...u, id: u.user_id ?? u.id } : null;
  } catch { return null; }
};

export const useAuth = () => useContext(AuthContext);
