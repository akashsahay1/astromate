// Mobile numerology report — ported from website/src/components/NumerologyCalculator.tsx
// and website/src/data/numerologyCombos.ts (English strings only). Same maths, quirks included.

const _chaldean = {
  'A': 1,
  'I': 1,
  'J': 1,
  'Q': 1,
  'Y': 1,
  'B': 2,
  'K': 2,
  'R': 2,
  'C': 3,
  'G': 3,
  'L': 3,
  'S': 3,
  'D': 4,
  'M': 4,
  'T': 4,
  'E': 5,
  'H': 5,
  'N': 5,
  'X': 5,
  'U': 6,
  'V': 6,
  'W': 6,
  'O': 7,
  'Z': 7,
  'F': 8,
  'P': 8,
};

/// number -> (friends, enemies). Numbers missing here (0, master 11) have neither, as on the website.
const Map<int, (List<int>, List<int>)> friendshipChart = {
  1: ([1, 2, 3, 5, 6, 7, 9], [4, 8]),
  2: ([1, 2, 3, 5, 6, 7], [4, 8, 9]),
  3: ([1, 2, 3, 4, 5, 7, 9], [6, 8]),
  4: ([1, 3, 5, 6, 7], [2, 4, 8, 9]),
  5: ([1, 2, 3, 5, 6, 7, 9], [4, 8]),
  6: ([1, 2, 4, 5, 6, 7, 8, 9], [3]),
  7: ([1, 2, 3, 4, 5, 6, 7, 9], [8]),
  8: ([3, 5, 6, 7, 9], [1, 2, 4, 8]),
  9: ([1, 3, 5, 6, 7, 9], [2, 4, 8]),
};
List<int> friendsOf(int n) => friendshipChart[n]?.$1 ?? const [];
List<int> enemiesOf(int n) => friendshipChart[n]?.$2 ?? const [];

const planetNames = ['Zero', 'Sun', 'Moon', 'Jupiter', 'Rahu', 'Mercury', 'Venus', 'Ketu', 'Saturn', 'Mars'];

int _digitSum(String s) => s.split('').fold(0, (a, d) => a + (int.tryParse(d) ?? 0));

/// Website `calculateNumerology`: digit sum, reduced to one digit; keeps 11/22/33 unless [force].
int reduceNumber(String digits, {bool force = false}) {
  var sum = _digitSum(digits);
  while (sum > 9 && (force || (sum != 11 && sum != 22 && sum != 33))) {
    sum = _digitSum('$sum');
  }
  return sum;
}

/// Website `calculateNameNumber`: Chaldean letter values, always reduced to one digit (0 if no A-Z letters).
int nameNumber(String name) {
  var sum = name.toUpperCase().replaceAll(RegExp('[^A-Z]'), '').split('').fold(0, (a, c) => a + (_chaldean[c] ?? 0));
  while (sum > 9) {
    sum = _digitSum('$sum');
  }
  return sum;
}

class MobileReport {
  final String mobile; // 10 digits
  final int namank, moolank, bhagyank, mobileYog;
  const MobileReport({required this.mobile, required this.namank, required this.moolank, required this.bhagyank, required this.mobileYog});

  /// Digit at 1-based [position].
  int digit(int position) => int.parse(mobile[position - 1]);
  int get d7 => digit(7);
  int get d8 => digit(8);
  int get d9 => digit(9);
  int get d10 => digit(10);
}

/// Null when [mobile] does not have exactly 10 digits (website validation).
MobileReport? mobileReport({required String name, required DateTime dob, required String mobile}) {
  final m = mobile.replaceAll(RegExp(r'\D'), '');
  if (m.length != 10) return null;
  final day = dob.day.toString().padLeft(2, '0');
  final month = dob.month.toString().padLeft(2, '0');
  return MobileReport(
    mobile: m,
    namank: nameNumber(name),
    moolank: reduceNumber(day), // not forced: day 29 gives master 11, like the website
    bhagyank: reduceNumber('$day$month${dob.year}', force: true),
    mobileYog: reduceNumber(m, force: true),
  );
}

