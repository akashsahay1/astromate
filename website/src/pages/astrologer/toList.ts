/** skills / languages / qualifications come back as an array or a comma string depending on who wrote them. */
export const toList = (v: unknown): string[] =>
  (Array.isArray(v) ? v : typeof v === "string" ? v.split(",") : []).map((s) => String(s).trim()).filter(Boolean);

