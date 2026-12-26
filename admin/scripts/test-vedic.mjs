// Self-check for src/lib/vedic.ts against known charts/panchang. Run: npx tsx scripts/test-vedic.mjs
import assert from 'node:assert/strict';
import { kundli, panchang, istToUtc } from '../src/lib/vedic.ts';
// Gandhi ji: 2 Oct 1869, 07:12 LMT Porbandar (69.63°E = UT+4:38.5 → 08:03 IST) → Libra lagna, Sun Virgo, Moon Cancer (Ashlesha), Mercury dasha at birth
const g = kundli(istToUtc('1869-10-02', '08:03'), 21.6417, 69.6293), p = n => g.planets.find(x => x.name === n);
assert.equal(p('Lagna').rashi, 'Libra'); assert.equal(p('Sun').rashi, 'Virgo'); assert.equal(p('Moon').rashi, 'Cancer');
assert.equal(p('Moon').nakshatra, 'Ashlesha'); assert.equal(p('Jupiter').rashi, 'Aries'); assert.equal(p('Saturn').rashi, 'Scorpio');
assert.equal(g.dasha[0].lord, 'Mercury'); assert.equal(p('Mars').house, 1); assert.equal(g.mangalDosha.present, true);
// Panchang, New Delhi 12 Dec 2026: Shukla Tritiya (index 2) at sunrise, Saturday, Margashirsha (8), VS 2083
const d = panchang('2026-12-12', 28.6139, 77.209);
assert.equal(d.tithi.index, 2); assert.equal(d.weekday, 6); assert.equal(d.masa, 8); assert.equal(d.samvat, 2083); assert.equal(d.nakshatra.index, 20);
assert.equal(d.rahuKaal.from, '09:39');
// Diwali 2026 is 8 Nov: Amavasya (29) of Kartika… amanta month before the new moon is Ashwina (6), matching the app's festival rule
const dw = panchang('2026-11-08', 28.6139, 77.209); assert.equal(dw.tithi.next === 29 || dw.tithi.index === 29, true); assert.equal(dw.masa, 6);
// The client's own sample chart (WhatsApp 2026-12-19): 16 Mar 2019, Mercury retrograde. Degrees within half a degree.
const c = kundli(istToUtc('2019-03-16', '12:30'), 23.34, 85.31), q = n => c.planets.find(x => x.name === n);
for (const [n, rashi, deg, nak, pada] of [['Sun', 'Pisces', 1.28, 'Purva Bhadrapada', 4], ['Mars', 'Aries', 25.92, 'Bharani', 4], ['Mercury', 'Aquarius', 28.87, 'Purva Bhadrapada', 3],
  ['Jupiter', 'Scorpio', 29.28, 'Jyeshtha', 4], ['Venus', 'Capricorn', 23.25, 'Shravana', 4], ['Saturn', 'Sagittarius', 24.82, 'Purva Ashadha', 4], ['Rahu', 'Gemini', 29.5, 'Punarvasu', 3], ['Ketu', 'Sagittarius', 29.5, 'Uttara Ashadha', 1]]) {
  console.log(n, q(n).rashi, q(n).deg.toFixed(2), 'sample', deg, q(n).nakshatra, q(n).pada, q(n).retro ? 'retro' : '');
  assert.equal(q(n).rashi, rashi); assert.ok(Math.abs(q(n).deg - deg) < 0.5, n); assert.equal(q(n).nakshatra, nak); assert.equal(q(n).pada, pada);
}
assert.equal(q('Mercury').retro, true); assert.equal(q('Jupiter').retro, false); assert.equal(q('Lagna').rashi, 'Gemini'); assert.equal(q('Moon').rashi, 'Gemini');
console.log('vedic ok', p('Lagna').deg.toFixed(1), d.sunrise, dw.tithi);