// ---------------- Adjacent-digit combinations ----------------

enum ComboType { good, mixed, bad }

typedef ComboInfo = ({String pair, ComboType type, String title, String benefit, String drawback});

/// Every adjacent pair of [mobile] that has an entry in the combination table, in order.
List<({String combo, String positions, ComboInfo info})> comboPairs(String mobile) => [
  for (var i = 0; i < mobile.length - 1; i++)
    if (comboInfo[mobile.substring(i, i + 2)] case final info?) (combo: mobile.substring(i, i + 2), positions: '${i + 1}-${i + 2}', info: info),
];

final Map<String, ComboInfo> comboInfo = {
  for (final e in _combos)
    for (final k in e.keys)
      k: (
        pair: e.keys.join(' / '),
        type: _badKeys.contains(k) ? ComboType.bad : (_goodKeys.contains(k) ? ComboType.good : e.type),
        title: e.title,
        benefit: e.benefit,
        drawback: e.drawback,
      ),
};

// ---------------- Compatibility / rules ----------------

enum Relation { good, bad, neutral }

/// Website CompatibilityCard `relation`.
(Relation, String) compatibility(int a, int b) {
  if (a == b) return (Relation.good, 'Same number (best)');
  if (friendsOf(a).contains(b)) return (Relation.good, 'Friend');
  if (enemiesOf(a).contains(b)) return (Relation.bad, 'Enemy');
  return (Relation.neutral, 'Neutral');
}

/// Website SpecialRulesCard `rel`.
(bool, String) _rel(int a, int b) {
  if (a == 0 || b == 0) return (false, '0 has no friendly numbers');
  if (a == b) return (true, 'Same number (best)');
  if (friendsOf(a).contains(b)) return (true, 'Friend');
  if (enemiesOf(a).contains(b)) return (false, 'Enemy');
  return (false, 'Neutral');
}

typedef RuleRow = ({bool ok, String title, String detail});

List<RuleRow> specialRules(MobileReport r) {
  RuleRow birth(int a, String title) {
    final (ok1, l1) = _rel(a, r.moolank);
    final (ok2, l2) = _rel(a, r.bhagyank);
    return (ok: ok1 || ok2, title: title, detail: 'Moolank ${r.moolank}: $l1 | Bhagyank ${r.bhagyank}: $l2');
  }

  RuleRow pair(int a, int b, String title) {
    final (ok, label) = _rel(a, b);
    return (ok: ok, title: title, detail: label);
  }

  return [
    birth(r.d7, '7th digit (${r.d7}) should be a friend of your birth numbers'),
    pair(r.d10, r.d7, '10th digit (${r.d10}) should be a friend of the 7th digit (${r.d7})'),
    pair(r.d8, r.d9, '8th digit (${r.d8}) should be a friend of the 9th digit (${r.d9})'),
    pair(r.d9, r.d8, '9th digit (${r.d9}) should be a friend of the 8th digit (${r.d8})'),
    birth(r.mobileYog, 'Mobile total (${r.mobileYog}) should be a friend of your birth numbers'),
  ];
}

/// Moolank -> (positions, digits): at least one of the positions should hold one of the digits.
const Map<int, (List<int>, List<int>)> moolankRules = {
  1: ([5, 9], [3, 9]),
  2: ([2, 7], [1, 5]),
  3: ([3, 6, 9], [1, 5, 3, 9]),
  4: ([5, 7], [1, 9, 6]),
  5: ([2, 7, 9], [1, 5, 3]),
  6: ([3, 6, 9], [5, 9, 6]),
  7: ([3, 5, 8], [1, 7, 9, 6]),
  8: ([3, 5, 8], [5, 3, 6]),
  9: ([2, 6, 9], [1, 3, 9]),
};

// ---------------- Recommendations ----------------

List<int> commonFriends(int moolank, int bhagyank) => [
  for (final d in friendsOf(moolank))
    if (friendsOf(bhagyank).contains(d)) d,
];

/// Numbers to avoid: enemies of either, de-duplicated in first-seen order.
List<int> avoidNumbers(int moolank, int bhagyank) => {...enemiesOf(moolank), ...enemiesOf(bhagyank)}.toList();

