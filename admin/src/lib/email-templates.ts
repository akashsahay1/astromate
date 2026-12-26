// Every Astromate email, built from one small table-based kit (works in Gmail, Outlook, Apple Mail).
// Pure functions, no imports: scripts/render-email-previews.ts renders them for the design preview.

export type Mail = { subject: string; html: string; text: string };
type Tone = 'brand' | 'success' | 'danger' | 'info';
type Row = [string, string | number | null | undefined];

const env = (k: string) => (typeof process !== 'undefined' ? process.env[k] : undefined);
export const SITE = () => env('FRONTEND_URL') || 'https://astromate.online';
export const ADMIN = () => env('NEXTAUTH_URL') || 'https://admin.astromate.online';
const ASSETS = () => env('EMAIL_ASSET_URL') || 'https://admin.astromate.online';
const SUPPORT = 'support@astromate.online';

export const esc = (v: unknown) => String(v ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));
const rupees = (n: unknown) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;
const when = (d?: unknown) => new Date((d as string) || Date.now()).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Kolkata' });
const roleName = (t?: string) => (t === 'pandit' ? 'pandit' : t === 'merch' ? 'seller' : t === 'customer' ? 'customer' : 'astrologer');
const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);

// ---- design tokens: night-sky hero (brand), warm paper body; yellow / red accents, green only for status ----
const C = { ink: '#1A1A1A', body: '#4A453E', soft: '#8A847A', bg: '#F2ECE0', line: '#ECE5D6', paper: '#FBF8F2', yellow: '#FEBC0C', ySoft: '#FFF5D6', red: '#DB0007', rSoft: '#FFF0EE', green: '#1E8C4E', gSoft: '#E9F6EE', night: '#16110C', moon: '#F6EEDF', dusk: '#C9BCA6' };
const FONT = "'Poppins','Helvetica Neue',Helvetica,Arial,sans-serif";
const TONE: Record<Tone, [string, string]> = { brand: [C.ySoft, C.ink], success: [C.gSoft, C.green], danger: [C.rSoft, C.red], info: [C.ySoft, '#A35200'] };
const HERO = '<!--/hero-->';

// ---- kit ----
export function layout(o: { title: string; preheader: string; body: string; admin?: boolean }): string {
  const [top, main] = o.body.includes(HERO) ? o.body.split(HERO) : ['', o.body];
  const link = (href: string, t: string) => `<a href="${href}" style="color:${C.body};text-decoration:none;font-weight:600">${t}</a>`;
  const foot = o.admin
    ? `You're receiving this as an Astromate admin.<br>${link(ADMIN(), 'Open admin panel')}`
    : `${link(SITE(), 'astromate.online')} &nbsp;&middot;&nbsp; ${link(`${SITE()}/contact`, 'Help')} &nbsp;&middot;&nbsp; ${link(`${SITE()}/privacy-policy`, 'Privacy')} &nbsp;&middot;&nbsp; ${link(`${SITE()}/terms-of-service`, 'Terms')}<br>
Questions? Write to <a href="mailto:${SUPPORT}" style="color:${C.soft}">${SUPPORT}</a>`;
  return `<!DOCTYPE html><html lang="en" xmlns:v="urn:schemas-microsoft-com:vml"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="x-apple-disable-message-reformatting"><meta name="format-detection" content="telephone=no,date=no,address=no,email=no">
<meta name="color-scheme" content="light"><meta name="supported-color-schemes" content="light">
<title>${esc(o.title)}</title>
<!--[if mso]><style>*{font-family:Arial,Helvetica,sans-serif!important}</style><![endif]-->
<link href="https://fonts.googleapis.com/css2?family=Poppins:wght@400;500;600;700&display=swap" rel="stylesheet">
<style>
body{margin:0;padding:0;background:${C.bg};-webkit-text-size-adjust:100%}table{border-collapse:collapse}img{border:0;outline:none;display:block}a{color:${C.red}}
@media (max-width:620px){.wrap{width:100%!important}.px{padding-left:24px!important;padding-right:24px!important}
.h1{font-size:25px!important;line-height:32px!important}.btn,.btn td{width:100%!important}.btn a{display:block!important}
.kv td{display:block!important;width:100%!important;box-sizing:border-box!important;text-align:left!important}.kv .k{padding:14px 18px 0!important}.kv .v{padding:2px 18px 14px!important;border-top:0!important}
.code{font-size:32px!important;letter-spacing:10px!important}}
</style></head>
<body style="margin:0;padding:0;background:${C.bg}">
<div style="display:none;max-height:0;max-width:0;overflow:hidden;opacity:0;mso-hide:all">${esc(o.preheader)}&#8199;&#65279;&#847;&#8199;&#65279;&#847;&#8199;&#65279;&#847;&#8199;&#65279;&#847;</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:${C.bg}"><tr><td align="center" style="padding:32px 12px 40px">
<table role="presentation" class="wrap" width="600" cellpadding="0" cellspacing="0" style="width:600px;max-width:600px;border-radius:24px;overflow:hidden;box-shadow:0 18px 50px rgba(60,40,10,.12)">
<tr><td bgcolor="${C.night}" style="background:${C.night}">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr>
<td class="px" style="padding:26px 40px 0"><a href="${SITE()}" style="text-decoration:none"><table role="presentation" cellpadding="0" cellspacing="0"><tr>
<td style="vertical-align:middle;padding-right:10px"><img src="${ASSETS()}/logo-mark.png" width="34" height="26" alt=""></td>
<td style="vertical-align:middle;font-family:${FONT};font-size:19px;font-weight:700;color:#ffffff;letter-spacing:-0.2px">Astromate</td></tr></table></a></td>
${o.admin ? `<td class="px" align="right" style="padding:26px 40px 0;vertical-align:middle"><span style="display:inline-block;background:${C.yellow};color:${C.ink};font-family:${FONT};font-size:11px;font-weight:700;letter-spacing:.8px;text-transform:uppercase;padding:5px 11px;border-radius:999px">Admin</span></td>` : ''}
</tr></table>
${top}
</td></tr>
<tr><td bgcolor="#ffffff" class="px" style="background:#ffffff;padding:36px 44px 44px;font-family:${FONT};color:${C.body};font-size:15px;line-height:25px">
${first(main.trim())}
</td></tr>
<tr><td bgcolor="${C.paper}" class="px" align="center" style="background:${C.paper};border-top:1px solid ${C.line};padding:26px 40px 28px;font-family:${FONT};font-size:12px;line-height:21px;color:${C.soft}">
<img src="${ASSETS()}/logo-mark.png" width="26" height="20" alt="" style="margin:0 auto 10px">
${foot}<br><span style="color:#B3AC9F">&copy; ${new Date().getFullYear()} Astromate &middot; Verified astrologers, any time</span></td></tr>
</table></td></tr></table></body></html>`;
}

