export const consultationTopics = [
  { id: "love", label: "प्रेम और रिश्ते", labelEn: "Love & Relationship", keywords: ["प्रेम", "रिश्त", "टैरो", "love", "relationship", "tarot"] },
  { id: "marriage", label: "विवाह और कुंडली", labelEn: "Marriage & Kundli", keywords: ["विवाह", "कुंडली", "मांगलिक", "marriage", "kundli", "manglik"] },
  { id: "career", label: "करियर", labelEn: "Career", keywords: ["करियर", "लाइफ कोच", "career", "life coach"] },
  { id: "vastu", label: "वास्तु", labelEn: "Vastu", keywords: ["वास्तु", "vastu"] },
  { id: "business", label: "व्यापार और धन", labelEn: "Business & Money", keywords: ["व्यापार", "अंकज्योतिष", "अंक ज्योतिष", "business", "numerology"] },
  { id: "family", label: "स्वास्थ्य और परिवार", labelEn: "Health & Family", keywords: ["वैदिक", "जीवन मार्गदर्शन", "vedic", "health", "family", "life guidance"] },
] as const;

export function matchesConsultationTopic(text: string, topic: typeof consultationTopics[number]) {
  // English skills come as typed ("Vastu", "Tarot"), so match without caring about capitals
  const lower = text.toLowerCase();
  return topic.keywords.some((keyword) => lower.includes(keyword));
}