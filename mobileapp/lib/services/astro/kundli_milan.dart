// Ashtakoot Guna Milan — Moon sidereal longitude (Meeus low-precision) + Lahiri ayanamsa.
// Faithful port of website/src/lib/kundliMilan.ts — keep the two in sync.
import 'dart:math' as math;

const _d2r = math.pi / 180;
double _norm360(double x) => ((x % 360) + 360) % 360;

double _julianDay(int y, int m, int d, double hourDecimal) {
  if (m <= 2) {
    y -= 1;
    m += 12;
  }
  final a = (y / 100).floor();
  final b = 2 - a + (a / 4).floor();
  return (365.25 * (y + 4716)).floorToDouble() + (30.6001 * (m + 1)).floorToDouble() + d + hourDecimal / 24 + b - 1524.5;
}

/// [dob] "YYYY-MM-DD", [tob] "HH:mm" in IST; null/empty → 12:00 noon.
double moonSiderealLongitude(String dob, [String? tob]) {
  final p = dob.split('-').map(int.parse).toList();
  var hh = 12, mm = 0;
  if (tob != null && tob.isNotEmpty) {
    final t = tob.split(':').map(int.parse).toList();
    hh = t[0];
    mm = t[1];
  }
  final jd = _julianDay(p[0], p[1], p[2], hh + mm / 60 - 5.5);
  final t = (jd - 2451545.0) / 36525;
  double pw(int n) => math.pow(t, n).toDouble();

  final lp = _norm360(218.3164477 + 481267.88123421 * t - 0.0015786 * t * t + pw(3) / 538841 - pw(4) / 65194000);
  final dd = _norm360(297.8501921 + 445267.1114034 * t - 0.0018819 * t * t + pw(3) / 545868 - pw(4) / 113065000);
  final m = _norm360(357.5291092 + 35999.0502909 * t - 0.0001536 * t * t + pw(3) / 24490000);
  final mp = _norm360(134.9633964 + 477198.8675055 * t + 0.0087414 * t * t + pw(3) / 69699 - pw(4) / 14712000);
  final f = _norm360(93.272095 + 483202.0175233 * t - 0.0036539 * t * t - pw(3) / 3526000 + pw(4) / 863310000);

  double s(double deg) => math.sin(deg * _d2r);
  final dL = 6.288774 * s(mp) + 1.274027 * s(2 * dd - mp) + 0.658314 * s(2 * dd) + 0.213618 * s(2 * mp) -
      0.185116 * s(m) - 0.114332 * s(2 * f) + 0.058793 * s(2 * dd - 2 * mp) + 0.057066 * s(2 * dd - m - mp) +
      0.053322 * s(2 * dd + mp) + 0.045758 * s(2 * dd - m) - 0.040923 * s(m - mp) - 0.03472 * s(dd) -
      0.030383 * s(m + mp) + 0.015327 * s(2 * dd - 2 * f) - 0.012528 * s(mp + 2 * f) + 0.01098 * s(mp - 2 * f) +
      0.010675 * s(4 * dd - mp) + 0.010034 * s(3 * mp) + 0.008548 * s(4 * dd - 2 * mp) - 0.007888 * s(2 * dd + m - mp);

  final ayanamsa = 23.853 + 0.013969 * (t * 100);
  return _norm360(_norm360(lp + dL) - ayanamsa);
}

const nakSpan = 360 / 27;
const padaSpan = nakSpan / 4;

class Nakshatra {
  final String name, gana, yoni, nadi;
  const Nakshatra(this.name, this.gana, this.yoni, this.nadi);
}