/** Night-sky header: illustrated art (public/email/<icon>-<tone>.jpg, from scripts/render-email-art.mjs), then title. */
export function hero(o: { tone?: Tone; icon: string; eyebrow?: string; title: string; lead?: string }): string {
  const lead = (o.lead || '').replace(/color:#1A1A1A/g, 'color:#ffffff');
  return `<img src="${ASSETS()}/email/${o.icon}-${o.tone || 'brand'}.jpg" width="600" alt="" style="display:block;width:100%;max-width:600px;height:auto">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td class="px" align="center" style="padding:0 48px 40px;font-family:${FONT}">
${o.eyebrow ? `<p style="margin:0 0 10px;font-size:12px;line-height:16px;font-weight:600;letter-spacing:1.6px;text-transform:uppercase;color:${C.yellow}">${o.eyebrow}</p>` : ''}
<h1 class="h1" style="margin:0;font-family:${FONT};font-size:30px;line-height:38px;font-weight:700;color:#ffffff;letter-spacing:-0.4px">${o.title}</h1>
${lead ? `<p style="margin:14px 0 0;font-size:15px;line-height:24px;color:${C.dusk}">${lead}</p>` : ''}
</td></tr></table>${HERO}`;
}
export const p = (html: string, mt = 16) => `<p style="margin:${mt}px 0 0;font-size:15px;line-height:25px;color:${C.body}">${html}</p>`;
export const note = (html: string) => `<p style="margin:24px 0 0;font-size:13px;line-height:20px;color:${C.soft}">${html}</p>`;
export const h2 = (t: string) => `<p style="margin:32px 0 0;font-size:12px;line-height:16px;font-weight:600;letter-spacing:1.4px;text-transform:uppercase;color:${C.soft}">${t}</p>`;
const first = (html: string) => html.replace(/margin(?:-top)?:\d+px(?: 0 0)?/, 'margin:0'); // body starts flush under the hero

export function button(label: string, url: string, secondary = false): string {
  return `<table role="presentation" class="btn" cellpadding="0" cellspacing="0" style="margin-top:30px;border-collapse:separate"><tr><td align="center" bgcolor="${secondary ? '#ffffff' : C.red}" style="border-radius:14px;background:${secondary ? '#ffffff' : C.red};${secondary ? `border:1.5px solid ${C.ink};` : 'box-shadow:0 6px 16px rgba(219,0,7,.25);'}padding:15px 34px">
<a href="${url}" style="display:inline-block;font-family:${FONT};font-size:15px;font-weight:600;line-height:20px;color:${secondary ? C.ink : '#ffffff'};text-decoration:none">${label}&nbsp;&nbsp;&rarr;</a></td></tr></table>`;
}

/** Label / value rows in a soft card. Values are escaped. */
export function details(rows: Row[], mt = 24): string {
  const r = rows.filter(([, v]) => v !== undefined && v !== null && v !== '');
  return `<table role="presentation" class="kv" width="100%" cellpadding="0" cellspacing="0" style="margin-top:${mt}px;background:${C.paper};border-radius:16px">
${r.map(([k, v], i) => `<tr><td class="k" width="40%" style="padding:14px 20px;${i ? `border-top:1px solid ${C.line};` : ''}font-size:13px;line-height:20px;color:${C.soft};vertical-align:top">${k}</td>
<td class="v" style="padding:14px 20px;${i ? `border-top:1px solid ${C.line};` : ''}font-size:14px;line-height:20px;color:${C.ink};font-weight:600;text-align:right;vertical-align:top">${esc(v)}</td></tr>`).join('')}</table>`;
}

export function callout(tone: Tone, title: string, html: string): string {
  const [bg, fg] = TONE[tone];
  const dot = tone === 'brand' || tone === 'info' ? C.yellow : fg;
  return `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin-top:24px"><tr><td style="background:${bg};border-radius:16px;padding:18px 20px">
<p style="margin:0;font-size:14px;line-height:20px;font-weight:700;color:${tone === 'brand' || tone === 'info' ? C.ink : fg}"><span style="color:${dot};font-size:16px">&#9679;</span>&nbsp; ${title}</p>
<p style="margin:6px 0 0;font-size:14px;line-height:22px;color:${C.body}">${html}</p></td></tr></table>`;
}

export function steps(items: [string, string][]): string {
  return `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin-top:8px">${items.map(([t, d], i) => `<tr>
<td width="48" valign="top" style="padding:16px 0 0"><table role="presentation" cellpadding="0" cellspacing="0"><tr><td align="center" width="32" height="32" style="width:32px;height:32px;border-radius:10px;background:${C.night};color:${C.yellow};font-size:14px;font-weight:700;line-height:32px">${i + 1}</td></tr></table></td>
<td valign="top" style="padding:16px 0 0"><p style="margin:0;font-size:15px;line-height:22px;font-weight:600;color:${C.ink}">${t}</p><p style="margin:3px 0 0;font-size:14px;line-height:22px;color:${C.body}">${d}</p></td></tr>`).join('')}</table>`;
}

export const code = (otp: string) => `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin-top:0;border-collapse:separate"><tr><td align="center" style="background:${C.paper};border:1px solid ${C.line};border-radius:18px;padding:26px 10px">
<p style="margin:0 0 8px;font-size:12px;letter-spacing:1.4px;text-transform:uppercase;color:${C.soft};font-weight:600">Your code</p>
<span class="code" style="font-family:${FONT};font-size:40px;line-height:44px;font-weight:700;letter-spacing:14px;color:${C.ink}">${esc(otp)}</span></td></tr></table>`;

type Item = { product_name?: string; name?: string; quantity?: number; price?: number; total_price?: number };
export function itemsTable(items: Item[], totals: Row[] = []): string {
  const line = (i: Item) => Number(i.total_price ?? Number(i.price || 0) * Number(i.quantity || 1));
  const t = totals.filter(([, v]) => v !== undefined && v !== null);
  return `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin-top:10px">
${items.map(i => `<tr><td style="padding:14px 0;border-bottom:1px solid ${C.line};font-size:15px;line-height:21px;color:${C.ink};font-weight:500">${esc(i.product_name || i.name)}<br><span style="color:${C.soft};font-size:13px;font-weight:400">Qty ${Number(i.quantity || 1)}</span></td>
<td align="right" style="padding:14px 0;border-bottom:1px solid ${C.line};font-size:15px;line-height:21px;color:${C.ink};font-weight:600;white-space:nowrap">${rupees(line(i))}</td></tr>`).join('')}
${t.map(([k, v], n) => { const last = n === t.length - 1; const s = `padding:${last ? '12px 0 0' : n ? '4px 0 0' : '14px 0 0'};font-size:${last ? 17 : 14}px;line-height:22px;color:${last ? C.ink : C.soft};font-weight:${last ? 700 : 400}`;
    return `<tr><td style="${s}">${k}</td><td align="right" style="${s};white-space:nowrap">${esc(v)}</td></tr>`; }).join('')}</table>`;
}

const signoff = p(`Warm regards,<br><strong style="color:${C.ink}">Team Astromate</strong>`, 28);
const mail = (subject: string, preheader: string, body: string, text: string, admin = false): Mail =>
  ({ subject, html: layout({ title: subject, preheader, body, admin }), text: text.replace(/\n{3,}/g, '\n\n').trim() });

// =====================================================================================
// Account & security
// =====================================================================================

export function otpEmail(otp: string): Mail {
  return mail('Your Astromate verification code', `Your code is ${otp}. It expires in 10 minutes.`,
    hero({ icon: 'key-round', title: 'Your verification code', lead: 'Enter this code in Astromate to continue.' }) + code(otp)
    + p('The code expires in <strong>10 minutes</strong>.') + note('Didn’t ask for this? You can ignore this email. Never share this code with anyone, including Astromate staff.'),
    `Your Astromate verification code is ${otp}. It expires in 10 minutes. Never share it with anyone.`);
}

export function passwordResetEmail(name: string, link: string): Mail {
  return mail('Reset your Astromate password', 'Use this link within 1 hour to choose a new password.',
    hero({ icon: 'lock-keyhole', title: 'Reset your password', lead: `Hi ${esc(name || 'there')}, we got a request to reset your Astromate password. The link below works for <strong>1 hour</strong>.` })
    + button('Choose a new password', link)
    + note(`Button not working? Paste this link into your browser:<br><a href="${link}" style="color:${C.red};word-break:break-all">${esc(link)}</a>`)
    + note('Didn’t ask for this? Ignore this email — your password stays the same.'),
    `Hi ${name}, reset your Astromate password (link valid for 1 hour): ${link}\nIf you didn't ask for this, ignore this email.`);
}

export function passwordChangedEmail(name: string, at?: Date): Mail {
  return mail('Your Astromate password was changed', 'If this wasn’t you, contact us right away.',
    hero({ icon: 'shield-check', tone: 'success', title: 'Your password was changed', lead: `Hi ${esc(name || 'there')}, the password for your Astromate account was changed on <strong>${when(at)}</strong>.` })
    + callout('danger', 'Wasn’t you?', `Reset your password from the app right away and write to <a href="mailto:${SUPPORT}" style="color:${C.red}">${SUPPORT}</a> so we can secure your account.`),
    `Hi ${name}, your Astromate password was changed on ${when(at)}. If this wasn't you, reset it now and email ${SUPPORT}.`);
}

export function accountClosedEmail(name: string, reason: string): Mail {
  return mail('Your Astromate account has been closed', 'Your account was closed by our team.',
    hero({ icon: 'user-x', tone: 'danger', title: 'Your account has been closed', lead: `Hello ${esc(name || 'there')}, your Astromate account has been closed by our team.` })
    + details([['Reason', reason]])
    + p(`If you think this is a mistake, reply to this email or write to <a href="mailto:${SUPPORT}" style="color:${C.red}">${SUPPORT}</a>.`) + signoff,
    `Hello ${name}, your Astromate account has been closed by our team. Reason: ${reason}. If you think this is a mistake, write to ${SUPPORT}.`);
}

// =====================================================================================
// Sign-up journey (customer / astrologer / pandit / seller)
// =====================================================================================

export function welcomeEmail(u: { name: string; user_type: string }): Mail {
  const role = roleName(u.user_type);
  const n = esc(u.name);
  if (role === 'customer') {
    return mail(`Welcome to Astromate, ${u.name}!`, 'Talk to verified astrologers by chat or call, any time.',
      hero({ icon: 'sparkles', title: `Welcome to Astromate, ${n}!`, lead: 'Your account is ready. Here’s how to get guidance in a few minutes.' })
      + steps([['Pick an astrologer', 'Browse verified experts by skill, language, rating and price per minute.'],
        ['Add money to your wallet', 'Top up any amount. You only pay for the minutes you talk.'],
        ['Chat or call', 'Start a private one-on-one session whenever you need it.']])
      + callout('brand', 'Free tools inside', 'Your free Kundli, Kundli matching, daily horoscope and Panchang are waiting in the app.')
      + button('Open Astromate', SITE()) + signoff,
      `Welcome to Astromate, ${u.name}! Pick a verified astrologer, add money to your wallet and chat or call any time. ${SITE()}`);
  }
  const what: { lead: string; steps: [string, string][] } = role === 'seller'
    ? { lead: 'Thanks for registering as a seller. Finish your shop profile so our team can approve you.',
        steps: [['Complete your seller profile', 'Business name, address, PAN and bank details for payouts.'] as [string, string],
          ['Our team reviews it', 'Usually within 1–2 working days. We’ll email you the result.'],
          ['Add your products', 'Once approved, list products from the app. Each one is checked before it goes live.']] }
    : { lead: `Thanks for joining as ${role === 'pandit' ? 'a pandit' : 'an astrologer'}. Finish your profile so our team can review and approve you.`,
        steps: [['Complete your profile', role === 'pandit' ? 'Add your photo, the pujas you perform, languages, experience and bank details.' : 'Add your photo, skills, languages, experience, per-minute rates and bank details.'] as [string, string],
          ['Submit it for review', 'Our team checks every profile, usually within 1–2 working days.'],
          [role === 'pandit' ? 'Start receiving bookings' : 'Go online and earn', role === 'pandit' ? 'Once approved, puja and mantra bookings are assigned to you in the app.' : 'Once approved, switch online in the app and customers can chat or call you.']] };
  return mail(`Welcome to Astromate, ${u.name}!`, what.lead,
    hero({ icon: 'sparkles', eyebrow: `${cap(role)} account`, title: `Welcome, ${n}!`, lead: what.lead }) + h2('What happens next') + steps(what.steps)
    + p('Open the Astromate app and sign in to continue.', 24) + signoff,
    `Welcome to Astromate, ${u.name}! ${what.lead}\n${what.steps.map(([t, d], i) => `${i + 1}. ${t}: ${d}`).join('\n')}`);
}

/** NEW: sent to the expert / seller the moment their completed profile goes to the review queue. */
export function profileSubmittedEmail(u: { name: string; user_type: string }, resubmitted = false): Mail {
  const role = roleName(u.user_type);
  return mail(`We've received your ${role} profile`, 'Our team is reviewing it. We’ll email you the result.',
    hero({ icon: 'hourglass', tone: 'brand', eyebrow: resubmitted ? 'Resubmitted' : 'Under review', title: `Thanks, ${esc(u.name)} — your profile is with our team`,
      lead: `We've received your ${role} profile${resubmitted ? ' with your changes' : ''}. Our team reviews every profile by hand, usually within <strong>1–2 working days</strong>.` })
    + callout('info', 'While you wait', role === 'seller' ? 'You can’t add products until you’re approved. You can still view your details in the app.'
      : 'Some profile details are locked during review. We’ll email you as soon as there’s a decision.')
    + signoff,
    `Hi ${u.name}, we've received your ${role} profile. Our team usually reviews it within 1-2 working days and will email you the result.`);
}

export function expertDecisionEmail(u: { name: string; user_type?: string }, status: 'verified' | 'rejected', reason?: string): Mail {
  const role = roleName(u.user_type);
  const ok = status === 'verified';
  const n = esc(u.name);
  if (ok) {
    const s: [string, string][] = role === 'seller'
      ? [['Add your first product', 'Upload photos, price and stock from the app.'], ['We check each product', 'Approved products appear in the Astromate shop.'], ['Ship your orders', 'You’ll get an email and app alert for every new order.']]
      : role === 'pandit'
        ? [['Keep your profile up to date', 'Your pujas, languages and availability.'], ['Get bookings', 'Puja and mantra jaap bookings are assigned to you in the app.'], ['Get paid', 'Your earnings are paid out to your bank account.']]
        : [['Go online', 'Switch the online toggle in the app to appear in the Call and Chat lists.'], ['Take sessions', 'Customers can chat or call you; you earn for every minute.'], ['Track your earnings', 'See sessions and payouts in your dashboard.']];
    return mail(`You're approved — welcome to Astromate!`, `Your ${role} account is live.`,
      hero({ icon: 'badge-check', tone: 'success', eyebrow: `${cap(role)} approved`, title: `Congratulations, ${n}!`, lead: `Your ${role} account has been approved. You're now part of Astromate.` })
      + h2('Get started') + steps(s) + p('Open the Astromate app to begin.', 24) + signoff,
      `Congratulations ${u.name}! Your Astromate ${role} account has been approved. Open the app to get started.`);
  }
  return mail(`Your ${role} application needs changes`, 'See what to fix and resubmit from the app.',
    hero({ icon: 'file-pen-line', tone: 'danger', eyebrow: 'Application update', title: `Your ${role} profile wasn't approved yet`, lead: `Hi ${n}, our team reviewed your profile and it needs a few changes before we can approve it.` })
    + (reason ? callout('danger', 'What to fix', esc(reason)) : '')
    + steps([['Open the Astromate app', 'Your profile is unlocked for editing.'], ['Make the changes', 'Update the details mentioned above.'], ['Submit again', 'We’ll review it again and email you.']])
    + p(`Questions? Write to <a href="mailto:${SUPPORT}" style="color:${C.red}">${SUPPORT}</a>.`, 24) + signoff,
    `Hi ${u.name}, your Astromate ${role} profile wasn't approved yet.${reason ? ` What to fix: ${reason}.` : ''} Update it in the app and submit again.`);
}

export function productReviewEmail(seller: { name: string }, product: { name: string }, status: 'approved' | 'rejected', reason?: string): Mail {
  const ok = status === 'approved';
  return mail(`Product ${ok ? 'approved' : 'not approved'}: ${product.name}`, ok ? 'It’s now live in the Astromate shop.' : 'See what to change and submit it again.',
    hero({ icon: ok ? 'package-check' : 'package-x', tone: ok ? 'success' : 'danger', eyebrow: 'Product review', title: ok ? 'Your product is live' : 'Your product wasn’t approved',
      lead: `Hi ${esc(seller.name)}, <strong style="color:${C.ink}">${esc(product.name)}</strong> ${ok ? 'has been approved and is now visible in the Astromate shop.' : 'was reviewed by our team and wasn’t approved.'}` })
    + (!ok && reason ? callout('danger', 'Reason', esc(reason)) + p('Edit the product in the app and submit it again.') : '') + signoff,
    `${product.name} ${ok ? 'has been approved and is now live in the Astromate shop.' : `was not approved.${reason ? ` Reason: ${reason}.` : ''} Edit it in the app to submit it again.`}`);
}

// =====================================================================================
// Money, orders & bookings (customer / seller / expert)
// =====================================================================================

/** NEW: Razorpay wallet top-up receipt. */
export function walletRechargedEmail(o: { name: string; amount: number; balance?: number; transactionId: string; at?: Date; gst?: Gst & { total_amount?: number } }): Mail {
  const paid = o.gst?.gst_mode === 'exclusive' ? [['Added to wallet', rupees(o.amount)], gstRow(o.gst), ['Total paid', rupees(o.gst.total_amount ?? o.amount)]] as [string, string | undefined][] : [['Amount', rupees(o.amount)]] as [string, string | undefined][];
  return mail(`${rupees(o.amount)} added to your Astromate wallet`, `Payment received. Transaction ${o.transactionId}.`,
    hero({ icon: 'wallet', tone: 'success', eyebrow: 'Payment received', title: `${rupees(o.amount)} added to your wallet`, lead: `Hi ${esc(o.name)}, your payment was successful.` })
    + details([...paid, ['New balance', o.balance !== undefined ? rupees(o.balance) : undefined], ['Transaction ID', o.transactionId], ['Date', when(o.at)], ['Paid via', 'Razorpay']])
    + button('Talk to an astrologer', SITE()) + note('Keep this email as your receipt.'),
    `${rupees(o.amount)} added to your Astromate wallet. Transaction ${o.transactionId}, ${when(o.at)}.`);
}

type Addr = { full_name?: string; phone_number?: string; address_line_1?: string; address_line_2?: string; city?: string; state?: string; postal_code?: string };
const addr = (a?: Addr) => a ? [a.full_name, a.address_line_1, a.address_line_2, [a.city, a.state].filter(Boolean).join(', ') + (a.postal_code ? ` - ${a.postal_code}` : '')].filter(Boolean).map(esc).join('<br>') : '';
/** The GST line of a receipt (lib/gst.ts): added on top ("GST (18%) ₹18"), paid at wallet recharge, or, for old records, included. */
type Gst = { gst_rate?: number; gst_amount?: number; gst_mode?: string };
const gstRow = (g?: Gst): [string, string | undefined] =>
  g?.gst_mode === 'exclusive' ? [`GST (${g.gst_rate}%)`, rupees(g.gst_amount ?? 0)]
  : g?.gst_mode === 'wallet' ? ['GST', 'Paid at wallet recharge']
  : [`Includes GST (${g?.gst_rate ?? 18}%)`, g?.gst_amount ? rupees(g.gst_amount) : undefined];
type Order = { gst_mode?: string; gst_rate?: number; order_number: string; items: Item[]; subtotal?: number; shipping_cost?: number; tax_amount?: number; total_amount: number; payment_method?: string; shipping_address?: Addr; created_at?: Date | string };

/** GST added on top goes above the total; included GST (old orders) stays under it. */
const gstThenTotal = (o: Order, label: string): [string, string | undefined][] => {
  const g = gstRow({ gst_mode: o.gst_mode, gst_rate: o.gst_rate, gst_amount: o.tax_amount });
  return o.gst_mode === 'exclusive' ? [g, [label, rupees(o.total_amount)]] : [[label, rupees(o.total_amount)], g];
};

/** NEW (server-side; replaces the app-triggered one): sent when a shop order is paid. */
export function orderConfirmedEmail(name: string, o: Order): Mail {
  return mail(`Order confirmed — #${o.order_number}`, `Thanks for your order of ${rupees(o.total_amount)}.`,
    hero({ icon: 'shopping-bag', tone: 'success', eyebrow: `Order #${esc(o.order_number)}`, title: 'Thank you, your order is confirmed', lead: `Hi ${esc(name)}, we've received your payment and the seller is preparing your order.` })
    + h2('Your items') + itemsTable(o.items, [['Subtotal', o.subtotal !== undefined ? rupees(o.subtotal) : undefined], ['Shipping', o.shipping_cost ? rupees(o.shipping_cost) : (o.shipping_cost === 0 ? 'Free' : undefined)], ...gstThenTotal(o, 'Total paid')])
    + (o.shipping_address ? h2('Delivering to') + p(addr(o.shipping_address), 10) : '')
    + p('We’ll email you again when it ships. You can track it any time in the app under <strong>My orders</strong>.', 24) + signoff,
    `Order #${o.order_number} confirmed. Total paid ${rupees(o.total_amount)}.\n${o.items.map(i => `- ${i.product_name || i.name} x${i.quantity}`).join('\n')}`);
}

const ORDER_STATUS: Record<string, [Tone, string, string, string]> = {
  pending: ['brand', 'We’ve received your order', 'It’s waiting to be confirmed.', 'receipt'],
  confirmed: ['success', 'Your order is confirmed', 'The seller will pack it soon.', 'circle-check'],
  processing: ['brand', 'Your order is being packed', 'It’ll be on its way shortly.', 'package'],
  shipped: ['brand', 'Your order is on its way', 'It usually arrives in 3–5 working days.', 'truck'],
  out_for_delivery: ['brand', 'Out for delivery today', 'Keep your phone handy for the delivery partner.', 'map-pin'],
  delivered: ['success', 'Your order was delivered', 'We hope you love it. Thank you for shopping with Astromate.', 'package-check'],
  cancelled: ['danger', 'Your order was cancelled', 'Any amount paid will be refunded to your original payment method or wallet.', 'circle-x'],
  refunded: ['success', 'Your refund is done', 'The amount has been refunded.', 'undo-2'],
};
export function orderStatusEmail(o: { customerName: string; orderNumber: string; newStatus: string; orderDate: string; totalAmount: number; trackingNumber?: string; items: Item[] }): Mail {
  const [tone, title, lead, icon] = ORDER_STATUS[o.newStatus] || ['brand', `Order ${o.newStatus}`, 'Your order status has changed.', 'package'];
  return mail(`${title} — #${o.orderNumber}`, lead,
    hero({ icon: icon, tone, eyebrow: `Order #${esc(o.orderNumber)}`, title, lead: `Hi ${esc(o.customerName)}, ${lead.charAt(0).toLowerCase()}${lead.slice(1)}` })
    + details([['Status', cap(o.newStatus.replace(/_/g, ' '))], ['Tracking number', o.trackingNumber], ['Ordered on', o.orderDate], ['Total', rupees(o.totalAmount)]])
    + h2('Items') + itemsTable(o.items) + signoff,
    `Order #${o.orderNumber}: ${title}. ${lead}${o.trackingNumber ? ` Tracking: ${o.trackingNumber}.` : ''}`);
}

/** Seller: items from a newly paid order that they need to ship. */
export function sellerNewOrderEmail(o: { sellerName: string; orderNumber: string; items: Item[]; city?: string }): Mail {
  const total = o.items.reduce((s, i) => s + Number(i.total_price ?? Number(i.price || 0) * Number(i.quantity || 1)), 0);
  return mail(`New order #${o.orderNumber} — ${o.items.length} item${o.items.length > 1 ? 's' : ''} to ship`, `${rupees(total)} order${o.city ? ` to ${o.city}` : ''}. Ship it from the app.`,
    hero({ icon: 'package', tone: 'success', eyebrow: `Order #${esc(o.orderNumber)}`, title: 'You have a new order', lead: `Hi ${esc(o.sellerName)}, a customer${o.city ? ` in ${esc(o.city)}` : ''} just paid for your product${o.items.length > 1 ? 's' : ''}.` })
    + h2('To ship') + itemsTable(o.items, [['Your total', rupees(total)]])
    + callout('info', 'Next step', 'Pack the items and mark them as shipped in the app with the tracking number.') + signoff,
    `New order #${o.orderNumber}: ${o.items.map(i => `${i.product_name || i.name} x${i.quantity}`).join(', ')}. Ship it from the Astromate app.`);
}

type Booking = Gst & { booking_id: string; booking_type: string; service_name: string; scheduled_at: Date | string; amount: number; payment_status?: string; address?: string; location?: string; assigned_name?: string; customer_name?: string; notes?: string };
const bookingKind = (t: string) => (t === 'mantra' ? 'mantra jaap' : t);

/** NEW: customer booked a puja / mantra jaap / consultation. */
export function bookingConfirmedEmail(name: string, b: Booking): Mail {
  const paid = b.payment_status === 'paid';
  const who = b.booking_type === 'consultation' ? 'an astrologer' : 'a pandit';
  return mail(`Booking ${b.booking_id} received — ${b.service_name}`, `We'll assign ${who} and confirm shortly.`,
    hero({ icon: 'calendar-check', tone: 'success', eyebrow: `${cap(bookingKind(b.booking_type))} booking`, title: 'Your booking is received', lead: `Hi ${esc(name)}, thank you for booking <strong style="color:${C.ink}">${esc(b.service_name)}</strong>. We'll assign ${who} and let you know.` })
    + details([['Booking ID', b.booking_id], ['Service', b.service_name], ['Date & time', when(b.scheduled_at)], ['Place', b.address || b.location], ['Amount', rupees(b.amount)], gstRow(b), ['Payment', paid ? 'Paid from wallet' : 'Pay in the app before the booking']])
    + (paid ? '' : callout('info', 'Payment pending', 'Please pay from the app so we can confirm your slot.'))
    + p('You can view or cancel this booking in the app under <strong>My bookings</strong>.', 24) + signoff,
    `Booking ${b.booking_id} received: ${b.service_name} on ${when(b.scheduled_at)}, ${rupees(b.amount)}. We'll assign ${who} shortly.`);
}

/** NEW: customer — someone was assigned to their booking. */
export function bookingAssignedCustomerEmail(name: string, b: Booking): Mail {
  return mail(`${b.assigned_name} will perform your ${bookingKind(b.booking_type)}`, `Booking ${b.booking_id} on ${when(b.scheduled_at)}.`,
    hero({ icon: 'calendar-check', tone: 'success', eyebrow: `Booking ${esc(b.booking_id)}`, title: 'Your booking is confirmed', lead: `Hi ${esc(name)}, <strong style="color:${C.ink}">${esc(b.assigned_name)}</strong> has been assigned to your booking.` })
    + details([['Service', b.service_name], ['Date & time', when(b.scheduled_at)], ['Assigned to', b.assigned_name], ['Place', b.address || b.location]]) + signoff,
    `${b.assigned_name} has been assigned to your booking ${b.booking_id} (${b.service_name}) on ${when(b.scheduled_at)}.`);
}

/** NEW: pandit / astrologer — a booking was assigned to them. */
export function bookingAssignedExpertEmail(expertName: string, b: Booking): Mail {
  return mail(`New booking assigned: ${b.service_name} on ${when(b.scheduled_at)}`, `Booking ${b.booking_id} for ${b.customer_name}.`,
    hero({ icon: 'calendar-clock', tone: 'brand', eyebrow: `Booking ${esc(b.booking_id)}`, title: 'A new booking is assigned to you', lead: `Hi ${esc(expertName)}, please check the details and be ready on time.` })
    + details([['Service', b.service_name], ['Date & time', when(b.scheduled_at)], ['Customer', b.customer_name], ['Place', b.address || b.location], ['Notes', b.notes]])
    + p('Open <strong>Assigned bookings</strong> in the app to see everything and update the status.', 24) + signoff,
    `New booking ${b.booking_id} assigned: ${b.service_name} on ${when(b.scheduled_at)} for ${b.customer_name}.`);
}

/** Generic in-app notification mirrored to email (NotificationService default). */
export function genericNotificationEmail(title: string, message: string, cta?: { label: string; url: string }): Mail {
  return mail(title || 'Notification from Astromate', message,
    hero({ icon: 'bell', title: esc(title || 'Astromate'), lead: esc(message) }) + (cta ? button(cta.label, cta.url) : button('Open Astromate', SITE())) + signoff,
    `${title}\n\n${message}`);
}

// =====================================================================================
// Admin notifications (dark accent + "Admin" tag so they never look like customer mail)
// =====================================================================================

const reviewUrl = (t?: string, userId?: string) => t === 'merch' ? `${ADMIN()}/sellers` : t === 'pandit' ? `${ADMIN()}/pandits`
  : userId ? `${ADMIN()}/accounts/edit-user?id=${encodeURIComponent(userId)}` : `${ADMIN()}/accounts/astrologers`;

export function adminSignupEmail(u: { name: string; email: string; phone?: string; user_type: string; createdAt?: string | Date }): Mail {
  const role = roleName(u.user_type);
  const needsReview = role !== 'customer';
  return mail(`New ${role} sign-up: ${u.name}`, needsReview ? 'They’ll appear in the review queue once their profile is complete.' : 'A new customer joined.',
    hero({ icon: 'user-plus', tone: 'brand', eyebrow: 'New sign-up', title: `New ${role}: ${esc(u.name)}`, lead: needsReview ? `A new ${role} registered. Their profile isn't complete yet — you'll get another email when it's submitted for review.` : 'A new customer created an account.' })
    + details([['Name', u.name], ['Account type', cap(role)], ['Email', u.email], ['Phone', u.phone], ['Signed up', when(u.createdAt)]])
    + button('View in admin panel', reviewUrl(u.user_type), true),
    `New ${role} sign-up: ${u.name} (${u.email}${u.phone ? `, ${u.phone}` : ''}) at ${when(u.createdAt)}.`, true);
}

/** Expert or seller finished their profile: needs a decision. */
export function adminProfileSubmittedEmail(u: { name: string; email: string; phone?: string; user_type: string; userId?: string; experience?: number; skills?: string; languages?: string; business_name?: string }, resubmitted = false): Mail {
  const role = roleName(u.user_type);
  return mail(`Review needed: ${role} ${u.name}${resubmitted ? ' (resubmitted)' : ''}`, `A ${role} profile is waiting for approval.`,
    hero({ icon: 'clipboard-check', tone: 'info', eyebrow: resubmitted ? 'Resubmitted after changes' : 'Action needed', title: `${cap(role)} profile ready for review`, lead: `<strong style="color:${C.ink}">${esc(u.name)}</strong> completed their profile and is waiting for approval.` })
    + details([['Name', u.name], ['Business', u.business_name], ['Email', u.email], ['Phone', u.phone], ['Experience', u.experience !== undefined ? `${u.experience} years` : undefined], ['Skills', u.skills], ['Languages', u.languages]])
    + button('Review profile', reviewUrl(u.user_type, u.userId)),
    `${cap(role)} ${u.name} (${u.email}) submitted their profile for review. ${reviewUrl(u.user_type, u.userId)}`, true);
}

export function adminExpertDecisionEmail(u: { name: string; email: string; user_type?: string }, status: 'verified' | 'rejected', reason?: string, by?: string): Mail {
  const role = roleName(u.user_type);
  const ok = status === 'verified';
  return mail(`${cap(role)} ${ok ? 'approved' : 'rejected'}: ${u.name}`, `${u.name} was ${ok ? 'approved' : 'rejected'}${by ? ` by ${by}` : ''}.`,
    hero({ icon: ok ? 'user-check' : 'user-x', tone: ok ? 'success' : 'danger', eyebrow: 'Review decision', title: `${cap(role)} ${ok ? 'approved' : 'rejected'}`, lead: `<strong style="color:${C.ink}">${esc(u.name)}</strong> (${esc(u.email)}) was ${ok ? 'approved and is now active' : 'rejected'}. They've been emailed.` })
    + details([['Decided by', by], ['Reason given', !ok ? reason || '—' : undefined]])
    + button('Open in admin panel', reviewUrl(u.user_type), true),
    `${cap(role)} ${u.name} (${u.email}) was ${ok ? 'approved' : 'rejected'}.${!ok && reason ? ` Reason: ${reason}` : ''}`, true);
}

/** NEW: a shop order was paid. */
export function adminNewOrderEmail(o: Order & { customerName: string; customerEmail?: string }): Mail {
  return mail(`New order #${o.order_number} — ${rupees(o.total_amount)}`, `${o.customerName} placed an order.`,
    hero({ icon: 'shopping-cart', tone: 'success', eyebrow: 'New paid order', title: `${rupees(o.total_amount)} order from ${esc(o.customerName)}`, lead: 'Sellers have been notified about their items.' })
    + details([['Order', `#${o.order_number}`], ['Customer', o.customerEmail ? `${o.customerName} (${o.customerEmail})` : o.customerName], ['Payment', o.payment_method === 'wallet' ? 'Wallet' : 'Razorpay'], ['Ship to', o.shipping_address ? [o.shipping_address.city, o.shipping_address.state].filter(Boolean).join(', ') : undefined]])
    + h2('Items') + itemsTable(o.items, gstThenTotal(o, 'Total')) + button('Open order', `${ADMIN()}/orders`, true),
    `New order #${o.order_number} from ${o.customerName}: ${rupees(o.total_amount)}.`, true);
}

export function adminOrderStatusEmail(o: { customerName: string; customerEmail: string; orderNumber: string; oldStatus: string; newStatus: string; totalAmount: number; itemsCount: number; trackingNumber?: string }): Mail {
  return mail(`Order #${o.orderNumber}: ${o.oldStatus} → ${o.newStatus}`, `${o.customerName} has been notified.`,
    hero({ icon: 'refresh-cw', tone: 'brand', eyebrow: `Order #${esc(o.orderNumber)}`, title: `Status changed to ${esc(cap(o.newStatus.replace(/_/g, ' ')))}`, lead: 'The customer has been emailed about this change.' })
    + details([['Customer', `${o.customerName} (${o.customerEmail})`], ['Change', `${cap(o.oldStatus)} → ${cap(o.newStatus)}`], ['Total', rupees(o.totalAmount)], ['Items', `${o.itemsCount}`], ['Tracking', o.trackingNumber]])
    + button('Open orders', `${ADMIN()}/orders`, true),
    `Order #${o.orderNumber} (${o.customerName}): ${o.oldStatus} -> ${o.newStatus}.`, true);
}

export function adminBulkOrdersEmail(count: number, status: string): Mail {
  return mail(`${count} orders moved to ${status}`, 'Bulk update finished; customers were notified.',
    hero({ icon: 'layers', tone: 'success', eyebrow: 'Bulk update', title: `${count} orders updated to ${esc(cap(status))}`, lead: 'Every affected customer has been emailed about their order.' })
    + details([['Orders updated', count], ['New status', cap(status)], ['Finished at', when()]]),
    `${count} orders updated to ${status} at ${when()}.`, true);
}

/** NEW: customer booked a puja / mantra / consultation. */
export function adminNewBookingEmail(b: Booking & { customer_phone?: string }): Mail {
  return mail(`New ${bookingKind(b.booking_type)} booking ${b.booking_id} — assign someone`, `${b.service_name} on ${when(b.scheduled_at)}.`,
    hero({ icon: 'calendar-plus', tone: 'info', eyebrow: 'Action needed', title: `New ${bookingKind(b.booking_type)} booking`, lead: `Assign ${b.booking_type === 'consultation' ? 'an astrologer' : 'a pandit'} to this booking.` })
    + details([['Booking ID', b.booking_id], ['Service', b.service_name], ['Date & time', when(b.scheduled_at)], ['Customer', b.customer_name], ['Phone', b.customer_phone], ['Place', b.address || b.location], ['Amount', rupees(b.amount)], gstRow(b), ['Payment', b.payment_status === 'paid' ? 'Paid' : 'Not paid yet']])
    + button('Assign now', `${ADMIN()}/bookings`),
    `New booking ${b.booking_id}: ${b.service_name} on ${when(b.scheduled_at)} for ${b.customer_name}. Assign someone: ${ADMIN()}/bookings`, true);
}

export function adminChatReportedEmail(o: { reportedName?: string; reportedId: string; reporterName?: string; reporterId: string; reporterType: string; reason: string; details?: string; sessionId: string; messages: number }): Mail {
  return mail(`Chat reported (${o.reason}): ${o.reportedName ?? o.reportedId}`, 'Please review within 24 hours.',
    hero({ icon: 'flag', tone: 'danger', eyebrow: 'Safety report', title: 'A chat was reported', lead: 'The customer was told we review reports within <strong>24 hours</strong>.' })
    + details([['Reported user', `${o.reportedName ?? ''} (${o.reportedId})`], ['Reported by', `${o.reporterName ?? ''} (${o.reporterId}, ${o.reporterType})`], ['Reason', o.reason], ['Details', o.details || '—'], ['Session', o.sessionId]])
    + note(`The last ${o.messages} messages are saved with the report.`),
    `Chat ${o.sessionId} reported by ${o.reporterId} (${o.reason}): ${o.details || ''}`, true);
}

export function adminSupportTicketEmail(o: { fromName: string; fromId: string; fromEmail?: string; priority: string; subject: string; description: string; ticketId: string }): Mail {
  return mail(`[Support ${o.priority.toUpperCase()}] ${o.subject}`, `${o.fromName}: ${o.description.slice(0, 90)}`,
    hero({ icon: 'life-buoy', tone: o.priority === 'high' ? 'danger' : 'info', eyebrow: `${cap(o.priority)} priority`, title: esc(o.subject), lead: `New support ticket from <strong style="color:${C.ink}">${esc(o.fromName)}</strong>.` })
    + `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin-top:22px"><tr><td style="border-left:3px solid ${C.line};padding:4px 0 4px 16px;font-size:15px;line-height:24px;color:${C.ink};white-space:pre-wrap">${esc(o.description)}</td></tr></table>`
    + details([['From', `${o.fromName} (${o.fromId}${o.fromEmail ? `, ${o.fromEmail}` : ''})`], ['Ticket', o.ticketId]]),
    `Support ticket from ${o.fromName} (${o.fromId}) [${o.priority}]\n${o.subject}\n\n${o.description}`, true);
}

// =====================================================================================
// Consultation summary (after a paid call / chat ends)
// =====================================================================================

export type Consultation = {
  id: string; kind: string; customerName: string; expertName: string; startedAt?: Date | string;
  minutes: number; rate: number; charged: number; earned: number; commission: number; gst?: Gst;
};
const consultRows = (c: Consultation): Row[] => [['Consultation', c.kind], ['Date & time', when(c.startedAt)], ['Duration', `${c.minutes} min`], ['Rate', `${rupees(c.rate)}/min`]];

/** Customer: what they were charged. */
export function consultationSummaryEmail(c: Consultation): Mail {
  return mail(`Your ${c.kind.toLowerCase()} with ${c.expertName} — ${rupees(c.charged)}`, `${c.minutes} min, ${rupees(c.charged)} paid from your wallet.`,
    hero({ icon: 'receipt', eyebrow: c.kind, title: 'Consultation summary', lead: `Hi ${esc(c.customerName)}, thank you for consulting <strong style="color:${C.ink}">${esc(c.expertName)}</strong>.` })
    + details([['Expert', c.expertName], ...consultRows(c), ['Paid from wallet', rupees(c.charged)], gstRow(c.gst)])
    + p('You can see this consultation any time in the app under <strong>History</strong>.', 24)
    + note(`Something wrong with this charge? Write to ${SUPPORT} with ID ${esc(c.id)}.`) + signoff,
    `${c.kind} with ${c.expertName}: ${c.minutes} min at ${rupees(c.rate)}/min. Paid ${rupees(c.charged)} from your wallet. ID ${c.id}.`);
}

/** Expert: what they earned. */
export function consultationEarningsEmail(c: Consultation): Mail {
  return mail(`You earned ${rupees(c.earned)} — ${c.kind.toLowerCase()} with ${c.customerName}`, `${c.minutes} min consultation. Earnings are in your wallet.`,
    hero({ icon: 'wallet', tone: 'success', eyebrow: c.kind, title: 'Consultation completed', lead: `Hi ${esc(c.expertName)}, your earnings are in your wallet.` })
    + details([['Customer', c.customerName], ...consultRows(c), ['Customer paid', rupees(c.charged)], ['Platform commission', rupees(c.commission)], ['Your earnings', rupees(c.earned)]])
    + signoff,
    `${c.kind} with ${c.customerName}: ${c.minutes} min. Customer paid ${rupees(c.charged)}, commission ${rupees(c.commission)}, you earned ${rupees(c.earned)}. ID ${c.id}.`);
}

/** Admins: one line per consultation with the money split. */
export function adminConsultationEmail(c: Consultation): Mail {
  return mail(`${c.kind}: ${c.customerName} → ${c.expertName} — ${rupees(c.charged)}`, `${c.minutes} min, commission ${rupees(c.commission)}.`,
    hero({ icon: 'receipt', eyebrow: c.kind, title: 'Consultation completed' })
    + details([['Session ID', c.id], ['Customer', c.customerName], ['Expert', c.expertName], ...consultRows(c), ['Charged', rupees(c.charged)], gstRow(c.gst), ['Expert earnings', rupees(c.earned)], ['Platform commission', rupees(c.commission)]])
    + button('Open in admin', `${ADMIN()}/sessions`),
    `${c.kind} ${c.id}: ${c.customerName} -> ${c.expertName}, ${c.minutes} min, charged ${rupees(c.charged)}, expert ${rupees(c.earned)}, commission ${rupees(c.commission)}.`, true);
}

// =====================================================================================
// Rate change requests (rates are locked after approval; the team approves changes)
// =====================================================================================

type RateSet = { chat: number; call: number; video: number };
const pct = (from: number, to: number) => (from ? `${to >= from ? '+' : '−'}${Math.round(Math.abs(to - from) / from * 100)}%` : 'new');
const rateRows = (cur: RateSet, req: RateSet): Row[] => ([['chat', 'Chat'], ['call', 'Voice call'], ['video', 'Video call']] as const)
  .map(([k, label]) => [`${label} /min`, cur[k] === req[k] ? `${rupees(req[k])} (no change)` : `${rupees(cur[k])} → ${rupees(req[k])}  (${pct(cur[k], req[k])})`]);

/** To the team: an astrologer asked for new rates. */
export function adminRateRequestEmail(r: { astrologer_name: string; current: RateSet; requested: RateSet; message: string; experience?: number }): Mail {
  return mail(`Rate change request: ${r.astrologer_name}`, `${r.astrologer_name} asked to change their consultation rates.`,
    hero({ icon: 'clipboard-check', tone: 'info', eyebrow: 'Action needed', title: 'New rate change request', lead: `<strong style="color:${C.ink}">${esc(r.astrologer_name)}</strong>${r.experience ? ` (${r.experience} yrs)` : ''} asked to change their rates. Their current rates stay live until you decide.` })
    + details(rateRows(r.current, r.requested))
    + callout('brand', 'Their message', esc(r.message))
    + button('Review in admin panel', `${ADMIN()}/accounts/rate-requests`),
    `${r.astrologer_name} asked for new rates. Chat ${r.current.chat}→${r.requested.chat}, voice ${r.current.call}→${r.requested.call}, video ${r.current.video}→${r.requested.video}. Message: ${r.message}. Review: ${ADMIN()}/accounts/rate-requests`, true);
}

/** To the astrologer: their request was approved or rejected. */
export function rateDecisionEmail(o: { name: string; requested: RateSet; approved: boolean; reason?: string }): Mail {
  const n = esc(o.name);
  const q = o.requested;
  if (o.approved) {
    return mail('Your new rates are approved', 'Your new consultation rates are live.',
      hero({ icon: 'badge-check', tone: 'success', eyebrow: 'Rates updated', title: 'Your new rates are live', lead: `Hi ${n}, the Astromate team approved your rate change.` })
      + details([['Chat', `${rupees(q.chat)} / min`], ['Voice call', `${rupees(q.call)} / min`], ['Video call', `${rupees(q.video)} / min`]]) + signoff,
      `Hi ${o.name}, your new rates are approved: chat ${q.chat}, voice ${q.call}, video ${q.video} per minute.`);
  }
  return mail('Your rate change request was not approved', 'See why, and send a new request from the app.',
    hero({ icon: 'file-pen-line', tone: 'danger', eyebrow: 'Rate change request', title: 'Your request was not approved', lead: `Hi ${n}, the Astromate team reviewed your rate change. Your current rates stay the same.` })
    + (o.reason ? callout('danger', 'Reason', esc(o.reason)) : '')
    + p('You can send a new request from Profile › Consultation rates in the app.', 24) + signoff,
    `Hi ${o.name}, your rate change request was not approved.${o.reason ? ` Reason: ${o.reason}.` : ''} You can send a new request from the app.`);
}
