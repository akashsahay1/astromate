// Pandit registration: the client's lists and six-step rules (AdminPanel.jsx PanditRegistrationModal).
// Client-safe: the form checks each step with the same rules the server enforces.

export type PanditCategory = { id: string; icon: string; name: string; hindi: string; desc: string; servicesOf?: string };
/** servicesOf: online / distant versions offer the services of the category they mirror (the design lists none of their own). */
export const PANDIT_CATEGORIES: PanditCategory[] = [
  { id: 'c1', icon: '🛕', name: 'Specific Poojas at Ghat / Temple', hindi: 'घाट/मंदिर पर होने वाली पूजा',
    desc: 'These rituals are performed at a particular temple / place of pilgrimage / banks of holy rivers (Ghats) for Shradh of Ancestors, Various Jaaps, Abhisheks on God idol etc' },
  { id: 'c2', icon: '🏠', name: 'Regular Poojas at Home', hindi: 'घर पर होने वाली पूजा',
    desc: 'This includes all the poojas which are performed at home without any hassles by the Pandits who will visit your place for the purpose.' },
  { id: 'c3', icon: '💻', name: 'Virtual / Online Pooja', hindi: 'ऑनलाइन पूजा', servicesOf: 'c2',
    desc: 'All the poojas which are performed at home can also be performed online i.e. through virtual mode.' },
  { id: 'c4', icon: '📖', name: 'Katha Vachan', hindi: 'कथा वाचन',
    desc: 'Katha vachan includes keertans, bhajans and spiritual discourses, Akhand Ramayan, Sunderkand, Bhagwat Geeta, Durga Shaptashati Path, Nouchandi Homas (Yagna) etc.' },
  { id: 'c5', icon: '✨', name: 'Vishisht Pooja', hindi: 'विशिष्ट पूजा',
    desc: 'The Rituals & Pooja which are performed on particular Location, Occasion, Purpose and Time as well as in the Corporate & Industry are included in this category.' },
  { id: 'c6', icon: '🪔', name: 'Last Rites Pooja', hindi: 'अंतिम संस्कार पूजा',
    desc: 'Hindu rituals after death of human being in Sanatan Dharma performed from the day of body cremation till 13th day including, cremation ceremony, Asthi Visarjan / Pravah, Dasham and Terahvin Poojan.' },
  { id: 'c7', icon: '🌊', name: 'Distant Pooja at Ghats / Temples', hindi: 'दूरस्थ पूजा', servicesOf: 'c1',
    desc: 'Devotees / Yajmans based in India or abroad, who wish to perform the Pooja at specific Teerth Sthals / Holy River Ghats / Temples in India.' },
  { id: 'c8', icon: '⚱️', name: 'Distant Asthi Visarjan / Last Rites', hindi: 'दूरस्थ अस्थि विसर्जन', servicesOf: 'c6',
    desc: 'Demise of any near and dear one in a family is always one of the most challenging and difficult phase for the family members of departed soul.' },
];
export const PANDIT_SERVICES: { id: string; cat: string; name: string; hindi: string }[] = [
  { id: 's1', cat: 'c6', name: 'Cremation Ceremony', hindi: 'दाह संस्कार' },
  { id: 's2', cat: 'c6', name: 'Asthis Visarjan / Pravah', hindi: 'अस्थि विसर्जन' },
  { id: 's3', cat: 'c6', name: 'Dasham Pooja', hindi: 'दशम पूजा' },
  { id: 's4', cat: 'c6', name: 'Terahvin Poojan', hindi: 'तेरहवीं पूजन' },
  { id: 's5', cat: 'c6', name: 'Full KarmKand three days', hindi: 'पूर्ण कर्मकांड तीन दिन' },
  { id: 's6', cat: 'c6', name: 'Full KarmKand one day', hindi: 'पूर्ण कर्मकांड एक दिन' },
  { id: 's7', cat: 'c1', name: 'Tripindi Shradh Pooja', hindi: 'त्रिपिंडी श्राद्ध पूजा' },
  { id: 's8', cat: 'c1', name: 'Kalsarp Shanti Pooja', hindi: 'कालसर्प शांति पूजा' },
  { id: 's9', cat: 'c1', name: 'Narayan Nagbali Pooja', hindi: 'नारायण नागबली पूजा' },
  { id: 's10', cat: 'c1', name: 'Vishnu Bali Pooja', hindi: 'विष्णु बलि पूजा' },
  { id: 's11', cat: 'c1', name: 'Nav Grah Shanti Pooja', hindi: 'नवग्रह शांति पूजा' },
  { id: 's12', cat: 'c1', name: 'Mahamrityunjay (10,000) Jaap', hindi: 'महामृत्युंजय जाप पूजा' },
  { id: 's13', cat: 'c1', name: 'Tripad Nakshatra Shanti Pooja', hindi: 'त्रिपाद नक्षत्र शांति पूजा' },
  { id: 's14', cat: 'c1', name: 'Teerth Shradh Pooja', hindi: 'तीर्थ श्राद्ध पूजा' },
  { id: 's15', cat: 'c1', name: 'Pitra Dosh Pooja', hindi: 'पितृ दोष पूजा' },
  { id: 's16', cat: 'c1', name: 'Abhishek Pooja', hindi: 'अभिषेक पूजा' },
  { id: 's17', cat: 'c1', name: 'Mahamrityunjay (51,000) Jaap', hindi: 'महामृत्युंजय जाप पूजा' },
  { id: 's18', cat: 'c5', name: 'Mangal Dosh', hindi: 'मंगल दोष' },
  { id: 's19', cat: 'c5', name: 'Veni Daan Pooja', hindi: 'वेणी दान पूजा' },
  { id: 's20', cat: 'c5', name: 'Solah Somwar Udyapan Pooja', hindi: 'सोलह सोमवार उद्यापन पूजा' },
  { id: 's21', cat: 'c5', name: 'Mangal Dosh Pooja', hindi: 'मंगल दोष पूजा' },
  { id: 's22', cat: 'c5', name: 'Shradh Karm', hindi: 'श्राद्ध कर्म' },
  { id: 's23', cat: 'c5', name: 'Shatkarma', hindi: 'षट्कर्म' },
  { id: 's24', cat: 'c5', name: 'Corporate / Industry Pooja', hindi: 'कॉर्पोरेट/उद्योग पूजा' },
  { id: 's25', cat: 'c5', name: 'Tristhali Shradh (Prayagraj...)', hindi: 'त्रिस्थली श्राद्ध' },
  { id: 's26', cat: 'c5', name: 'Kumbh Shradh (Gaya)', hindi: 'कुंभ श्राद्ध (गया)' },
  { id: 's27', cat: 'c5', name: 'Ganesh Chaturthi Udyapan Pooja', hindi: 'गणेश चतुर्थी उद्यापन पूजा' },
  { id: 's28', cat: 'c5', name: 'Matru Shraddh', hindi: 'मातृ श्राद्ध' },
  { id: 's29', cat: 'c4', name: 'Shri Akhanda Ramayan', hindi: 'श्री अखंड रामायण' },
  { id: 's30', cat: 'c4', name: 'Shri Sundar Kand', hindi: 'श्री सुंदर काण्ड' },
  { id: 's31', cat: 'c4', name: 'Shrimad Bhagvad Katha', hindi: 'श्रीमद भागवत कथा' },
  { id: 's32', cat: 'c4', name: 'Shri Durga Saptachati', hindi: 'श्री दुर्गा सप्तशती' },
  { id: 's33', cat: 'c4', name: 'Jagran', hindi: 'जागरण' },
  { id: 's34', cat: 'c4', name: 'Gayatri Anushthan', hindi: 'गायत्री अनुष्ठान' },
  { id: 's35', cat: 'c4', name: 'Shanti Path', hindi: 'शांति पाठ' },
  { id: 's36', cat: 'c2', name: 'Nav Chandi Pooja', hindi: 'नव चंडी पूजा' },
  { id: 's37', cat: 'c2', name: 'Laghu Rudra Pooja', hindi: 'लघु रुद्र पूजा' },
  { id: 's38', cat: 'c2', name: 'Maha Rudra Pooja', hindi: 'महा रुद्र पूजा' },
];
export const PANDIT_LANGUAGES = ['Assamese', 'Bengali', 'Bodo', 'Dogri', 'English', 'Gujarati', 'Hindi', 'Kannada', 'Kashmiri', 'Konkani', 'Maithili', 'Malayalam', 'Manipuri', 'Marathi', 'Nepali', 'Odia', 'Punjabi', 'Sanskrit', 'Santali', 'Sindhi', 'Tamil', 'Telugu'];
export const WEEKDAYS = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY', 'SUNDAY'];
export const PANDIT_TITLES = ['Pandit', 'Acharya', 'Shri', 'Dr.', 'Swami', 'Maharaj', 'Guruji'];
export const PANDIT_CITIES = ['Varanasi', 'Prayagraj', 'Haridwar', 'Rishikesh', 'Mathura', 'Vrindavan', 'Ujjain', 'Nashik', 'Tirupati', 'Gaya', 'Delhi', 'Mumbai', 'Kolkata', 'Chennai', 'Hyderabad', 'Bengaluru', 'Ahmedabad', 'Pune', 'Jaipur', 'Lucknow', 'Patna', 'Ranchi', 'Bhopal', 'Indore', 'Nagpur'];
/** Each range with the years kept on the account (the app shows a number of years). */
const RANGES: [string, number][] = [['0-2 years', 1], ['2-5 years', 2], ['5-10 years', 5], ['10-15 years', 10], ['15-20 years', 15], ['20-25 years', 20], ['25-30 years', 25], ['30+ years', 30]];
export const EXPERIENCE_OPTIONS = RANGES.map(r => r[0]);
export const yearsOf = (range: string) => RANGES.find(r => r[0] === range)?.[1] ?? 0;
const rangeOf = (years: number) => (years > 0 ? [...RANGES].reverse().find(r => years >= r[1])?.[0] ?? '' : '');

