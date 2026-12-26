// Panchang and kundli from our server (admin/src/lib/vedic.ts): real sunrise, Sun and Moon positions.
import { API } from "@/lib/api";

export const TITHIS_HI = ["प्रतिपदा","द्वितीया","तृतीया","चतुर्थी","पंचमी","षष्ठी","सप्तमी","अष्टमी","नवमी","दशमी","एकादशी","द्वादशी","त्रयोदशी","चतुर्दशी","पूर्णिमा","प्रतिपदा","द्वितीया","तृतीया","चतुर्थी","पंचमी","षष्ठी","सप्तमी","अष्टमी","नवमी","दशमी","एकादशी","द्वादशी","त्रयोदशी","चतुर्दशी","अमावस्या"];
export const NAKSHATRAS_HI = ["अश्विनी","भरणी","कृत्तिका","रोहिणी","मृगशिरा","आर्द्रा","पुनर्वसु","पुष्य","आश्लेषा","मघा","पूर्वा फाल्गुनी","उत्तरा फाल्गुनी","हस्त","चित्रा","स्वाति","विशाखा","अनुराधा","ज्येष्ठा","मूल","पूर्वाषाढ़ा","उत्तराषाढ़ा","श्रवण","धनिष्ठा","शतभिषा","पूर्वा भाद्रपद","उत्तरा भाद्रपद","रेवती"];
// English names, same order as the Hindi lists above/below
export const TITHIS_EN = ["Pratipada","Dwitiya","Tritiya","Chaturthi","Panchami","Shashthi","Saptami","Ashtami","Navami","Dashami","Ekadashi","Dwadashi","Trayodashi","Chaturdashi","Purnima","Pratipada","Dwitiya","Tritiya","Chaturthi","Panchami","Shashthi","Saptami","Ashtami","Navami","Dashami","Ekadashi","Dwadashi","Trayodashi","Chaturdashi","Amavasya"];
export const NAKSHATRAS_EN = ["Ashwini","Bharani","Krittika","Rohini","Mrigashira","Ardra","Punarvasu","Pushya","Ashlesha","Magha","Purva Phalguni","Uttara Phalguni","Hasta","Chitra","Swati","Vishakha","Anuradha","Jyeshtha","Mula","Purva Ashadha","Uttara Ashadha","Shravana","Dhanishtha","Shatabhisha","Purva Bhadrapada","Uttara Bhadrapada","Revati"];
export const HINDU_MASA_EN = ["Chaitra","Vaishakha","Jyeshtha","Ashadha","Shravana","Bhadrapada","Ashwina","Kartika","Margashirsha","Pausha","Magha","Phalguna"];
export const VARS_EN = ["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"];
export const PAKSHA_EN = ["Shukla Paksha","Krishna Paksha"];
export const YOGAS = ["Vishkambha","Preeti","Ayushman","Saubhagya","Shobhana","Atiganda","Sukarma","Dhriti","Shula","Ganda","Vriddhi","Dhruva","Vyaghata","Harshana","Vajra","Siddhi","Vyatipata","Variyan","Parigha","Shiva","Siddha","Sadhya","Shubha","Shukla","Brahma","Indra","Vaidhriti"];
export const HINDU_MASA_HI = ["चैत्र","वैशाख","ज्येष्ठ","आषाढ़","श्रावण","भाद्रपद","आश्विन","कार्तिक","मार्गशीर्ष","पौष","माघ","फाल्गुन"];
export const VARS_HI = ["रविवार","सोमवार","मंगलवार","बुधवार","गुरुवार","शुक्रवार","शनिवार"];
export const PAKSHA_HI = ["शुक्ल पक्ष","कृष्ण पक्ष"];

export const KARANAS = ["Bava","Balava","Kaulava","Taitila","Gara","Vanija","Vishti","Shakuni","Chatushpada","Naga","Kinstughna"];
export const RASHIS_EN = ["Mesha","Vrishabha","Mithuna","Karka","Simha","Kanya","Tula","Vrishchika","Dhanu","Makara","Kumbha","Meena"];
export const RASHIS_HI = ["मेष","वृषभ","मिथुन","कर्क","सिंह","कन्या","तुला","वृश्चिक","धनु","मकर","कुंभ","मीन"];

type Limb = { index: number; ends: string; next: number; nextEnds: string };
type Slot = { from: string; to: string };
/** One day at one place: each limb as at sunrise. Instants are UTC, slots are IST "HH:mm". */
export type PanchangDay = {
  date: string; weekday: number; masa: number; samvat: number; paksha: number;
  sunrise: string; sunset: string; moonLon: number; moonAge: number;
  tithi: Limb; nakshatra: Limb; yoga: Limb; karana: Limb; rahuKaal: Slot; abhijit: Slot;
};
export type Kundli = {
  lagnaSign: number; mangalDosha: { present: boolean; marsHouse: number };
  planets: { name: string; sign: number; rashi: string; deg: number; nakshatra: string; pada: number; house: number; retro?: boolean }[];
  dasha: { lord: string; from: string; to: string }[];
};

async function get<T>(path: string, q: Record<string, string | number>): Promise<T> {
  const r = await fetch(`${API}/public/${path}?${new URLSearchParams(Object.entries(q).map(([k, v]) => [k, String(v)]))}`);
  const j = await r.json().catch(() => null);
  if (!r.ok || !j?.success) throw new Error(j?.error || "Could not work this out. Please try again.");
  return j;
}
type At = { lat: number; lon: number };
export const fetchKundli = async (date: string, time: string, at: At) =>
  (await get<{ kundli: Kundli }>("kundli", { date, ...(time && { time }), lat: at.lat, lon: at.lon })).kundli;
