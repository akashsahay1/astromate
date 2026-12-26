// Lightweight Panchang — ported 1:1 from website/src/pages/Panchang.tsx (getPanchang) / src/lib/panchang.ts.
// It is a mean-motion approximation (no sunrise/ephemeris), same numbers as the website.

const tithisEn = [
  'Pratipada',
  'Dwitiya',
  'Tritiya',
  'Chaturthi',
  'Panchami',
  'Shashthi',
  'Saptami',
  'Ashtami',
  'Navami',
  'Dashami',
  'Ekadashi',
  'Dwadashi',
  'Trayodashi',
  'Chaturdashi',
  'Purnima',
  'Pratipada',
  'Dwitiya',
  'Tritiya',
  'Chaturthi',
  'Panchami',
  'Shashthi',
  'Saptami',
  'Ashtami',
  'Navami',
  'Dashami',
  'Ekadashi',
  'Dwadashi',
  'Trayodashi',
  'Chaturdashi',
  'Amavasya',
];
const tithisHi = [
  'प्रतिपदा',
  'द्वितीया',
  'तृतीया',
  'चतुर्थी',
  'पंचमी',
  'षष्ठी',
  'सप्तमी',
  'अष्टमी',
  'नवमी',
  'दशमी',
  'एकादशी',
  'द्वादशी',
  'त्रयोदशी',
  'चतुर्दशी',
  'पूर्णिमा',
  'प्रतिपदा',
  'द्वितीया',
  'तृतीया',
  'चतुर्थी',
  'पंचमी',
  'षष्ठी',
  'सप्तमी',
  'अष्टमी',
  'नवमी',
  'दशमी',
  'एकादशी',
  'द्वादशी',
  'त्रयोदशी',
  'चतुर्दशी',
  'अमावस्या',
];
const nakshatrasEn = [
  'Ashwini',
  'Bharani',
  'Krittika',
  'Rohini',
  'Mrigashira',
  'Ardra',
  'Punarvasu',
  'Pushya',
  'Ashlesha',
  'Magha',
  'Purva Phalguni',
  'Uttara Phalguni',
  'Hasta',
  'Chitra',
  'Swati',
  'Vishakha',
  'Anuradha',
  'Jyeshtha',
  'Mula',
  'Purva Ashadha',
  'Uttara Ashadha',
  'Shravana',
  'Dhanishtha',
  'Shatabhisha',
  'Purva Bhadrapada',
  'Uttara Bhadrapada',
  'Revati',
];
const nakshatrasHi = [
  'अश्विनी',
  'भरणी',
  'कृत्तिका',
  'रोहिणी',
  'मृगशिरा',
  'आर्द्रा',
  'पुनर्वसु',
  'पुष्य',
  'आश्लेषा',
  'मघा',
  'पूर्वा फाल्गुनी',
  'उत्तरा फाल्गुनी',
  'हस्त',
  'चित्रा',
  'स्वाति',
  'विशाखा',
  'अनुराधा',
  'ज्येष्ठा',
  'मूल',
  'पूर्वाषाढ़ा',
  'उत्तराषाढ़ा',
  'श्रवण',
  'धनिष्ठा',
  'शतभिषा',
  'पूर्वा भाद्रपद',
  'उत्तरा भाद्रपद',
  'रेवती',
];
const rashis = ['Mesha', 'Vrishabha', 'Mithuna', 'Karka', 'Simha', 'Kanya', 'Tula', 'Vrishchika', 'Dhanu', 'Makara', 'Kumbha', 'Meena'];
const yogas = [
  'Vishkambha',
  'Preeti',
  'Ayushman',
  'Saubhagya',
  'Shobhana',
  'Atiganda',
  'Sukarma',
  'Dhriti',
  'Shula',
  'Ganda',
  'Vriddhi',
  'Dhruva',
  'Vyaghata',
  'Harshana',
  'Vajra',
  'Siddhi',
  'Vyatipata',
  'Variyan',
  'Parigha',
  'Shiva',
  'Siddha',
  'Sadhya',
  'Shubha',
  'Shukla',
  'Brahma',
  'Indra',
  'Vaidhriti',
];
const karanas = ['Bava', 'Balava', 'Kaulava', 'Taitila', 'Gara', 'Vanija', 'Vishti', 'Shakuni', 'Chatushpada', 'Naga', 'Kinstughna'];
const masaEn = ['Chaitra', 'Vaishakha', 'Jyeshtha', 'Ashadha', 'Shravana', 'Bhadrapada', 'Ashwina', 'Kartika', 'Margashirsha', 'Pausha', 'Magha', 'Phalguna'];
const masaHi = ['चैत्र', 'वैशाख', 'ज्येष्ठ', 'आषाढ़', 'श्रावण', 'भाद्रपद', 'आश्विन', 'कार्तिक', 'मार्गशीर्ष', 'पौष', 'माघ', 'फाल्गुन'];
const varsEn = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const varsHi = ['रविवार', 'सोमवार', 'मंगलवार', 'बुधवार', 'गुरुवार', 'शुक्रवार', 'शनिवार'];
const pakshaEn = ['Shukla', 'Krishna'];
const pakshaHi = ['शुक्ल पक्ष', 'कृष्ण पक्ष'];
const moonPhases = ['🌑', '🌒', '🌓', '🌔', '🌕', '🌖', '🌗', '🌘'];
const _fixedFests = {
  '1-1': "New Year's Day",
  '1-14': 'Makar Sankranti',
  '1-15': 'Pongal',
  '1-26': 'Republic Day',
  '2-14': "Valentine's Day",
  '4-14': 'Baisakhi',
  '5-1': 'Labour Day',
  '6-21': 'Yoga Day',
  '8-15': 'Independence Day',
  '10-2': 'Gandhi Jayanti',
  '11-14': "Children's Day",
  '12-25': 'Christmas',
};
const _rahuStart = ['16:30', '07:30', '15:00', '12:00', '13:30', '10:30', '09:00'];
const _rahuEnd = ['18:00', '09:00', '16:30', '13:30', '15:00', '12:00', '10:30'];