export type PanditForm = {
  title: string; first_name: string; last_name: string; phone: string; email: string; aadhaar: string; experience: string; city: string;
  about: string; benefits: string; agree_terms: boolean; categories: string[]; services: { id: string; dakshina: string; hours: string }[];
  service_cities: string[]; availability: string[]; languages: string[];
};
export const blankPandit = (): PanditForm => ({
  title: '', first_name: '', last_name: '', phone: '', email: '', aadhaar: '', experience: '', city: '', about: '', benefits: '', agree_terms: false,
  categories: [], services: [], service_cities: [], availability: [], languages: [],
});

/** Services offered by the chosen categories. */
export const servicesFor = (categories: string[]) => {
  const groups = new Set(PANDIT_CATEGORIES.filter(c => categories.includes(c.id)).map(c => c.servicesOf ?? c.id));
  return PANDIT_SERVICES.filter(s => groups.has(s.cat));
};

/** What stops this step (1-6) from being finished, or null. */
export function stepError(f: PanditForm, step: number): string | null {
  if (step === 1) {
    if (!f.first_name.trim() || !f.last_name.trim()) return 'Enter the first and last name';
    if (f.phone && !/^[6-9]\d{9}$/.test(f.phone)) return 'Enter a valid 10-digit phone number';
    if (f.email.trim() && !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(f.email.trim())) return 'Enter a valid email address';
    if (!f.phone && !f.email.trim()) return 'Enter a phone number or an email, so the pandit can log in';
    if (f.aadhaar && !/^\d{12}$/.test(f.aadhaar)) return 'The Aadhaar number must have 12 digits';
    if (!EXPERIENCE_OPTIONS.includes(f.experience)) return 'Select the experience';
    if (!f.agree_terms) return 'Accept the service charges to continue';
  }
  if (step === 2 && !f.categories.length) return 'Select at least one category';
  if (step === 3) {
    if (!f.services.length) return 'Select at least one service';
    const bad = f.services.find(s => [s.dakshina, s.hours].some(v => v !== '' && !(Number(v) > 0)));
    if (bad) return `Dakshina and hours must be more than 0 (${PANDIT_SERVICES.find(s => s.id === bad.id)?.name})`;
  }
  if (step === 4 && !f.service_cities.length) return 'Add at least one service city';
  if (step === 5 && !f.availability.length) return 'Select at least one day';
  if (step === 6 && !f.languages.length) return 'Select at least one language';
  return null;
}