/** [days] days in a row from [date] (YYYY-MM-DD), 32 at most. */
export const fetchPanchang = async (date: string, at: At, days = 1) =>
  (await get<{ days: PanchangDay[] }>("panchang", { date, days, lat: at.lat, lon: at.lon })).days;

/** Today in India, wherever the visitor is. */
export const todayIst = () => new Date(Date.now() + 5.5 * 3600e3).toISOString().slice(0, 10);
export const istTime = (iso: string) => new Date(Date.parse(iso) + 5.5 * 3600e3).toISOString().slice(11, 16);

const FIXED_FESTS: Record<string, string> = {
  "01-01": "New Year's Day", "01-14": "Makar Sankranti", "01-15": "Pongal", "01-26": "Republic Day", "02-14": "Valentine's Day",
  "04-14": "Baisakhi", "05-01": "Labour Day", "06-21": "Yoga Day", "08-15": "Independence Day", "10-02": "Gandhi Jayanti",
  "11-14": "Children's Day", "12-25": "Christmas",
};
// [name, tithi 0 Shukla Pratipada … 29 Amavasya, amanta month or null for every month, part of the day whose tithi decides it]
type Part = "sunrise" | "morning" | "noon" | "afternoon" | "evening" | "night";
const TITHI_FESTS: [string, number, number | null, Part][] = [
  ["Gudi Padwa / Ugadi", 0, 0, "sunrise"], ["Ram Navami", 8, 0, "noon"], ["Akshaya Tritiya", 2, 1, "morning"],
  ["Hariyali Teej", 2, 4, "sunrise"], ["Janmashtami", 22, 4, "night"], ["Navratri Begin", 0, 6, "sunrise"], ["Dussehra", 9, 6, "afternoon"],
  ["Karwa Chauth", 18, 6, "evening"], ["Dhanteras", 27, 6, "evening"], ["Diwali", 29, 6, "evening"], ["Govardhan Puja", 0, 7, "sunrise"],
  ["Bhai Dooj", 1, 7, "afternoon"], ["Chhath Puja", 5, 7, "sunrise"], ["Maha Shivaratri", 28, 10, "night"],
  ["Pradosh Vrat", 12, null, "evening"], ["Pradosh Vrat", 27, null, "evening"],
  ["Ekadashi Vrat", 10, null, "sunrise"], ["Ekadashi Vrat", 25, null, "sunrise"], ["Vinayaka Chaturthi", 3, null, "noon"],
];
const HOUR = 3600e3;
function tithiAt(p: PanchangDay, part: Part) {
  const rise = Date.parse(p.sunrise), set = Date.parse(p.sunset), noon = (rise + set) / 2;
  const at = { sunrise: rise, morning: rise + 2.4 * HOUR, noon, afternoon: noon + 1.5 * HOUR, evening: set + HOUR, night: noon + 12 * HOUR }[part];
  return at < Date.parse(p.tithi.ends) ? p.tithi.index : at < Date.parse(p.tithi.nextEnds) ? p.tithi.next : (p.tithi.next + 1) % 30;
}
/** Holika Dahan: the evening of Phalguna Purnima, unless Purnima lasts past 3½ quarters of the next day. Holi is the day after. */
function isHolika(p: PanchangDay) {
  if (p.masa !== 11) return false;
  const rise = Date.parse(p.sunrise), late = rise + 0.875 * (Date.parse(p.sunset) - rise);
  if (p.tithi.index === 14) return Date.parse(p.tithi.ends) > late;
  return tithiAt(p, "evening") === 14 && Date.parse(p.tithi.nextEnds) <= late + 24 * HOUR;
}
/** Festivals and vrats of a day. [prev], the day before, is needed to place a tithi that covers two days or falls between two. */
export function festivals(p: PanchangDay, prev: PanchangDay): string[] {
  const out = FIXED_FESTS[p.date.slice(5)] ? [FIXED_FESTS[p.date.slice(5)]] : [];
  if (isHolika(p)) out.push("Holika Dahan");
  if (isHolika(prev)) out.push("Holi");
  for (const [name, tithi, masa, part] of TITHI_FESTS) {
    const now = tithiAt(p, part), before = tithiAt(prev, part);
    // A short tithi can start and end between two checks: the day it falls in keeps the festival
    const short = part === "sunrise" || part === "morning"
      ? now === (tithi + 29) % 30 && Date.parse(p.tithi.index === tithi ? p.tithi.ends : p.tithi.nextEnds) < Date.parse(p.sunrise) + (part === "morning" ? 26.4 : 24) * HOUR && p.tithi.next === tithi
      : now === (tithi + 1) % 30 && before === (tithi + 29) % 30;
    if (!(now === tithi && before !== tithi) && !short) continue;
    const month = tithi < p.tithi.index ? (p.masa + 1) % 12 : p.masa; // after Amavasya ends, the next month has begun
    if (masa === null || masa === month) out.push(name === "Pradosh Vrat" && p.weekday === 1 ? "Soma Pradosh Vrat" : name);
  }
  return out;
}
export const moonPhase = (tithi: number) => ["🌑","🌒","🌓","🌔","🌕","🌖","🌗","🌘"][Math.floor(((tithi + 0.5) / 30) * 8 + 0.5) % 8];
