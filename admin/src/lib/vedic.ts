// Free kundli + panchang worked out on our own server (no paid API). Planet positions from astronomy-engine
// (MIT, VSOP87/ELP-based, ~arc-minute accuracy), Lahiri ayanamsa, whole-sign houses, Vimshottari dasha.
// ponytail: India-only maths — birth/local times are IST (+5:30); Rahu/Ketu use the mean node; no adhik masa.
import * as A from 'astronomy-engine';

export const RASHI = ['Aries', 'Taurus', 'Gemini', 'Cancer', 'Leo', 'Virgo', 'Libra', 'Scorpio', 'Sagittarius', 'Capricorn', 'Aquarius', 'Pisces'];
export const NAKSHATRA = ['Ashwini', 'Bharani', 'Krittika', 'Rohini', 'Mrigashira', 'Ardra', 'Punarvasu', 'Pushya', 'Ashlesha', 'Magha',
  'Purva Phalguni', 'Uttara Phalguni', 'Hasta', 'Chitra', 'Swati', 'Vishakha', 'Anuradha', 'Jyeshtha', 'Mula', 'Purva Ashadha',
  'Uttara Ashadha', 'Shravana', 'Dhanishta', 'Shatabhisha', 'Purva Bhadrapada', 'Uttara Bhadrapada', 'Revati'];
const DASHA_LORD = ['Ketu', 'Venus', 'Sun', 'Moon', 'Mars', 'Rahu', 'Jupiter', 'Saturn', 'Mercury'];
const DASHA_YEARS = [7, 20, 6, 10, 7, 18, 16, 19, 17];
const IST_MS = 5.5 * 3600e3, DAY_MS = 864e5, YEAR_MS = 365.2425 * DAY_MS, NAK = 360 / 27;

const norm = (x: number) => ((x % 360) + 360) % 360;
const rad = Math.PI / 180;
const centuries = (t: A.AstroTime) => t.tt / 36525;
// Lahiri: 23°51′25.5″ at J2000 plus general precession. ponytail: polynomial, <1′ off for 1900–2100
const ayanamsa = (t: A.AstroTime) => { const T = centuries(t); return 23.857092 + T * (5029.0966 / 3600) + T * T * (1.11113 / 3600); };
const tropical = (b: A.Body, t: A.AstroTime) => A.Ecliptic(A.GeoVector(b, t, true)).elon;
const sunLon = (d: Date) => tropical(A.Body.Sun, A.MakeTime(d));
const moonLon = (d: Date) => A.EclipticGeoMoon(A.MakeTime(d)).lon;
const sidereal = (lon: number, d: Date) => norm(lon - ayanamsa(A.MakeTime(d)));

/** "YYYY-MM-DD" + "HH:mm" in IST → UTC Date. */
export const istToUtc = (date: string, time = '12:00') => new Date(Date.parse(`${date}T${time}:00Z`) - IST_MS);
const istHm = (d: Date) => new Date(d.getTime() + IST_MS).toISOString().slice(11, 16);

export function kundli(birth: Date, lat: number, lon: number) {
  const t = A.MakeTime(birth), ay = ayanamsa(t), T = centuries(t);
  const trop: Record<string, number> = {
    Sun: tropical(A.Body.Sun, t), Moon: A.EclipticGeoMoon(t).lon, Mars: tropical(A.Body.Mars, t), Mercury: tropical(A.Body.Mercury, t),
    Jupiter: tropical(A.Body.Jupiter, t), Venus: tropical(A.Body.Venus, t), Saturn: tropical(A.Body.Saturn, t),
  };
  // Retrograde: moving backwards over the next hour (the mean nodes always do)
  const later = A.MakeTime(new Date(birth.getTime() + 3600e3));
  const retro = new Set(['Rahu', 'Ketu', ...[A.Body.Mars, A.Body.Mercury, A.Body.Jupiter, A.Body.Venus, A.Body.Saturn].filter(b => norm(tropical(b, later) - trop[b]) > 180)] as string[]);
  trop.Rahu = norm(125.0445479 - 1934.1362891 * T + 0.0020754 * T * T); // mean lunar node
  trop.Ketu = norm(trop.Rahu + 180);
  // Ascendant from local sidereal time and the obliquity of the ecliptic
  const lst = norm(A.SiderealTime(t) * 15 + lon) * rad, eps = (23.4392911 - 0.0130042 * T) * rad;
  trop.Lagna = norm(Math.atan2(Math.cos(lst), -(Math.sin(lst) * Math.cos(eps) + Math.tan(lat * rad) * Math.sin(eps))) / rad);

  const lagnaSign = Math.floor(norm(trop.Lagna - ay) / 30);
  const order = ['Lagna', 'Sun', 'Moon', 'Mars', 'Mercury', 'Jupiter', 'Venus', 'Saturn', 'Rahu', 'Ketu'];
  const planets = order.map(name => {
    const l = norm(trop[name] - ay), sign = Math.floor(l / 30), n = Math.floor(l / NAK);
    return { name, lon: +l.toFixed(4), sign: sign + 1, rashi: RASHI[sign], deg: +(l % 30).toFixed(4), nakshatra: NAKSHATRA[n], pada: Math.floor((l % NAK) / (NAK / 4)) + 1, house: ((sign - lagnaSign + 12) % 12) + 1, retro: retro.has(name) };
  });

  // Vimshottari: the Moon's nakshatra lord rules at birth, with the part of its period already used up removed
  const moon = planets.find(p => p.name === 'Moon')!;
  const ni = Math.floor(moon.lon / NAK), used = (moon.lon % NAK) / NAK;
  let start = birth.getTime() - used * DASHA_YEARS[ni % 9] * YEAR_MS;
  const dasha = Array.from({ length: 9 }, (_, k) => {
    const i = (ni + k) % 9, end = start + DASHA_YEARS[i] * YEAR_MS;
    const row = { lord: DASHA_LORD[i], from: new Date(start).toISOString().slice(0, 10), to: new Date(end).toISOString().slice(0, 10) };
    start = end;
    return row;
  });
  const mars = planets.find(p => p.name === 'Mars')!;
  return { ayanamsa: +ay.toFixed(4), lagnaSign: lagnaSign + 1, planets, dasha, mangalDosha: { present: [1, 2, 4, 7, 8, 12].includes(mars.house), marsHouse: mars.house } };
}

