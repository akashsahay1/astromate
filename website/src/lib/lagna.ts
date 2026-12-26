// Names, colours and layout for the lagna kundli chart (components/LagnaChart.tsx).
import { NAKSHATRAS_EN } from "@/lib/panchang";

// name → [Hindi, colour]
export const PLANETS: Record<string, [string, string]> = {
  Lagna: ["लग्न", "#B3131B"], Sun: ["सूर्य", "#C77700"], Moon: ["चंद्र", "#1769C2"], Mars: ["मंगल", "#B3131B"], Mercury: ["बुध", "#2E7D32"],
  Jupiter: ["गुरु", "#9A7400"], Venus: ["शुक्र", "#C2187A"], Saturn: ["शनि", "#1F2A8C"], Rahu: ["राहु", "#6A1B9A"], Ketu: ["केतु", "#7B4A1E"],
};
export const STAR_HI = ["अश्विनी","भरणी","कृत्तिका","रोहिणी","मृगशिरा","आर्द्रा","पुनर्वसु","पुष्य","आश्लेषा","मघा","पू०फा०","उ०फा०","हस्त","चित्रा","स्वाति","विशाखा","अनुराधा","ज्येष्ठा","मूल","पू०षा०","उ०षा०","श्रवण","धनिष्ठा","शतभिषा","पू०भा०","उ०भा०","रेवती"];
export const STAR_EN = ["Ashwini","Bharani","Krittika","Rohini","Mrigash.","Ardra","Punarv.","Pushya","Ashlesha","Magha","P.Phal.","U.Phal.","Hasta","Chitra","Swati","Vishakha","Anuradha","Jyeshtha","Mula","P.Ashad.","U.Ashad.","Shravana","Dhanish.","Shatabh.","P.Bhad.","U.Bhad.","Revati"];
export const starIndex = (n: string) => NAKSHATRAS_EN.indexOf(n === "Dhanishta" ? "Dhanishtha" : n);
export const dms = (deg: number) => `${String(Math.floor(deg)).padStart(2, "0")}:${String(Math.floor((deg % 1) * 60)).padStart(2, "0")}`;

// Houses run anticlockwise from the top diamond. Shape, then centre (diamonds) or the middle of the outer edge (triangles), in halves of the box.
type Shape = "diamond" | "top" | "bottom" | "left" | "right";
export const HOUSES: [Shape, number, number][] = [
  ["diamond", 1, 0.5], ["top", 0.5, 0], ["left", 0, 0.5], ["diamond", 0.5, 1], ["left", 0, 1.5], ["bottom", 0.5, 2],
  ["diamond", 1, 1.5], ["bottom", 1.5, 2], ["right", 2, 1.5], ["diamond", 1.5, 1], ["right", 2, 0.5], ["top", 1.5, 0],
];
// Where each house number goes: the corner of the house that points to the middle of the chart
export const NUM: [number, number][] = [[1, 0.87], [0.5, 0.36], [0.385, 0.5], [0.87, 1], [0.385, 1.5], [0.5, 1.66], [1, 1.14], [1.5, 1.66], [1.615, 1.5], [1.13, 1], [1.615, 0.5], [1.5, 0.36]];

/** Spots for n entries of w×h inside a house, shrinking until they fit. hw, hh: half the chart's width and height. */
export function place(shape: Shape, n: number, hw: number, hh: number, w: number, h: number) {
  for (let s = 1; ; s -= 0.05) {
    const W = w * s, H = h * s, spots: [number, number][] = [];
    const row = (y: number, width: number) => {
      const c = Math.max(0, Math.min(n - spots.length, Math.floor(width / W)));
      for (let i = 0; i < c; i++) spots.push([(i - (c - 1) / 2) * W, y]);
    };
    if (shape === "diamond") {
      for (let rows = 1; rows * H < hh * 0.72 && spots.length < n; rows++) {
        spots.length = 0;
        // a little away from the middle of the chart, where the house number sits
        for (let r = 0; r < rows; r++) { const y = (r - (rows - 1) / 2) * H; row(y, hw * (1 - (Math.abs(y) + H / 2) / (hh / 2))); }
      }
    } else if (shape === "top" || shape === "bottom") {
      for (let y = 4; y + H < hh * 0.31; y += H) row((y + H / 2) * (shape === "top" ? 1 : -1), hw * (1 - (y + H) / (hh / 2)));
    } else {
      const deep = (hw / 2) * 0.66, rows = Math.min(n, Math.floor((hh * (1 - (W + 5) / (hw / 2))) / H));
      if (W + 5 < deep) for (let r = 0; r < rows; r++) spots.push([(W / 2 + 5) * (shape === "left" ? 1 : -1), (r - (rows - 1) / 2) * H]);
    }
    if (spots.length >= n || s < 0.3) return { s, spots };
  }
}