int julianDay(int y, int m, int d) {
  final a = (14 - m) ~/ 12, yr = y + 4800 - a, mn = m + 12 * a - 3;
  var j = d + (153 * mn + 2) ~/ 5 + 365 * yr + yr ~/ 4;
  if (y > 1582 || (y == 1582 && m > 10) || (y == 1582 && m == 10 && d >= 15)) {
    j += -(yr ~/ 100) + yr ~/ 400 - 32045;
  } else {
    j -= 32083;
  }
  return j;
}

class Panchang {
  final int dow, tNum, pakshaNum, nNum, yNum, kNum, masaNum, samvat, rashiNum, rashiDeg;
  final double lunarAge;
  final String moonPhase;
  final List<String> fests;
  const Panchang._(
    this.dow,
    this.tNum,
    this.pakshaNum,
    this.nNum,
    this.yNum,
    this.kNum,
    this.masaNum,
    this.samvat,
    this.rashiNum,
    this.rashiDeg,
    this.lunarAge,
    this.moonPhase,
    this.fests,
  );

  String get vaar => varsEn[dow];
  String get vaarHi => varsHi[dow];
  String get tithi => tithisEn[tNum];
  String get tithiHi => tithisHi[tNum];
  String get paksha => pakshaEn[pakshaNum];
  String get pakshaHiName => pakshaHi[pakshaNum];
  String get nakshatra => nakshatrasEn[nNum];
  String get nakshatraHi => nakshatrasHi[nNum];
  String get yoga => yogas[yNum];
  String get karana => karanas[kNum];
  String get masa => masaEn[masaNum];
  String get masaHiName => masaHi[masaNum];
  String get rashi => rashis[rashiNum];
  String get rahuKaal => '${_rahuStart[dow]}–${_rahuEnd[dow]}';
  String get abhijit => '11:48–12:36';
}

