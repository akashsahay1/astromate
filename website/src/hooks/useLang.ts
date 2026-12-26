import { createContext, useCallback, useContext } from "react";

// Site language: English by default, Hindi when the visitor switches. Remembered in this browser.
export type Lang = "en" | "hi";

export const LangContext = createContext<{ lang: Lang; setLang: (l: Lang) => void }>({ lang: "en", setLang: () => {} });

export const useLang = () => useContext(LangContext);

/** Pick the string for the current language: t("Home", "होम") */
export const useT = () => {
  const { lang } = useLang();
  // stable per language, so it can sit in hook dependency lists
  return useCallback((en: string, hi: string) => (lang === "hi" ? hi : en), [lang]);
};

/**
 * Pick a field from an API/database row for the current language: pick(row, "name") returns row.name_en in English
 * (falling back to the Hindi row.name if no translation exists), and row.name in Hindi. Works for nested values too.
 */
export const usePick = () => {
  const { lang } = useLang();
  return <R extends object, K extends keyof R & string>(row: R | null | undefined, field: K): R[K] => {
    const r = row as Record<string, R[K]> | null | undefined;
    const en = r?.[`${field}_en`];
    // Empty English in the admin falls back to Hindi (same as the app); an empty list counts as empty too
    const hasEn = en != null && (typeof en === "string" ? en.trim() !== "" : !Array.isArray(en) || en.length > 0);
    return lang === "en" && hasEn ? en : r?.[field];
  };
};
