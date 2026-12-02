// Renders the night-sky header art used by src/lib/email-templates.ts into public/email/<icon>-<tone>.jpg
// Centre objects: scripts/email-icons/<icon>.png (3D icons made with Codex CLI image_gen on a flat #16110C background).
// Usage: node scripts/render-email-art.mjs <emails.json from render-email-previews.ts>
import sharp from 'sharp';
import { readFileSync, mkdirSync } from 'node:fs';

const W = 1200, H = 520, cx = 600, cy = 270, NIGHT = '#16110C';
const GLOW = { brand: '#FF9F0A', info: '#F59E0B', success: '#2FBF6B', danger: '#E5252C' };

// Cut the 3D object out of its flat night background: alpha grows with distance from #16110C, faded outside the wheel.
async function object(icon, size = 430) {
  const data = await sharp(new URL(`./email-icons/${icon}.png`, import.meta.url).pathname).resize(size, size).removeAlpha().raw().toBuffer();
  const out = Buffer.alloc(size * size * 4), c = size / 2;
  for (let i = 0; i < size * size; i++) {
    const [r, g, b] = [data[i * 3], data[i * 3 + 1], data[i * 3 + 2]];
    const d = Math.max(Math.abs(r - 22), Math.abs(g - 17), Math.abs(b - 12));
    const edge = Math.min(1, Math.max(0, (c - Math.hypot(i % size - c, Math.floor(i / size) - c)) / 24));
    out.set([r, g, b, Math.round(255 * Math.min(1, Math.max(0, (d - 5) / 30)) * edge)], i * 4);
  }
  return sharp(out, { raw: { width: size, height: size, channels: 4 } }).png().toBuffer();
}
function rand(seed) { let s = [...seed].reduce((a, c) => a * 31 + c.charCodeAt(0) | 0, 7); return () => ((s = Math.imul(s ^ s >>> 15, 2246822507) ^ Math.imul(s ^ s >>> 13, 3266489909)) >>> 0) / 4294967296; }

function art(icon, tone) {
  const c2 = GLOW[tone], r = rand(icon + tone);
  const stars = Array.from({ length: 140 }, () => { const x = r() * W, y = r() * H, d = Math.hypot(x - cx, y - cy);
    return d < 120 ? '' : `<circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="${(0.6 + r() * 1.8).toFixed(2)}" fill="${r() < .15 ? '#FEBC0C' : '#FFF4DE'}" opacity="${(.25 + r() * .7).toFixed(2)}"/>`; }).join('');
  const sparkle = (x, y, s) => `<path d="M${x} ${y - s}C${x + s * .15} ${y - s * .15} ${x + s * .15} ${y - s * .15} ${x + s} ${y}C${x + s * .15} ${y + s * .15} ${x + s * .15} ${y + s * .15} ${x} ${y + s}C${x - s * .15} ${y + s * .15} ${x - s * .15} ${y + s * .15} ${x - s} ${y}C${x - s * .15} ${y - s * .15} ${x - s * .15} ${y - s * .15} ${x} ${y - s}Z" fill="#FEBC0C"/>`;
  const sparks = Array.from({ length: 5 }, () => { const a = r() * Math.PI * 2, d = 240 + r() * 300; return sparkle(cx + Math.cos(a) * d * 1.4, Math.max(40, Math.min(H - 60, cy + Math.sin(a) * d * .5)), 6 + r() * 9); }).join('');
  const ticks = Array.from({ length: 72 }, (_, i) => { const a = i / 72 * Math.PI * 2, l = i % 6 ? 8 : 16;
    return `<line x1="${cx + Math.cos(a) * 196}" y1="${cy + Math.sin(a) * 196}" x2="${cx + Math.cos(a) * (196 - l)}" y2="${cy + Math.sin(a) * (196 - l)}"/>`; }).join('');
  const spokes = Array.from({ length: 12 }, (_, i) => { const a = (i / 12 + 1 / 24) * Math.PI * 2;
    return `<line x1="${cx + Math.cos(a) * 128}" y1="${cy + Math.sin(a) * 128}" x2="${cx + Math.cos(a) * 172}" y2="${cy + Math.sin(a) * 172}"/><circle cx="${cx + Math.cos(a - Math.PI / 12) * 150}" cy="${cy + Math.sin(a - Math.PI / 12) * 150}" r="3" fill="#FEBC0C" stroke="none" opacity=".7"/>`; }).join('');
  const planet = (rad, ang, size, col) => `<circle cx="${cx + Math.cos(ang) * rad * 1.55}" cy="${cy + Math.sin(ang) * rad * .55}" r="${size}" fill="${col}"/>`;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
<defs><radialGradient id="glow" cx="50%" cy="52%" r="50%"><stop offset="0" stop-color="${c2}" stop-opacity=".55"/><stop offset=".45" stop-color="${c2}" stop-opacity=".12"/><stop offset="1" stop-color="${c2}" stop-opacity="0"/></radialGradient>
<linearGradient id="fade" x1="0" y1="0" x2="0" y2="1"><stop offset=".72" stop-color="${NIGHT}" stop-opacity="0"/><stop offset="1" stop-color="${NIGHT}"/></linearGradient></defs>
<rect width="${W}" height="${H}" fill="${NIGHT}"/>
<ellipse cx="${cx}" cy="${cy}" rx="560" ry="300" fill="url(#glow)"/>${stars}
<g fill="none" stroke="#FEBC0C" stroke-opacity=".16" stroke-width="1.5"><ellipse cx="${cx}" cy="${cy}" rx="440" ry="150"/><ellipse cx="${cx}" cy="${cy}" rx="330" ry="112" stroke-dasharray="2 9"/></g>
${planet(285, -0.5, 7, '#FEBC0C')}${planet(212, 2.6, 5, '#FFF4DE')}
<g fill="none" stroke="#FEBC0C" stroke-opacity=".38" stroke-width="1.5"><circle cx="${cx}" cy="${cy}" r="196"/><circle cx="${cx}" cy="${cy}" r="172"/><circle cx="${cx}" cy="${cy}" r="128"/>${ticks}${spokes}</g>
${sparks}
<rect width="${W}" height="${H}" fill="url(#fade)"/></svg>`;
}

// Combos the preview doesn't show but production can send (other order statuses, approve decisions, normal-priority tickets)
const EXTRA = ['receipt|brand', 'circle-check|success', 'package|brand', 'map-pin|brand', 'undo-2|success', 'user-check|success', 'life-buoy|info', 'bell|brand'];
const used = [...new Set([...EXTRA, ...[...readFileSync(process.argv[2], 'utf8').matchAll(/\/email\/([a-z0-9-]+)-(brand|success|danger|info)\.jpg/g)].map(m => `${m[1]}|${m[2]}`)])];
mkdirSync(new URL('../public/email/', import.meta.url), { recursive: true });
for (const k of used.filter(k => !process.env.ONLY || k.startsWith(process.env.ONLY))) { const [icon, tone] = k.split('|');
  await sharp(Buffer.from(art(icon, tone))).composite([{ input: await object(icon), left: cx - 215, top: cy - 215 }]).jpeg({ quality: 84, mozjpeg: true }).toFile(new URL(`../public/email/${icon}-${tone}.jpg`, import.meta.url).pathname); }
console.log(`${used.length} header images`);