const nakshatras = [
  Nakshatra('Ashwini', 'Deva', 'Horse', 'Aadi'),
  Nakshatra('Bharani', 'Manushya', 'Elephant', 'Madhya'),
  Nakshatra('Krittika', 'Rakshasa', 'Sheep', 'Antya'),
  Nakshatra('Rohini', 'Manushya', 'Serpent', 'Antya'),
  Nakshatra('Mrigashira', 'Deva', 'Serpent', 'Madhya'),
  Nakshatra('Ardra', 'Manushya', 'Dog', 'Aadi'),
  Nakshatra('Punarvasu', 'Deva', 'Cat', 'Aadi'),
  Nakshatra('Pushya', 'Deva', 'Sheep', 'Madhya'),
  Nakshatra('Ashlesha', 'Rakshasa', 'Cat', 'Antya'),
  Nakshatra('Magha', 'Rakshasa', 'Rat', 'Antya'),
  Nakshatra('Purva Phalguni', 'Manushya', 'Rat', 'Madhya'),
  Nakshatra('Uttara Phalguni', 'Manushya', 'Cow', 'Aadi'),
  Nakshatra('Hasta', 'Deva', 'Buffalo', 'Aadi'),
  Nakshatra('Chitra', 'Rakshasa', 'Tiger', 'Madhya'),
  Nakshatra('Swati', 'Deva', 'Buffalo', 'Antya'),
  Nakshatra('Vishakha', 'Rakshasa', 'Tiger', 'Antya'),
  Nakshatra('Anuradha', 'Deva', 'Deer', 'Madhya'),
  Nakshatra('Jyeshtha', 'Rakshasa', 'Deer', 'Aadi'),
  Nakshatra('Mula', 'Rakshasa', 'Dog', 'Aadi'),
  Nakshatra('Purva Ashadha', 'Manushya', 'Monkey', 'Madhya'),
  Nakshatra('Uttara Ashadha', 'Manushya', 'Mongoose', 'Antya'),
  Nakshatra('Shravana', 'Deva', 'Monkey', 'Antya'),
  Nakshatra('Dhanishta', 'Rakshasa', 'Lion', 'Madhya'),
  Nakshatra('Shatabhisha', 'Rakshasa', 'Horse', 'Aadi'),
  Nakshatra('Purva Bhadrapada', 'Manushya', 'Lion', 'Aadi'),
  Nakshatra('Uttara Bhadrapada', 'Manushya', 'Cow', 'Madhya'),
  Nakshatra('Revati', 'Deva', 'Elephant', 'Antya'),
];

