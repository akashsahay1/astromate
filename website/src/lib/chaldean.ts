// Arvind ji's "Chaldean Numerology Calculator.html" (WhatsApp 2026-12-26), same as the app's ABC tile
// (mobileapp/lib/services/astro/numerology.dart chaldeanCheck). His result text is Hinglish, kept as written.
export const CH: Record<string, number> = {};
([["AIJQY", 1], ["BKR", 2], ["CGLS", 3], ["DMT", 4], ["EHNX", 5], ["UVW", 6], ["OZ", 7], ["FP", 8]] as const)
  .forEach(([letters, n]) => letters.split("").forEach((c) => (CH[c] = n)));

/** Per Bhagyank: Mitra (friend), Shatru (enemy), Sam (neutral) name numbers. */
const REL: Record<number, [number[], number[], number[]]> = {
  1: [[9, 2, 5, 3, 6, 1], [8], [4, 7]],
  2: [[1, 5, 3, 6], [8, 4, 9], [2, 7]],
  3: [[1, 3, 5], [6], [2, 4, 7, 8, 9]],
  4: [[7, 6, 1, 5], [2, 9, 4, 8], [3]],
  5: [[1, 5, 6, 7], [], [2, 3, 4, 8, 9]],
  6: [[7, 1, 6, 5], [3, 9], [2, 8, 4]],
  7: [[6, 5, 1], [], [8, 2, 7, 9, 3, 4]],
  8: [[5, 6], [1, 2, 9, 4, 8], [3, 7]],
  9: [[1, 5], [4, 2], [3, 6, 7, 8, 9]],
};
export const MEAN: Record<number, string> = {
  1: "Leader, independent, ambitious, original.",
  2: "Cooperative, sensitive, diplomatic, peace-loving.",
  3: "Creative, expressive, cheerful, sociable.",
  4: "Practical, disciplined, hard-working, stable.",
  5: "Adventurous, curious, adaptable, freedom-loving.",
  6: "Caring, responsible, family-oriented, harmonious.",
  7: "Analytical, spiritual, introspective, seeker of truth.",
  8: "Powerful, business-minded, determined, material success.",
  9: "Compassionate, idealistic, generous, humanitarian.",
};

const reduce = (n: number) => { while (n > 9) n = String(n).split("").reduce((a, d) => a + +d, 0); return n; };

export const chaldeanCheck = (rawName: string, iso: string) => {
  const letters = rawName.toUpperCase().replace(/[^A-Z]/g, "").split("");
  const nameTotal = letters.reduce((a, c) => a + CH[c], 0);
  const digits = iso.replace(/\D/g, "").split("").map(Number);
  const dobTotal = digits.reduce((a, b) => a + b, 0);
  const nameNumber = reduce(nameTotal), bhagyank = reduce(dobTotal);
  const match = REL[bhagyank].findIndex((l) => l.includes(nameNumber)) as 0 | 1 | 2;
  return { letters, nameTotal, nameNumber, digits, dobTotal, bhagyank, match, friends: REL[bhagyank][0] };
};
