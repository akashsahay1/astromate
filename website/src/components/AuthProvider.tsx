import { useCallback, useEffect, useState } from "react";
import { api, tokens } from "@/lib/api";
import { AuthContext, fetchProfile, type AuthUser } from "@/hooks/useAuth";

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [user, setUser] = useState<AuthUser | null>(null);
  const [loading, setLoading] = useState(true);

  const refreshUser = useCallback(async () => {
    const u = await fetchProfile();
    setUser(u);
    return u;
  }, []);

  useEffect(() => {
    refreshUser().finally(() => setLoading(false));
    // another tab logged in/out, or the API client dropped an expired session
    const onChange = () => { if (!tokens.get()) setUser(null); };
    window.addEventListener("astromate-auth", onChange);
    window.addEventListener("storage", refreshUser);
    return () => { window.removeEventListener("astromate-auth", onChange); window.removeEventListener("storage", refreshUser); };
  }, [refreshUser]);

  const login = useCallback(async (t: { access_token: string; refresh_token: string }) => {
    tokens.set(t);
    return refreshUser();
  }, [refreshUser]);

  const signOut = useCallback(async () => {
    const t = tokens.get();
    if (t) api("/auth/logout", { method: "POST", body: { refresh_token: t.refresh_token } }).catch(() => {});
    tokens.set(null);
    setUser(null);
  }, []);

  return <AuthContext.Provider value={{ user, loading, login, refreshUser, signOut }}>{children}</AuthContext.Provider>;
}
