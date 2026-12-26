// The tool pages keep dates as DD/MM/YYYY (also in their links); the date picker uses YYYY-MM-DD.
export const isoToDmy = (s: string) => (s ? s.split("-").reverse().join("/") : "");

/** "" unless it is a real calendar date that is not in the future. */
export const dmyToIso = (s: string) => {
  const m = s.match(/^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$/);
  if (!m) return "";
  const d = new Date(+m[3], +m[2] - 1, +m[1]);
  if (d.getMonth() !== +m[2] - 1 || +m[3] < 1900 || d > new Date()) return "";
  return `${m[3]}-${m[2].padStart(2, "0")}-${m[1].padStart(2, "0")}`;
};

/** Birth details handed from the home page card to the kundli page (kept out of the web address). */
export type BirthDetails = { name: string; gender: string; dob: string; tob: string; place: string };