/** Untrusted request body → a checked form. */
export function parsePandit(body: unknown): { form: PanditForm; error: string | null } {
  const b = (body && typeof body === 'object' ? body : {}) as Record<string, unknown>;
  const s = (k: string, max = 120) => (typeof b[k] === 'string' || typeof b[k] === 'number' ? String(b[k]).trim().slice(0, max) : '');
  const arr = (k: string) => [...new Set((Array.isArray(b[k]) ? b[k] as unknown[] : []).filter((x): x is string => typeof x === 'string').map(x => x.trim().slice(0, 60)).filter(Boolean))].slice(0, 100);
  const categories = arr('categories').filter(id => PANDIT_CATEGORIES.some(c => c.id === id));
  const offered = servicesFor(categories).map(x => x.id);
  const rows = new Map((Array.isArray(b.services) ? b.services as Record<string, unknown>[] : []).filter(x => x && offered.includes(String(x.id)))
    .map(x => [String(x.id), { id: String(x.id), dakshina: String(x.dakshina ?? '').trim(), hours: String(x.hours ?? '').trim() }]));
  const form: PanditForm = {
    title: PANDIT_TITLES.includes(s('title')) ? s('title') : '', first_name: s('first_name', 50), last_name: s('last_name', 50),
    phone: s('phone'), email: s('email').toLowerCase(), aadhaar: s('aadhaar'), experience: s('experience'), city: s('city'),
    about: s('about', 3000), benefits: s('benefits', 3000), agree_terms: b.agree_terms === true, categories, services: [...rows.values()],
    service_cities: arr('service_cities'), availability: WEEKDAYS.filter(d => arr('availability').includes(d)), languages: arr('languages'),
  };
  return { form, error: [1, 2, 3, 4, 5, 6].map(n => stepError(form, n)).find(Boolean) ?? null };
}