const rashis = ['Aries', 'Taurus', 'Gemini', 'Cancer', 'Leo', 'Virgo', 'Libra', 'Scorpio', 'Sagittarius', 'Capricorn', 'Aquarius', 'Pisces'];
const rashisHi = ['मेष', 'वृषभ', 'मिथुन', 'कर्क', 'सिंह', 'कन्या', 'तुला', 'वृश्चिक', 'धनु', 'मकर', 'कुम्भ', 'मीन'];
const rashiLords = ['Mars', 'Venus', 'Mercury', 'Moon', 'Sun', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn', 'Saturn', 'Jupiter'];
const _rashiVarna = ['Kshatriya', 'Vaishya', 'Shudra', 'Brahmin', 'Kshatriya', 'Vaishya', 'Shudra', 'Brahmin', 'Kshatriya', 'Vaishya', 'Shudra', 'Brahmin'];
const _varnaRank = {'Shudra': 1, 'Vaishya': 2, 'Kshatriya': 3, 'Brahmin': 4};
const _rashiVashyaGroup = ['Chatushpada', 'Chatushpada', 'Manav', 'Jalachar', 'Vanachar', 'Manav', 'Manav', 'Keeta', 'Chatushpada', 'Chatushpada', 'Manav', 'Jalachar'];

const _friend = {
  'Sun': ['Moon', 'Mars', 'Jupiter'],
  'Moon': ['Sun', 'Mercury'],
  'Mars': ['Sun', 'Moon', 'Jupiter'],
  'Mercury': ['Sun', 'Venus'],
  'Jupiter': ['Sun', 'Moon', 'Mars'],
  'Venus': ['Mercury', 'Saturn'],
  'Saturn': ['Mercury', 'Venus'],
};
const _enemy = {
  'Sun': ['Venus', 'Saturn'],
  'Moon': <String>[],
  'Mars': ['Mercury'],
  'Mercury': ['Moon'],
  'Jupiter': ['Mercury', 'Venus'],
  'Venus': ['Sun', 'Moon'],
  'Saturn': ['Sun', 'Moon', 'Mars'],
};
int _relationScore(String a, String b) => a == b || _friend[a]!.contains(b) ? 2 : (_enemy[a]!.contains(b) ? 0 : 1);

const _yoniEnemies = [['Cow', 'Tiger'], ['Horse', 'Buffalo'], ['Elephant', 'Lion'], ['Dog', 'Deer'], ['Serpent', 'Mongoose'], ['Rat', 'Cat']];
bool _isYoniEnemy(String a, String b) => _yoniEnemies.any((p) => (p[0] == a && p[1] == b) || (p[0] == b && p[1] == a));

const _vashyaMatrix = {
  'Chatushpada-Chatushpada': 2, 'Chatushpada-Manav': 1, 'Chatushpada-Jalachar': 1, 'Chatushpada-Vanachar': 0, 'Chatushpada-Keeta': 1,
  'Manav-Manav': 2, 'Manav-Jalachar': 1, 'Manav-Vanachar': 0, 'Manav-Keeta': 1,
  'Jalachar-Jalachar': 2, 'Jalachar-Vanachar': 0, 'Jalachar-Keeta': 1,
  'Vanachar-Vanachar': 2, 'Vanachar-Keeta': 0, 'Keeta-Keeta': 2,
};
int _vashyaScore(String g1, String g2) => _vashyaMatrix['$g1-$g2'] ?? _vashyaMatrix['$g2-$g1'] ?? 1;

class Chart {
  final double lon;
  final int nakIndex, pada, rashiIndex;
  const Chart(this.lon, this.nakIndex, this.pada, this.rashiIndex);
  Nakshatra get nak => nakshatras[nakIndex];
  String get rashi => rashis[rashiIndex];
  String get rashiHi => rashisHi[rashiIndex];
  String get rashiLord => rashiLords[rashiIndex];
}

Chart getChart(String dob, [String? tob]) {
  final lon = moonSiderealLongitude(dob, tob);
  return Chart(lon, (lon / nakSpan).floor(), ((lon % nakSpan) / padaSpan).floor() + 1, (lon / 30).floor());
}

class Person {
  final String name, gender, dob, pob;
  final String? tob;
  const Person({required this.name, required this.gender, required this.dob, this.tob, required this.pob});
}

class KootRow {
  final String name, nameHi, desc, descEn;
  final int max;
  final double pts;
  const KootRow(this.name, this.nameHi, this.max, this.pts, this.desc, this.descEn);
}

class MatchResult {
  final List<KootRow> rows;
  final double total;
  final Chart chartYou, chartPartner;
  const MatchResult(this.rows, this.total, this.chartYou, this.chartPartner);
}

MatchResult computeMatch(Person you, Person partner) {
  final cy = getChart(you.dob, you.tob);
  final cp = getChart(partner.dob, partner.tob);
  final rows = <KootRow>[];

  final varnaY = _rashiVarna[cy.rashiIndex], varnaP = _rashiVarna[cp.rashiIndex];
  rows.add(KootRow('Varna', 'वर्ण', 1, _varnaRank[varnaY]! >= _varnaRank[varnaP]! ? 1 : 0,
      'आध्यात्मिक अनुकूलता · $varnaY & $varnaP', 'Spiritual compatibility · $varnaY & $varnaP'));

  rows.add(KootRow('Vashya', 'वश्य', 2, _vashyaScore(_rashiVashyaGroup[cy.rashiIndex], _rashiVashyaGroup[cp.rashiIndex]).toDouble(),
      'आपसी आकर्षण और प्रभाव', 'Mutual attraction and influence'));

  double taraScore(int fromIdx, int toIdx) {
    final count = ((toIdx - fromIdx + 27) % 27) + 1;
    return const [2, 4, 6, 8, 9].contains(((count - 1) % 9) + 1) ? 1.5 : 0;
  }

  rows.add(KootRow('Tara', 'तारा', 3, taraScore(cy.nakIndex, cp.nakIndex) + taraScore(cp.nakIndex, cy.nakIndex),
      'स्वास्थ्य एवं कुशलता', 'Health and well-being'));

  final yoniPts = cy.nak.yoni == cp.nak.yoni ? 4.0 : (_isYoniEnemy(cy.nak.yoni, cp.nak.yoni) ? 0.0 : 2.0);
  rows.add(KootRow('Yoni', 'योनि', 4, yoniPts, 'शारीरिक अनुकूलता · ${cy.nak.yoni} & ${cp.nak.yoni}',
      'Physical compatibility · ${cy.nak.yoni} & ${cp.nak.yoni}'));

  // ponytail: JS Math.round and Dart round() agree here — values are always >= 0.
  final maitriPts = (((_relationScore(cy.rashiLord, cp.rashiLord) + _relationScore(cp.rashiLord, cy.rashiLord)) / 4) * 5).round();
  rows.add(KootRow('Graha Maitri', 'ग्रह मैत्री', 5, maitriPts.toDouble(), 'मानसिक अनुकूलता · ${cy.rashiLord} & ${cp.rashiLord}',
      'Mental compatibility · ${cy.rashiLord} & ${cp.rashiLord}'));

  final ganas = [cy.nak.gana, cp.nak.gana]..sort();
  final ganaPts = cy.nak.gana == cp.nak.gana ? 6.0 : (ganas.join('-') == 'Deva-Manushya' ? 5.0 : 0.0);
  rows.add(KootRow('Gana', 'गण', 6, ganaPts, 'स्वभाव · ${cy.nak.gana} & ${cp.nak.gana}', 'Temperament · ${cy.nak.gana} & ${cp.nak.gana}'));

  final d1 = ((cp.rashiIndex - cy.rashiIndex + 12) % 12) + 1;
  final d2 = ((cy.rashiIndex - cp.rashiIndex + 12) % 12) + 1;
  const bad = [2, 6, 8, 12];
  rows.add(KootRow('Bhakoot', 'भकूट', 7, bad.contains(d1) || bad.contains(d2) ? 0 : 7, 'प्रेम, परिवार एवं समृद्धि', 'Love, family and prosperity'));

  rows.add(KootRow('Nadi', 'नाड़ी', 8, cy.nak.nadi == cp.nak.nadi ? 0 : 8, 'वंश अनुकूलता · ${cy.nak.nadi} & ${cp.nak.nadi}',
      'Progeny and genetic compatibility · ${cy.nak.nadi} & ${cp.nak.nadi}'));

  final total = rows.fold<double>(0, (s, r) => s + r.pts);
  return MatchResult(rows, total, cy, cp);
}

enum VerdictTone { good, avg, bad }

class Verdict {
  final String label, sub, labelEn, subEn;
  final VerdictTone tone;
  const Verdict(this.label, this.sub, this.labelEn, this.subEn, this.tone);
}

Verdict verdictFor(double total) {
  if (total >= 28) return const Verdict('उत्तम मिलान', 'अधिकांश कूटों में मजबूत अनुकूलता दिख रही है।', 'Excellent match', 'Strong compatibility across most kootas.', VerdictTone.good);
  if (total >= 20) return const Verdict('अच्छा मिलान', 'सामान्यतः शुभ मिलान, कुछ बिंदुओं पर चर्चा उपयुक्त रहेगी।', 'Good match', 'Generally auspicious; a few points are worth discussing.', VerdictTone.good);
  if (total >= 14) return const Verdict('औसत मिलान', 'अनुकूल है, कमजोर पक्षों के लिए ज्योतिषी से परामर्श लें।', 'Average match', 'Compatible — consult an astrologer about the weaker areas.', VerdictTone.avg);
  return const Verdict('विचार आवश्यक', 'अनुकूलता कम है — विस्तृत परामर्श की सलाह दी जाती है।', 'Needs careful thought', 'Compatibility is low — a detailed consultation is recommended.', VerdictTone.bad);
}

/// "3:05 PM", "15:05", "15:05:00" → "15:05"; unparseable → null.
String? normalizeTime(String? raw) {
  final m = RegExp(r'^\s*(\d{1,2}):(\d{2})(?::\d{2})?\s*([AaPp][Mm])?\s*$').firstMatch(raw ?? '');
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final min = int.parse(m[2]!);
  final ap = m[3]?.toUpperCase();
  if (ap != null) {
    if (h < 1 || h > 12) return null;
    h = h % 12 + (ap == 'PM' ? 12 : 0);
  }
  if (h > 23 || min > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
}