/// Website `generateCombinations`: up to 6 suggested last-4-digit sets [pos7, pos8, pos9, pos10].
/// Same loop as the website, including stopping early once a rotation repeats an earlier set.
List<List<int>> suggestedEndings(List<int> friends) {
  if (friends.isEmpty) return [];
  const priorities = [
    [3, 5, 1, 7, 9, 6, 2],
    [1, 5, 3, 9, 6, 7, 2],
    [6, 5, 3, 1, 9, 7, 2],
    [5, 1, 9, 3, 6, 7, 2],
  ];
  int best(List<int> p) => p.firstWhere(friends.contains, orElse: () => friends.first);
  final out = <List<int>>[];
  final used = <String>{};
  var strategy = 0;
  for (var attempts = 0; out.length < 6 && attempts < 50; attempts++) {
    final combo = strategy == 0 ? [for (final p in priorities) best(p)] : [for (var i = 0; i < 4; i++) friends[(strategy - 1 + i) % friends.length]];
    if (used.add(combo.join())) {
      out.add(combo);
      strategy++;
    }
  }
  return out;
}

/// Long analysis of [digit] at [position] (7-10).
String positionText(int position, int digit) => _positionText[position]?[digit] ?? 'Analysis in progress...';

/// Short reason for suggesting [digit] at [position] (7-10).
String positionReason(int position, int digit) => _positionReason[digit]?[position - 7] ?? 'This digit is auspicious.';

const _positionText = {
  7: {
    1: 'Sun (1) gives you authority and leadership in conversation. You state your views clearly and firmly. People take you seriously and you naturally become an authority figure. Your communication style reflects confidence and determination.',
    2: 'Moon (2) gives you emotional intelligence and sensitivity. You understand people\'s feelings and connect with them empathetically. Your communication style is gentle and caring.',
    3: 'Jupiter (3) gives you wisdom, knowledge and guru-like qualities. Whatever you say is educational and insightful. People follow your advice and see you as a mentor.',
    4: 'Rahu (4) gives you an unconventional, unique communication style. You speak from different perspectives, and your words carry mystery and intrigue.',
    5: 'Mercury (5) gives you exceptional communication skills, quick thinking and versatility. You are witty and intelligent in conversation. This is the most auspicious digit for sales, marketing and networking.',
    6: 'Venus (6) gives you charm, grace and magnetic appeal. Your communication style is pleasant and engaging, and people enjoy talking to you.',
    7: 'Ketu (7) gives you spiritual wisdom, deep thinking and a unique perspective. You don\'t stay on the surface; you explore the deeper meaning.',
    8: 'Saturn (8) gives you discipline, structure and authority. You speak in a systematic, organised way, and your communication has seriousness and depth.',
    9: 'Mars (9) gives you energy, passion and enthusiasm. You speak with zeal and excitement, and your communication style has fire and intensity.',
    0: 'Zero (0) symbolises complete potential and infinite possibilities. You take a balanced, holistic approach.',
  },
  8: {
    1: 'Sun (1) brings power and authority to your communication style. You speak directly and clearly, and people see you as decisive and strong-minded.',
    2: 'Moon (2) brings empathy, compassion and understanding to your words. You listen patiently and offer people emotional support.',
    3: 'Jupiter (3) brings intellectual depth and a philosophical approach to your communication. You are skilled at explaining complex ideas simply.',
    4: 'Rahu (4) brings innovation and creativity to your words. You suggest unconventional solutions, and your communication has an element of surprise.',
    5: 'Mercury (5) makes your communication smart, effective and result-oriented. You get your point across clearly in few words. This is the most powerful digit for business communication.',
    6: 'Venus (6) brings sweetness, politeness and appeal to your communication. You speak tactfully and don\'t offend people.',
    7: 'Ketu (7) brings depth, mystery and a philosophical touch to your words. You see things from a different perspective.',
    8: 'Saturn (8) brings maturity, discipline and practicality to your words. You take a realistic, grounded approach, and your communication is honest and direct.',
    9: 'Mars (9) brings confidence, boldness and assertiveness to your communication. You speak your mind fearlessly.',
    0: 'Zero (0) makes your communication universal and all-encompassing.',
  },
  9: {
    1: 'With Sun (1), people see you as a successful, influential and impressive person. Your image is authoritative and respectable.',
    2: 'With Moon (2), people see you as caring, supportive and trustworthy. You come across as reliable and understanding.',
    3: 'With Jupiter (3), people see you as a scholar, a wise person and an expert. Your reputation is authoritative and respectable.',
    4: 'With Rahu (4), people see you as innovative, modern and forward-thinking. Your image is cutting-edge and progressive.',
    5: 'With Mercury (5), people see you as intelligent, sharp and business-savvy. You come across as a smart, capable professional.',
    6: 'With Venus (6), people see your services as premium, luxurious and high-quality. Your image is elegant and sophisticated.',
    7: 'With Ketu (7), people see you as unique, different and special. Your image is unconventional and mysterious.',
    8: 'With Saturn (8), people see you as experienced, reliable and established. Your image is traditional and trustworthy.',
    9: 'With Mars (9), people see you as powerful, effective and result-oriented. You come across as strong and capable.',
    0: 'With Zero (0), people see you as complete, balanced and well-rounded.',
  },
  10: {
    1: 'Sun (1) gives callers the energy to take immediate action. When someone talks to you, they find the ability to make decisions.',
    2: 'Moon (2) leaves callers with a sense of emotional satisfaction and peace. After the conversation they feel understood and supported.',
    3: 'Jupiter (3) gives callers clarity and the right direction. After the conversation they feel confident and enlightened.',
    4: 'Rahu (4) sparks curiosity and a sense of exploration in callers. After the conversation they feel motivated to try something new.',
    5: 'Mercury (5) gives callers the energy to act quickly and make smart decisions. This is the most auspicious digit for business and commerce.',
    6: 'Venus (6) gives callers satisfaction, pleasure and a positive experience. After the conversation they feel happy and content.',
    7: 'Ketu (7) brings a sense of transformation and realisation to callers. After the conversation they start thinking differently.',
    8: 'Saturn (8) gives callers a sense of stability and long-term commitment. After the conversation they feel secure and grounded.',
    9: 'Mars (9) gives universal energy and complete satisfaction. This number symbolises completion and fulfilment.',
    0: 'Zero (0) gives callers a feeling of infinite possibilities and endless potential.',
  },
};

