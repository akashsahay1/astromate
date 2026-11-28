import { useEffect, useState } from "react";
import { LangContext, type Lang } from "@/hooks/useLang";

const KEY = "astromate-lang";

const read = (): Lang => {
  try { return localStorage.getItem(KEY) === "hi" ? "hi" : "en"; } catch { return "en"; }
};

export function LangProvider({ children }: { children: React.ReactNode }) {
  const [lang, setLangState] = useState<Lang>(read);
  useEffect(() => {
    document.documentElement.lang = lang;
    try { localStorage.setItem(KEY, lang); } catch { /* private mode */ }
  }, [lang]);
  return <LangContext.Provider value={{ lang, setLang: setLangState }}>{children}</LangContext.Provider>;
}
