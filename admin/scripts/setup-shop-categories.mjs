// One-time: creates the shop categories agreed on 2026-12-19 and moves the first products into them.
// Safe to run again: a category that exists and a product whose category was changed since are left alone. Dry run unless --apply.
import 'dotenv/config';
import { MongoClient } from 'mongodb';

const apply = process.argv.includes('--apply');
const CATEGORIES = [
  ['Bracelets', 'ब्रेसलेट', 'Gemstone, pyrite and metal bracelets for daily wear.', 'रोज़ पहनने के लिए रत्न, पाइराइट और धातु के ब्रेसलेट।'],
  ['Gemstones', 'रत्न', 'Astrological gemstones, with the price and details of each stone.', 'ज्योतिषीय रत्न, हर रत्न की कीमत और जानकारी के साथ।'],
  ['Pendants', 'पेंडेंट', 'Pendants and lockets for daily wear, from Maa Lakshmi and Gayatri yantra lockets to navratan stones.', 'रोज़ पहनने के लिए पेंडेंट और लॉकेट: माँ लक्ष्मी, गायत्री यंत्र लॉकेट और नवरत्न।'],
  ['Rudraksha', 'रुद्राक्ष', 'Rudraksha beads for wearing, japa and pooja.', 'धारण करने, जप और पूजा के लिए रुद्राक्ष।'],
  ['Yantras', 'यंत्र', 'Yantras for your home, office and pooja room.', 'घर, दफ़्तर और पूजा कक्ष के लिए यंत्र।'],
  ['Remedies', 'उपाय', 'Astrological remedy products for home and daily use.', 'घर और रोज़ के उपयोग के लिए ज्योतिषीय उपाय सामग्री।'],
];
// product name starts with → [category it has now, new category]
const MOVES = [
  ['Emerald (Panna) Bracelet', 'Jewelry', 'Bracelets'], ['Rahu Mulank 4 Metal Bracelet', 'Crystals', 'Bracelets'],
  ['Karungali Malai', 'Jewelry', 'Pendants'], ['Maa Lakshmi Pendant', 'Jewelry', 'Pendants'],
  ['Energized Shri Gayatri Yantra Locket', 'Others', 'Pendants'], ['Green Spiritual Navratan', 'Others', 'Pendants'],
  ['Mukhi Rudraksha', 'Jewelry', 'Rudraksha'], ['Neelam (Blue Sapphire)', 'Others', 'Gemstones'], ['Raw Pyrite Remedy', 'Others', 'Remedies'],
];
const client = await MongoClient.connect(process.env.MONGODB_URL);
const db = client.db(process.env.DB_NAME);
for (const [name, name_hi, description, description_hi] of CATEGORIES) {
  if (await db.collection('product_categories').findOne({ name })) { console.log('exists ', name); continue; }
  const now = new Date();
  if (apply) await db.collection('product_categories').insertOne({
    category_id: `category_${Date.now()}_${Math.random().toString(36).slice(2, 10)}`, name, name_hi, slug: name.toLowerCase(), old_slugs: [],
    description, description_hi, seo_title: '', seo_description: '', is_active: true, created_at: now, updated_at: now,
  });
  console.log('create ', name);
}
const products = await db.collection('products').find({}).project({ name: 1, category: 1 }).toArray();
for (const p of products) {
  const move = MOVES.find(([start, from]) => String(p.name).startsWith(start) && p.category === from);
  if (move && apply) await db.collection('products').updateOne({ _id: p._id, category: move[1] }, { $set: { category: move[2], updated_at: new Date() } });
  console.log(move ? 'move   ' : 'leave  ', p.name, '|', p.category, move ? `→ ${move[2]}` : '');
}
if (!apply) console.log('\nDry run, nothing changed. Run with --apply.');
await client.close();