/** First instant after `from` (minute precision) when floor(f) changes. */
function nextChange(f: (d: Date) => number, from: Date) {
  const i = Math.floor(f(from));
  let lo = from.getTime(), hi = lo;
  do { lo = hi; hi += 15 * 60e3; } while (Math.floor(f(new Date(hi))) === i && hi - from.getTime() < 3 * DAY_MS);
  while (hi - lo > 60e3) { const mid = (lo + hi) / 2; if (Math.floor(f(new Date(mid))) === i) lo = mid; else hi = mid; }
  return new Date(hi);
}

const elong = (d: Date) => norm(moonLon(d) - sunLon(d));
// karana list order matches the app: Bava…Vishti (0–6), Shakuni, Chatushpada, Naga, Kinstughna (10)
const karanaIndex = (half: number) => (half === 0 ? 10 : half >= 57 ? half - 50 : (half - 1) % 7);
const LIMBS: Record<string, { f: (d: Date) => number; name: (i: number) => number }> = {
  tithi: { f: d => elong(d) / 12, name: i => i },
  nakshatra: { f: d => sidereal(moonLon(d), d) / NAK, name: i => i },
  yoga: { f: d => norm(sidereal(moonLon(d), d) + sidereal(sunLon(d), d)) / NAK, name: i => i },
  karana: { f: d => elong(d) / 6, name: karanaIndex },
};
// Rahu kaal / Yamaganda / Gulika: which eighth of the daytime, by weekday (Sun=0)
const RAHU = [8, 2, 7, 5, 6, 4, 3], YAMA = [5, 4, 3, 2, 1, 7, 6], GULIKA = [7, 6, 5, 4, 3, 2, 1];

/** Panchang for an IST calendar day at [lat, lon]: each limb as at sunrise, with when it ends and what follows. */
export function panchang(date: string, lat: number, lon: number) {
  const obs = new A.Observer(lat, lon, 0), midnight = istToUtc(date, '00:00');
  const sunrise = A.SearchRiseSet(A.Body.Sun, obs, +1, midnight, 1)?.date;
  const sunset = A.SearchRiseSet(A.Body.Sun, obs, -1, midnight, 1)?.date;
  if (!sunrise || !sunset) throw new Error('No sunrise/sunset at this place on this day');
  const moonrise = A.SearchRiseSet(A.Body.Moon, obs, +1, midnight, 1)?.date;
  const moonset = A.SearchRiseSet(A.Body.Moon, obs, -1, midnight, 1)?.date;

  const limbs: Record<string, { index: number; ends: string; next: number; nextEnds: string }> = {};
  for (const [k, { f, name }] of Object.entries(LIMBS)) {
    const end = nextChange(f, sunrise), end2 = nextChange(f, end);
    limbs[k] = { index: name(Math.floor(f(sunrise))), ends: end.toISOString(), next: name(Math.floor(f(end))), nextEnds: end2.toISOString() };
  }

  // Amanta month: named after the Sun's sidereal sign at the new moon that began it (Sun in Pisces → Chaitra)
  const tithi = limbs.tithi.index;
  const newMoon = A.SearchMoonPhase(0, A.MakeTime(new Date(sunrise.getTime() - 31 * DAY_MS)), 31)?.date;
  let nm = newMoon!;
  for (let s = A.SearchMoonPhase(0, A.MakeTime(new Date(nm.getTime() + DAY_MS)), 31)?.date; s && s < sunrise; s = A.SearchMoonPhase(0, A.MakeTime(new Date(s.getTime() + DAY_MS)), 31)?.date) nm = s;
  const masa = (Math.floor(sidereal(sunLon(nm), nm) / 30) + 1) % 12;
  const [y, m] = date.split('-').map(Number);
  const samvat = y + (m >= 3 && masa < 10 ? 57 : 56); // new year at Chaitra Shukla Pratipada

  const weekday = new Date(Date.parse(`${date}T00:00:00Z`)).getUTCDay();
  const part = (sunset.getTime() - sunrise.getTime()) / 8;
  const slot = (n: number) => ({ from: istHm(new Date(sunrise.getTime() + (n - 1) * part)), to: istHm(new Date(sunrise.getTime() + n * part)) });
  const noon = (sunrise.getTime() + sunset.getTime()) / 2;

  return {
    date, weekday, masa, samvat, paksha: tithi < 15 ? 0 : 1,
    sunrise: sunrise.toISOString(), sunset: sunset.toISOString(), moonrise: moonrise?.toISOString() ?? null, moonset: moonset?.toISOString() ?? null,
    moonLon: +sidereal(moonLon(sunrise), sunrise).toFixed(2), moonAge: +((sunrise.getTime() - nm.getTime()) / DAY_MS).toFixed(1), // sidereal degrees; days since new moon
    ...limbs,
    rahuKaal: slot(RAHU[weekday]), yamaganda: slot(YAMA[weekday]), gulika: slot(GULIKA[weekday]),
    abhijit: { from: istHm(new Date(noon - 24 * 60e3)), to: istHm(new Date(noon + 24 * 60e3)) },
  };
}