/// Website range is 2020–2099 (rashi index goes negative before 2000 there too).
Panchang getPanchang(int year, int month, int day) {
  final jd = julianDay(year, month, day);
  final dow = (jd + 1) % 7;
  const syn = 29.53058867;
  final la = (jd - 2451550.1) % syn; // Dart % is already non-negative == JS ((x % s) + s) % s
  final tNum = (la / syn * 30).floor() % 30;
  final paksha = tNum < 15 ? 0 : 1;
  const nPer = 27.32166;
  final na = (jd - 2451549.5) % nPer;
  final nNum = (na / nPer * 27).floor();
  final yNum = ((jd - 2451545.0) % 27).floor() % 27;
  final kNum = (la / syn * 60).floor() % 11;
  // Same lunation clock as the tithi, so the month turns exactly at Shukla Pratipada (amanta)
  final masaNum = ((jd - 2451550.1) / syn).floor() % 12;
  final samvat = year + 57 + (month >= 4 ? 0 : -1);
  final moonPhase = moonPhases[(la / syn * 8).floor() % 8];
  final rashiNum = ((jd - 2451549.5) / 27.32166 * 12).floor() % 12;
  final rashiDeg = (((jd - 2451549.5) / 27.32166 * 360) % 30).floor();

  return Panchang._(dow, tNum, paksha, nNum, yNum, kNum, masaNum, samvat, rashiNum, rashiDeg, (la * 10).round() / 10, moonPhase,
      festivalsFor(month, day, tNum, masaNum, dow));
}

/// Festivals / vrat days. [tNum] 0 Shukla Pratipada … 29 Amavasya, [masaNum] amanta month (0 Chaitra), [dow] 0 Sunday.
List<String> festivalsFor(int month, int day, int tNum, int masaNum, int dow) {
  final fests = <String>[];
  final f = _fixedFests['$month-$day'];
  if (f != null) fests.add(f);
  void when(bool c, String name) {
    if (c) fests.add(name);
  }

  // tNum: 0 Shukla Pratipada … 14 Purnima, 15 Krishna Pratipada … 29 Amavasya. masaNum turns at the new moon
  // (amanta), so Krishna-paksha days before Diwali sit in Ashwina (6), as in amanta calendars.
  when(tNum == 14 && masaNum == 11, 'Holika Dahan');
  when(tNum == 15 && masaNum == 11, 'Holi');
  when(tNum == 0 && masaNum == 0, 'Gudi Padwa / Ugadi');
  when(tNum == 8 && masaNum == 0, 'Ram Navami');
  when(tNum == 2 && masaNum == 1, 'Akshaya Tritiya');
  when(tNum == 2 && masaNum == 4, 'Hariyali Teej');
  when(tNum == 22 && masaNum == 4, 'Janmashtami');
  when(tNum == 0 && masaNum == 6, 'Navratri Begin');
  when(tNum == 9 && masaNum == 6, 'Dussehra');
  when(tNum == 18 && masaNum == 6, 'Karwa Chauth');
  when(tNum == 27 && masaNum == 6, 'Dhanteras');
  when(tNum == 29 && masaNum == 6, 'Diwali');
  when(tNum == 0 && masaNum == 7, 'Govardhan Puja');
  when(tNum == 1 && masaNum == 7, 'Bhai Dooj');
  when(tNum == 5 && masaNum == 7, 'Chhath Puja');
  when(tNum == 28 && masaNum == 10, 'Maha Shivaratri');
  when((tNum == 12 || tNum == 27) && dow == 1, 'Soma Pradosh Vrat');
  when((tNum == 12 || tNum == 27) && dow != 1, 'Pradosh Vrat');
  when(tNum == 10 || tNum == 25, 'Ekadashi Vrat');
  when(tNum == 3, 'Vinayaka Chaturthi');
  return fests;
}
