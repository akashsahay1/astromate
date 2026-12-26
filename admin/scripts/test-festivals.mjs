// Self-check: website festival rules (website/src/lib/panchang.ts) on our panchang vs published dates. Run: npx tsx scripts/test-festivals.mjs
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { panchang } from '../src/lib/vedic.ts';
const tmp = path.join(os.tmpdir(), `fest-${process.pid}.mts`);
fs.writeFileSync(tmp, fs.readFileSync(new URL('../../website/src/lib/panchang.ts', import.meta.url), 'utf8').replace(/import \{ API \}.*\n/, 'const API = "";\n'));
const { festivals } = await import(tmp); fs.unlinkSync(tmp);
const KNOWN = {
  'Gudi Padwa / Ugadi': ['2024-04-09', '2025-03-30', '2026-03-19'], 'Ram Navami': ['2024-04-17', '2025-04-06', '2026-03-26'],
  'Akshaya Tritiya': ['2024-05-10', '2025-04-30', '2026-04-19'], 'Hariyali Teej': ['2024-08-07', '2025-07-27', '2026-08-15'],
  Janmashtami: ['2024-08-26', '2025-08-15', '2026-09-04'], 'Navratri Begin': ['2024-10-03', '2025-09-22', '2026-10-11'],
  Dussehra: ['2024-10-12', '2025-10-02', '2026-10-20'], 'Karwa Chauth': ['2024-10-20', '2025-10-10', '2026-10-29'],
  Dhanteras: ['2024-10-29', '2025-10-18', '2026-11-06'], Diwali: ['2024-10-31', '2025-10-20', '2026-11-08'],
  'Govardhan Puja': ['2024-11-02', '2025-10-22', '2026-11-10'], 'Bhai Dooj': ['2024-11-03', '2025-10-23', '2026-11-11'],
  'Chhath Puja': ['2024-11-07', '2025-10-27', '2026-11-15'], 'Maha Shivaratri': ['2024-03-08', '2025-02-26', '2026-02-15'],
  'Holika Dahan': ['2024-03-24', '2025-03-13', '2026-03-03'], Holi: ['2024-03-25', '2025-03-14', '2026-03-04', '2027-03-22'],
};
const got = {}; let prev = panchang('2023-12-31', 28.6139, 77.209);
for (let t = Date.UTC(2024, 0, 1); t < Date.UTC(2028, 0, 1); t += 864e5) {
  const p = panchang(new Date(t).toISOString().slice(0, 10), 28.6139, 77.209);
  for (const f of festivals(p, prev)) (got[f] ??= []).push(p.date);
  prev = p;
}
let bad = 0;
for (const [f, want] of Object.entries(KNOWN)) {
  const g = (got[f] || []).filter(d => d < '2027' || f === 'Holi');
  if (g.join() !== want.join()) { bad++; console.log('DIFF', f, 'got', g.join(' '), '| published', want.join(' ')); }
}
console.log(bad ? `${bad} differ` : `festivals ok (${Object.keys(KNOWN).length} festivals, 2024–2026)`, '| Ekadashi per year', (got['Ekadashi Vrat'] || []).length / 4);
process.exitCode = bad ? 1 : 0;