const _positionReason = {
  1: [
    'Sun (1) gives you authority and leadership in conversation.',
    'Sun (1) brings power and authority to your communication style.',
    'With Sun (1), people see you as a successful person.',
    'Sun (1) gives callers the energy to take immediate action.',
  ],
  2: [
    'Moon (2) gives you emotional intelligence.',
    'Moon (2) brings empathy to your words.',
    'With Moon (2), people see you as caring.',
    'Moon (2) gives emotional satisfaction.',
  ],
  3: [
    'Jupiter (3) gives you wisdom and knowledge.',
    'Jupiter (3) brings intellectual depth.',
    'With Jupiter (3), people see you as an expert.',
    'Jupiter (3) provides clarity.',
  ],
  4: [
    'Rahu (4) gives you a unique communication style.',
    'Rahu (4) brings innovation and creativity.',
    'With Rahu (4), people see you as innovative.',
    'Rahu (4) sparks curiosity.',
  ],
  5: [
    'Mercury (5) gives you exceptional communication skills.',
    'Mercury (5) makes your communication smart.',
    'With Mercury (5), people see you as intelligent.',
    'Mercury (5) gives the energy for quick action.',
  ],
  6: [
    'Venus (6) gives you charm and grace.',
    'Venus (6) brings sweetness and politeness.',
    'With Venus (6), people see your services as premium.',
    'Venus (6) provides satisfaction.',
  ],
  7: [
    'Ketu (7) gives you spiritual wisdom.',
    'Ketu (7) brings depth and mystery.',
    'With Ketu (7), people see you as unique.',
    'Ketu (7) creates a feeling of transformation.',
  ],
  8: [
    'Saturn (8) gives you discipline.',
    'Saturn (8) brings maturity and discipline.',
    'With Saturn (8), people see you as reliable.',
    'Saturn (8) gives a feeling of stability.',
  ],
  9: [
    'Mars (9) gives you energy and passion.',
    'Mars (9) brings confidence and boldness.',
    'With Mars (9), people see you as powerful.',
    'Mars (9) gives complete satisfaction.',
  ],
  0: [
    'Zero (0) symbolises complete potential.',
    'Zero (0) makes communication universal.',
    'With Zero (0), people see you as balanced.',
    'Zero (0) gives infinite possibilities.',
  ],
};

