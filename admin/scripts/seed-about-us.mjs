// Adds the first About Us sections (site_about_sections) if there are none yet. Edit them later in admin: Content → About Us.
// Usage: MONGODB_URL=... DB_NAME=... node scripts/seed-about-us.mjs
import { MongoClient } from 'mongodb';
import { randomUUID } from 'crypto';

const sections = [
  {
    title_en: 'Who we are',
    body_en: 'Astromate is an online Vedic astrology platform from Ranchi, Jharkhand, run by NAAMRE SERVICES (OPC) PRIVATE LIMITED. We bring astrologers, pandits, poojas and spiritual products together in one place, on astromate.online and in the Astromate app for Android and iPhone, in Hindi and English.',
    title: 'हम कौन हैं',
    body: 'Astromate रांची, झारखंड का एक ऑनलाइन वैदिक ज्योतिष प्लेटफ़ॉर्म है, जिसका संचालन NAAMRE SERVICES (OPC) PRIVATE LIMITED करती है। हम ज्योतिषी, पंडित, पूजा और आध्यात्मिक उत्पाद एक ही जगह लाते हैं — astromate.online पर और Android व iPhone के Astromate ऐप में, हिंदी और अंग्रेज़ी दोनों में।',
  },
  {
    title_en: 'What we offer',
    body_en: '• Consult astrologers by chat, voice call or video call, and pay per minute from your Astromate wallet.\n• Book poojas and Vedic mantra jaap, performed in your name and gotra.\n• Shop certified and energised rudraksha, gemstones, yantras, bracelets and pendants, delivered to your door.\n• Use free tools: Kundli, Kundli matching, numerology, Lo Shu grid, panchang, daily horoscope and lucky number.',
    title: 'हम क्या देते हैं',
    body: '• ज्योतिषियों से चैट, वॉयस कॉल या वीडियो कॉल पर परामर्श लें और अपने Astromate वॉलेट से प्रति मिनट भुगतान करें।\n• अपने नाम और गोत्र से पूजा और वैदिक मंत्र जाप बुक करें।\n• प्रमाणित और अभिमंत्रित रुद्राक्ष, रत्न, यंत्र, ब्रेसलेट और पेंडेंट खरीदें, घर तक डिलीवरी के साथ।\n• फ्री टूल्स इस्तेमाल करें: कुंडली, कुंडली मिलान, अंक ज्योतिष, लो शू ग्रिड, पंचांग, दैनिक राशिफल और लकी नंबर।',
  },
  {
    title_en: 'Astrologers and pandits we check',
    body_en: 'Every astrologer and pandit registers with their identity, experience and bank details. Our team reviews each profile, and only approved experts can take consultations or bookings on Astromate.',
    title: 'जाँचे-परखे ज्योतिषी और पंडित',
    body: 'हर ज्योतिषी और पंडित अपनी पहचान, अनुभव और बैंक विवरण के साथ रजिस्टर करते हैं। हमारी टीम हर प्रोफ़ाइल की जाँच करती है, और केवल स्वीकृत विशेषज्ञ ही Astromate पर परामर्श या बुकिंग ले सकते हैं।',
  },
  {
    title_en: 'Your privacy',
    body_en: 'Your consultations are private. Chats and calls happen inside the Astromate app, so your phone number is not shared with the astrologer. Payments are processed securely by Razorpay.',
    title: 'आपकी गोपनीयता',
    body: 'आपके परामर्श पूरी तरह निजी हैं। चैट और कॉल Astromate ऐप के अंदर होती हैं, इसलिए आपका फ़ोन नंबर ज्योतिषी के साथ साझा नहीं होता। भुगतान Razorpay के ज़रिए सुरक्षित रूप से होते हैं।',
  },
  {
    title_en: 'Clear prices',
    body_en: 'Every price you see already includes 18% GST, so there is nothing extra to pay at checkout. You see an astrologer\'s per-minute rate before you start, and your wallet shows every recharge and charge.',
    title: 'साफ़ कीमतें',
    body: 'आपको दिखने वाली हर कीमत में 18% GST पहले से शामिल है, इसलिए चेकआउट पर कुछ अलग नहीं देना होता। परामर्श शुरू करने से पहले आप ज्योतिषी की प्रति मिनट दर देख सकते हैं, और आपका वॉलेट हर रिचार्ज और खर्च दिखाता है।',
  },
  {
    title_en: 'Our promise',
    body_en: 'Astrology offers guidance for your life\'s questions. We aim to give you honest, respectful advice rooted in Vedic tradition. For important health, legal or money decisions, please also consult a qualified professional.',
    title: 'हमारा वादा',
    body: 'ज्योतिष जीवन के प्रश्नों में मार्गदर्शन देता है। हमारा प्रयास है कि आपको वैदिक परंपरा पर आधारित ईमानदार और सम्मानजनक सलाह मिले। स्वास्थ्य, क़ानून या पैसे से जुड़े बड़े फ़ैसलों के लिए किसी योग्य विशेषज्ञ से भी सलाह लें।',
  },
];

const client = new MongoClient(process.env.MONGODB_URI || process.env.MONGODB_URL || 'mongodb://localhost:27017');
await client.connect();
const col = client.db(process.env.DB_NAME || 'astromateDB').collection('site_about_sections');
if (await col.countDocuments()) {
  console.log('About Us already has sections; nothing added.');
} else {
  const now = new Date();
  await col.insertMany(sections.map((s, i) => ({ id: randomUUID(), ...s, sort_order: i + 1, status: 'active', created_at: now, updated_at: now })));
  console.log(`Added ${sections.length} About Us sections.`);
}
await client.close();