/** The account fields a registration writes. The Aadhaar number is deliberately not here (see lib/pandit-kyc.ts). */
export function panditFields(f: PanditForm, old: Record<string, unknown> = {}) {
  const names = f.services.map(x => PANDIT_SERVICES.find(s => s.id === x.id)!.name);
  const own = list(old.skills).filter(n => !PANDIT_SERVICES.some(s => s.name === n)); // specialties the pandit typed in the app
  const years = Number(old.experience_years) || 0;
  return {
    full_name: [f.title, f.first_name, f.last_name].filter(Boolean).join(' '), email_address: f.email, phone_number: f.phone, city: f.city, bio: f.about,
    experience_years: rangeOf(years) === f.experience ? years : yearsOf(f.experience), languages: f.languages, skills: [...names, ...own],
    pandit_profile: {
      title: f.title, first_name: f.first_name, last_name: f.last_name, experience: f.experience, benefits: f.benefits, agree_terms: f.agree_terms,
      categories: f.categories, service_cities: f.service_cities, availability: f.availability,
      services: f.services.map((x, i) => ({ id: x.id, name: names[i], dakshina: Number(x.dakshina) || 0, hours: Number(x.hours) || 0 })),
    },
  };
}

const list = (v: unknown): string[] => (Array.isArray(v) ? v : typeof v === 'string' ? v.split(',') : []).map(x => String(x).trim()).filter(Boolean);

export type PanditProfile = ReturnType<typeof panditFields>['pandit_profile'];

/** Saved account → form. Pandits who signed up in the app have no pandit_profile yet, so fill what the account knows. */
export function panditForm(u: Record<string, unknown>): PanditForm {
  const p = (u.pandit_profile || {}) as Partial<PanditProfile>;
  const full = String(u.full_name ?? '').trim();
  const same = [p.title, p.first_name, p.last_name].filter(Boolean).join(' ') === full;
  const words = full.split(/\s+/).filter(Boolean);
  const title = words.length > 1 && PANDIT_TITLES.includes(words[0]) ? words.shift()! : '';
  const skills = list(u.skills);
  const services = p.services?.length ? p.services : PANDIT_SERVICES.filter(s => skills.includes(s.name)).map(s => ({ id: s.id, dakshina: 0, hours: 0 }));
  return {
    title: same ? p.title ?? '' : title, first_name: same ? p.first_name ?? '' : words[0] ?? '', last_name: same ? p.last_name ?? '' : words.slice(1).join(' '),
    phone: String(u.phone_number ?? '').replace(/\D/g, '').slice(-10), email: String(u.email_address ?? ''), aadhaar: '',
    experience: rangeOf(Number(u.experience_years) || 0), city: String(u.city ?? ''), about: String(u.bio ?? ''), benefits: p.benefits ?? '',
    agree_terms: p.agree_terms ?? false, categories: p.categories ?? [...new Set(services.map(s => PANDIT_SERVICES.find(x => x.id === s.id)!.cat))],
    services: services.map(s => ({ id: s.id, dakshina: s.dakshina ? String(s.dakshina) : '', hours: s.hours ? String(s.hours) : '' })),
    service_cities: p.service_cities ?? [], availability: p.availability ?? [], languages: list(u.languages),
  };
}