const _combos = <({List<String> keys, ComboType type, String title, String benefit, String drawback})>[
  (
    keys: ['12'],
    type: ComboType.good,
    title: 'Leadership & Growth',
    benefit: 'Boosts confidence, opens new opportunities and brings financial progress through hard work.',
    drawback: 'Ego and hasty decisions can sometimes cause losses.',
  ),
  (
    keys: ['21'],
    type: ComboType.bad,
    title: 'High Expenses / Money Saving Problems / Financial Struggles',
    benefit: 'Hard work and contacts create avenues of income.',
    drawback: 'Brings excessive spending, an inability to save and constant financial struggle.',
  ),
  (
    keys: ['23', '32'],
    type: ComboType.good,
    title: 'Opportunity, Communication, Networking',
    benefit: 'Gives the most support and opportunities — boosts communication, popularity and social support.',
    drawback: 'Too much social activity can scatter your focus and time.',
  ),
  (
    keys: ['14', '41'],
    type: ComboType.mixed,
    title: 'New Opportunities & Intelligence (with caution)',
    benefit: 'Practical progress in business and career; success in technical and innovative work.',
    drawback: 'Tendency toward unplanned spending and financial imbalance — keeping a budget is essential.',
  ),
  (
    keys: ['24', '42'],
    type: ComboType.mixed,
    title: 'Support from People & Relationships',
    benefit: 'Helpful for relationships and steady progress; gives balanced growth.',
    drawback: 'The Moon-Rahu yoga can cause mental stress, confusion and sleep problems.',
  ),
  (
    keys: ['46', '64'],
    type: ComboType.mixed,
    title: 'Stability, Leadership, Authority',
    benefit: 'Strengthens financial growth and leadership ability.',
    drawback: 'Possible problems with skin, digestion and the rectum (including piles).',
  ),
  (
    keys: ['50', '05'],
    type: ComboType.good,
    title: 'Business Expansion, Money Flow',
    benefit: 'Excellent for business growth and new opportunities; keeps money flowing.',
    drawback: 'Too many zeros can scatter energy — delays in decisions.',
  ),
  (
    keys: ['15', '51'],
    type: ComboType.good,
    title: 'Wealth, Popularity & Recognition',
    benefit: 'Brings wealth, prestige and financial strength; you reap the full reward of your efforts.',
    drawback: 'Tendency to overspend on show and luxury.',
  ),
  (
    keys: ['33'],
    type: ComboType.good,
    title: 'Client Support, Service, Reputation',
    benefit: 'Very beneficial for public relations, teaching and reputation.',
    drawback: 'A habit of giving too much advice can make others dependent on you.',
  ),
  (
    keys: ['34', '43'],
    type: ComboType.bad,
    title: 'Respiratory Sensitivity',
    benefit: 'Gives deep thinking in technical and research work.',
    drawback: 'May indicate a tendency toward breathing problems and allergies.',
  ),
  (
    keys: ['29', '92'],
    type: ComboType.good,
    title: 'Wealth & Success',
    benefit: 'Attracts financial gains, business growth and material comforts.',
    drawback: 'Emotional ups and downs and conflicts from haste are possible.',
  ),
  (
    keys: ['13'],
    type: ComboType.good,
    title: 'Lasting Success After Struggle',
    benefit: 'Gives an independent, determined nature; steady effort brings lasting success in career and life.',
    drawback: 'Early delays and obstacles are possible — be patient.',
  ),
  (
    keys: ['31'],
    type: ComboType.good,
    title: 'Success Through Knowledge & Communication',
    benefit:
        'Supports career growth, promotions and professional success. Gives strong communication, advisory and influencing skills — excellent for jobs, consultants, advisors, mentors and government roles.',
    drawback: 'Even when wise and practical, over-analysis can sometimes delay decisions.',
  ),
  (
    keys: ['59', '95'],
    type: ComboType.good,
    title: 'Security & Prosperity',
    benefit: 'Gives financial security, stabilises income and brings long-term prosperity.',
    drawback: 'May increase the pull toward risky investments.',
  ),
  (
    keys: ['66'],
    type: ComboType.good,
    title: 'Luxury & Abundance',
    benefit: 'Creates yogas for comfort, luxury and property; strengthens your finances.',
    drawback: 'Tendency toward indulgence and wasteful spending.',
  ),
  (
    keys: ['69', '96'],
    type: ComboType.mixed,
    title: 'Creativity & Professional Focus',
    benefit: 'Good prospects of success in art, design, media, advertising and entertainment.',
    drawback: 'Possible disputes involving the opposite sex and mental instability.',
  ),
  (
    keys: ['78', '87'],
    type: ComboType.mixed,
    title: 'Relationship & Industry Focus',
    benefit: 'Excellent for spiritual healing, energy healing, meditation, counselling and guidance.',
    drawback: 'Can bring distance in relationships, loneliness and karmic delays.',
  ),
  (
    keys: ['79', '97'],
    type: ComboType.mixed,
    title: 'Suited to Healthcare & Related Professions',
    benefit: 'Auspicious for medical and healthcare careers; keeps you mindful of blood-related health.',
    drawback: 'Tendency toward blood-related problems — regular check-ups are essential.',
  ),
  (
    keys: ['36', '63'],
    type: ComboType.good,
    title: 'Versatile & Spiritual Combination',
    benefit: 'Multi-talented, religious and spiritual nature; values ethics.',
    drawback: 'Jupiter-Venus friction brings pressure from expenses and family expectations.',
  ),
  (
    keys: ['37', '73'],
    type: ComboType.good,
    title: 'Knowledge & Success Combination',
    benefit: 'Success through knowledge, experience and intelligence; recognition in guidance and education.',
    drawback: 'Over-analysis can delay decisions.',
  ),
  (
    keys: ['38', '83'],
    type: ComboType.good,
    title: 'Consultant & Real Estate Combination',
    benefit: 'Excellent for consulting, real estate, property, construction and infrastructure.',
    drawback: 'Heavy workload brings stress and the burden of responsibility.',
  ),
  (
    keys: ['47'],
    type: ComboType.good,
    title: 'Intelligent & Analytical Personality',
    benefit: 'Performs well in the service industry, consulting, education and research; strong problem-solving ability.',
    drawback: 'An introverted nature and excessive doubt can cause mental fatigue.',
  ),
  (
    keys: ['74'],
    type: ComboType.bad,
    title: 'Over-analysis & Slow Progress',
    benefit: 'Gives deep thinking and analytical ability.',
    drawback: 'Overthinking can delay decisions, cause mental fatigue and hold back progress.',
  ),
  (
    keys: ['49', '94'],
    type: ComboType.good,
    title: 'Success Through Consistent Hard Work',
    benefit: 'Good opportunities in government service, defence, aviation, hospitality and healthcare.',
    drawback: 'Success comes late — discipline and patience are essential.',
  ),
  (
    keys: ['25', '52'],
    type: ComboType.good,
    title: 'Strategic Thinker & Advisor',
    benefit: 'Ability to offer practical solutions, a logical outlook and long-term relationships.',
    drawback: 'Being overly practical can create emotional distance.',
  ),
  (
    keys: ['55'],
    type: ComboType.good,
    title: 'Excellent Communication',
    benefit: 'Auspicious for business, marketing, sales and public dealing; improves understanding in relationships.',
    drawback: 'Restlessness and multitasking can scatter your energy.',
  ),
  (
    keys: ['89', '98'],
    type: ComboType.good,
    title: 'Authority & Professional Success',
    benefit: 'Excellent for legal advisors, business consultants and professional experts; brings high positions.',
    drawback: 'Possible disagreements with siblings and increased aggression.',
  ),
  (
    keys: ['57', '75'],
    type: ComboType.good,
    title: 'Excellent Communication & Leadership',
    benefit: 'Suited to marketing, sales, education, media and counselling; potential to become a coach.',
    drawback: 'Overconfidence can sometimes come across as domineering.',
  ),
  (
    keys: ['68', '86'],
    type: ComboType.mixed,
    title: 'A Combination Made for Healthcare Professionals',
    benefit: 'Favourable for doctors, nurses, surgeons, physiotherapy and therapy.',
    drawback: 'If you are not in healthcare, you may face repeated health challenges.',
  ),
  (
    keys: ['17', '71'],
    type: ComboType.good,
    title: 'Auspicious for Jobs & the Service Sector',
    benefit: 'Supports career progress, advancement and stability.',
    drawback: 'Not as favourable for independent business — avoid risks.',
  ),
  (
    keys: ['19', '91'],
    type: ComboType.good,
    title: 'Auspicious for Business & Entrepreneurship',
    benefit: 'Supports leadership, business expansion and new opportunities.',
    drawback: 'Overly aggressive decisions and clashes with competitors.',
  ),
  (
    keys: ['16', '61'],
    type: ComboType.bad,
    title: 'Obstacles in Health, Wealth & Relationships',
    benefit: 'Encourages introspection and caution; teaches restraint.',
    drawback: 'Urinary tract issues (UTI), financial challenges, job setbacks, risk of accidents, and effects on relationships and your spouse\'s health.',
  ),
  (
    keys: ['18', '81'],
    type: ComboType.bad,
    title: 'Sun-Saturn — Not Good for Father-Son Relations',
    benefit: 'Lasting success is possible, though late, through hard work and discipline.',
    drawback: 'Financial struggle, debt, money loss, delayed progress and disagreements with your father.',
  ),
  (
    keys: ['27', '72'],
    type: ComboType.bad,
    title: 'Missed Opportunities',
    benefit: 'Enhances intuition and spiritual inclination.',
    drawback: 'Wrong decisions can lead to missed opportunities and financial loss.',
  ),
  (
    keys: ['35', '53'],
    type: ComboType.bad,
    title: 'Financial Imbalance',
    benefit: 'Gives good communication and networking ability.',
    drawback: 'High spending, low savings — a tendency for money flow to get blocked.',
  ),
  (
    keys: ['67', '76'],
    type: ComboType.good,
    title: 'Prosperity in Married Life',
    benefit: 'Brings depth in relationships, stability in marriage and financial prosperity.',
    drawback: 'Busy schedules can reduce communication — make time for each other.',
  ),
  (
    keys: ['48', '84'],
    type: ComboType.bad,
    title: 'Stress & Long-term Challenges',
    benefit: 'Builds endurance and patience in difficult situations.',
    drawback: 'Mental pressure, anxiety, long-term health problems and a tendency toward accidents.',
  ),
  (
    keys: ['44'],
    type: ComboType.bad,
    title: 'Double Rahu — Avoid Using',
    benefit: 'No real benefit — only an excessive appetite for risk.',
    drawback: 'Obstacles, instability and negativity; sudden losses, mental stress and confusion.',
  ),
  (
    keys: ['28', '82'],
    type: ComboType.bad,
    title: 'Moon-Saturn — Emotional Heaviness',
    benefit: 'Gives seriousness and a sense of responsibility.',
    drawback: 'Tendency toward sadness, loneliness and mental stress.',
  ),
  (
    keys: ['26', '62'],
    type: ComboType.bad,
    title: 'Moon-Venus Imbalance',
    benefit: 'Increases interest in art and beauty.',
    drawback: 'Emotional dependence and ups and downs in relationships.',
  ),
  (
    keys: ['45', '54'],
    type: ComboType.bad,
    title: 'Rahu-Mercury — Unstable Decisions',
    benefit: 'Sharp mind and interest in new technology.',
    drawback: 'Possible losses from haste, rumours and bad advice.',
  ),
  (
    keys: ['10', '20', '30', '40', '60', '70', '80', '90'],
    type: ComboType.bad,
    title: 'Combinations with Zero',
    benefit: 'Results can grow when a digit\'s energy gets direction.',
    drawback: 'Zero drains energy — causes delays and instability in results.',
  ),
  (
    keys: ['11'],
    type: ComboType.good,
    title: 'Intuition & Spiritual Power',
    benefit: 'Master number — gives intuition, mental strength and spiritual growth.',
    drawback: 'Excessive sensitivity can affect decisions.',
  ),
  (
    keys: ['22'],
    type: ComboType.good,
    title: 'Master Builder — Great Achievements',
    benefit: 'Brings big goals, systematic building and lasting success.',
    drawback: 'You may feel burdened by overwork and responsibility.',
  ),
  (
    keys: ['39'],
    type: ComboType.good,
    title: 'Creativity & Vision',
    benefit: 'Brings success in art, education and guidance work.',
    drawback: 'Too much deliberation can delay decisions.',
  ),
  (
    keys: ['56'],
    type: ComboType.bad,
    title: 'Unstable Decisions & Scattered Energy',
    benefit: 'Gives interest in technology and new ideas.',
    drawback: 'Hasty decisions, scattered money and disagreements with friends are possible.',
  ),
  (
    keys: ['58'],
    type: ComboType.bad,
    title: 'Financial Irregularity',
    benefit: 'Hard work creates income opportunities.',
    drawback: 'Uncontrolled spending, difficulty saving and delays in plans.',
  ),
  (
    keys: ['77'],
    type: ComboType.good,
    title: 'Spiritual & Communication Power',
    benefit: 'Brings outstanding success in guidance, counselling, education and media.',
    drawback: 'Overconfidence can sometimes make you dominate others.',
  ),
  (
    keys: ['85'],
    type: ComboType.bad,
    title: 'Saturn-Mercury — Struggle & Delays',
    benefit: 'Lasting success is possible through discipline and hard work.',
    drawback: 'Tendency toward delays in work, financial pressure and mental stress.',
  ),
  (
    keys: ['88'],
    type: ComboType.good,
    title: 'Combination of Wealth & Authority',
    benefit: 'Brings financial growth, high positions and administrative power.',
    drawback: 'Harsh behaviour and constant workload can cause stress.',
  ),
  (
    keys: ['93'],
    type: ComboType.good,
    title: 'Service & Prosperity',
    benefit: 'Brings financial prosperity along with social service, healthcare and religious work.',
    drawback: 'Helping others may take up too much of your own time and money.',
  ),
  (
    keys: ['99'],
    type: ComboType.good,
    title: 'Humanity & Fulfilment',
    benefit: 'Brings philanthropy, generosity and respect; leads work to completion.',
    drawback: 'Emotional decisions can sometimes cause losses.',
  ),
];

const _goodKeys = {
  '11',
  '12',
  '13',
  '15',
  '17',
  '19',
  '22',
  '23',
  '25',
  '29',
  '31',
  '32',
  '33',
  '36',
  '37',
  '38',
  '39',
  '47',
  '49',
  '51',
  '52',
  '55',
  '57',
  '59',
  '63',
  '67',
  '69',
  '71',
  '73',
  '75',
  '76',
  '77',
  '78',
  '83',
  '87',
  '88',
  '91',
  '92',
  '93',
  '94',
  '95',
  '96',
  '99',
};

const _badKeys = {
  '14',
  '16',
  '18',
  '21',
  '24',
  '26',
  '27',
  '28',
  '34',
  '35',
  '41',
  '42',
  '43',
  '44',
  '45',
  '46',
  '48',
  '53',
  '54',
  '56',
  '58',
  '61',
  '62',
  '64',
  '68',
  '72',
  '74',
  '79',
  '81',
  '82',
  '84',
  '85',
  '86',
  '89',
  '97',
  '98',
};
