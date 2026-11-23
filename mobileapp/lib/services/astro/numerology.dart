// Lo Shu Grid + Lucky Number — ported from website/src/pages/LoShuGrid.tsx and LuckyNumber.tsx.

int _digitSum(int n) => n.toString().split('').fold(0, (s, d) => s + int.parse(d));

int _reduce(int n) {
  while (n > 9) {
    n = _digitSum(n);
  }
  return n;
}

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

class LoShuResult {
  final List<int> allDigits;
  final int driverNumber, conductorNumber, conductorSum, kuaNumber, nameNumber, nameSum;
  final String kuaCalculation;
  final List<String> nameBreakdown;
  final Map<int, int> frequency; // 1..9 -> count in DOB
  const LoShuResult({
    required this.allDigits,
    required this.driverNumber,
    required this.conductorNumber,
    required this.conductorSum,
    required this.kuaNumber,
    required this.kuaCalculation,
    required this.nameNumber,
    required this.nameSum,
    required this.nameBreakdown,
    required this.frequency,
  });

  List<int> get missing => [
    for (var i = 1; i <= 9; i++)
      if (frequency[i] == 0) i,
  ];
  int planeCount(List<int> nums) => nums.fold(0, (s, n) => s + (frequency[n] ?? 0));
}

/// Same arithmetic as the website, quirks included (the Kua base is reduced only once, e.g. 1999 -> 28 -> 10).
LoShuResult loShu({required String name, required DateTime dob, required bool male}) {
  final day = dob.day.toString().padLeft(2, '0');
  final month = dob.month.toString().padLeft(2, '0');
  final year = dob.year.toString();
  final allDigits = (day + month + year).split('').map(int.parse).toList();

  final letters = name.toUpperCase().replaceAll(RegExp('[^A-Z]'), '');
  var nameSum = 0;
  final breakdown = <String>[];
  for (final l in letters.split('')) {
    final v = _chaldean[l] ?? 0;
    nameSum += v;
    breakdown.add('$l=$v');
  }

  final daySum = _digitSum(int.parse(day));
  final driver = daySum > 9 ? _digitSum(daySum) : daySum;
  final conductorSum = allDigits.fold(0, (s, d) => s + d);

  final yearSum = _digitSum(int.parse(year));
  final kuaBase = yearSum > 9 ? _digitSum(yearSum) : yearSum;
  int kua;
  String kuaCalc;
  if (male) {
    kua = 11 - kuaBase;
    kuaCalc = '11 - $kuaBase = $kua';
    if (kua > 9) {
      final temp = kua;
      kua = _digitSum(kua);
      kuaCalc = '11 - $kuaBase = $temp → $kua';
    }
  } else {
    kua = 4 + kuaBase;
    kuaCalc = '4 + $kuaBase = $kua';
    if (kua > 9) {
      final temp = kua;
      kua = _digitSum(kua);
      kuaCalc = '4 + $kuaBase = $temp → ${temp.toString().split('').join('+')} = $kua';
    }
  }

  return LoShuResult(
    allDigits: allDigits,
    driverNumber: driver,
    conductorNumber: _reduce(conductorSum),
    conductorSum: conductorSum,
    kuaNumber: kua,
    kuaCalculation: kuaCalc,
    nameNumber: _reduce(nameSum),
    nameSum: nameSum,
    nameBreakdown: breakdown,
    frequency: {for (var i = 1; i <= 9; i++) i: allDigits.where((d) => d == i).length},
  );
}

const loShuLayout = [
  [4, 9, 2],
  [3, 5, 7],
  [8, 1, 6],
];

const loShuPlanets = {
  1: ('Sun', 'सूर्य'),
  2: ('Moon', 'चंद्र'),
  3: ('Jupiter', 'बृहस्पति'),
  4: ('Rahu', 'राहु'),
  5: ('Mercury', 'बुध'),
  6: ('Venus', 'शुक्र'),
  7: ('Ketu', 'केतु'),
  8: ('Saturn', 'शनि'),
  9: ('Mars', 'मंगल'),
};

typedef LoShuPlane = ({String title, String emoji, List<int> numbers, String description, String strong, String weak});

const List<LoShuPlane> loShuPlanes = [
  (
    title: '4-3-8: Thought Plane',
    emoji: '🧠',
    numbers: [4, 3, 8],
    description: 'Mental power and the ability to think. This plane reflects your intellect, analytical thinking and mental clarity.',
    strong: 'Deep thinkers, philosophers, strategists. Excellent at analysing complex situations.',
    weak: 'Confusion, lack of clarity or difficulty making decisions. Analytical skills need developing.',
  ),
  (
    title: '9-5-1: Willpower Plane',
    emoji: '💪',
    numbers: [9, 5, 1],
    description: 'Determination and willpower. This plane reflects your inner strength, courage and resolve to reach your goals.',
    strong: 'Natural leaders with strong self-confidence. They face challenges head-on and inspire others.',
    weak: 'Lack of confidence or dependence on others. Need to build confidence and take more initiative.',
  ),
  (
    title: '2-7-6: Action Plane',
    emoji: '🎯',
    numbers: [2, 7, 6],
    description: 'Practical action and execution. This plane reflects your ability to turn ideas and plans into reality.',
    strong: "Doers and implementers. They don't just talk — they act and deliver results.",
    weak: 'Procrastination or struggling to carry out plans. Living in a world of ideas without execution.',
  ),
  (
    title: '3-5-7: Emotional Plane',
    emoji: '❤️',
    numbers: [3, 5, 7],
    description: 'Emotional balance and sensitivity. This plane reflects your emotional intelligence and your ability to understand and manage feelings.',
    strong: 'Caring and understanding; they maintain harmonious relationships. High emotional intelligence.',
    weak: 'Emotional instability or difficulty forming deep bonds. Can be overly rational and detached.',
  ),
  (
    title: '4-9-2: Mental Plane',
    emoji: '🛠️',
    numbers: [4, 9, 2],
    description: 'Planning and organising ability. This plane reflects your ability to organise, plan and structure things.',
    strong: 'Great planners, organisers and managers. Excellent at building systems and processes.',
    weak: 'Struggles with organisation and planning. Difficulty bringing order out of chaos.',
  ),
  (
    title: '8-1-6: Practical Plane',
    emoji: '🏆',
    numbers: [8, 1, 6],
    description:
        'Material success and stability. This plane reflects your ability to achieve material success, financial stability and worldly accomplishments.',
    strong: 'Good at earning money, building wealth and managing resources. They achieve tangible results and material success.',
    weak: 'Financial struggles or lack of material success. Overly idealistic without a practical footing.',
  ),
  (
    title: '4-5-6: Golden Success Line',
    emoji: '⭐',
    numbers: [4, 5, 6],
    description: 'The highest success indicator — the Golden Triangle. This is the most powerful line in the Lo Shu Grid.',
    strong:
        'Great heights in your chosen field, excellent fortune and all-round prosperity. A perfect balance of mind (4-Rahu), communication (5-Mercury) and luxury (6-Venus).',
    weak: 'The potential for success is there, but reaching your goals needs more effort or a more strategic approach.',
  ),
  (
    title: '2-5-8: Success Line',
    emoji: '🌟',
    numbers: [2, 5, 8],
    description: 'Financial success and wealth gains — the Silver Line. This is the second most powerful success indicator.',
    strong:
        'Become wealthy through business or investments. The right mix of intuition (2-Moon), communication (5-Mercury) and discipline (8-Saturn) for financial success.',
    weak: 'Need to work on business skills or financial planning to achieve prosperity.',
  ),
];

/// number -> (meaning, what it means when missing)
const loShuMeanings = {
  1: (
    'Related to career and communication. The Yang number 1 shows how a person responds to and communicates with others. It is ruled by the Sun, which signifies self-confidence.',
    'Lack of confidence and self-esteem. Poor communication skills. Difficulty expressing ideas and opinions.',
  ),
  2: (
    'Related to love and marriage. The Yin number 2 describes relationships and partnerships. It is ruled by the Moon, which signifies happiness, sensitivity and intuition.',
    'Emotional instability and mood swings. Difficulty maintaining relationships. Lack of patience and cooperation.',
  ),
  3: (
    'Linked to knowledge and planning. The Yang number 3 describes memory and thinking abilities. It is ruled by Jupiter, which signifies intellectual ability.',
    'Lack of creativity and imagination. Poor planning and organisational skills. Difficulty learning new things.',
  ),
  4: (
    'Related to wealth, gains and prosperity. The Yin number 4 describes discipline, self-control, balance and a hardworking nature.',
    'Lack of stability and grounding in life. Poor financial management. Difficulty keeping up discipline and routine.',
  ),
  5: (
    'The most important number in the Lo Shu Grid. It represents balance, health and the centre of everything. The Yang number 5 is ruled by Mercury, which signifies intelligence and business skill.',
    'This is the most significant missing number! A complete lack of balance in every area of life. Poor health and weak immunity.',
  ),
  6: (
    'Related to family, responsibility and luxury. The Yin number 6 is ruled by Venus, which signifies love, beauty, art and material comforts.',
    'Lack of responsibility and accountability. Family problems and disputes. No interest in luxury or beauty.',
  ),
  7: (
    'Related to spirituality, intuition and inner wisdom. The Yang number 7 is ruled by Ketu, which signifies mysticism and spiritual growth.',
    'Lack of spiritual connection and inner peace. No interest in self-improvement or meditation. Poor analytical skills.',
  ),
  8: (
    'Related to discipline, hard work and material success. The Yin number 8 is ruled by Saturn, which signifies authority, perseverance and achievement through effort.',
    'Lack of discipline and structure in life. Laziness and procrastination. Difficulty achieving long-term goals.',
  ),
  9: (
    'Related to energy, passion and leadership. The Yang number 9 is ruled by Mars, which signifies courage, aggression and fighting spirit.',
    'Lack of energy, enthusiasm and vitality. No fighting spirit or courage. Inactivity and an inability to take action.',
  ),
};

// ---------------- Lucky number ----------------

/// Lucky mobile number: the digits of the number reduce to a root (1-9), compared with the
/// birth number (day of birth reduced) and the destiny number (all DOB digits reduced).
/// It matches when the root equals either. Null when [phone] does not have 10 digits.
({int total, int root, int birth, int destiny})? luckyMobile(String phone, DateTime dob) {
  var digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.length > 10) digits = digits.substring(digits.length - 10); // drop +91 / 0 prefixes
  if (digits.length != 10) return null;
  final total = digits.split('').fold(0, (s, d) => s + int.parse(d));
  final dobDigits = '${dob.day}${dob.month}${dob.year}'.split('').fold(0, (s, d) => s + int.parse(d));
  return (total: total, root: _reduce(total), birth: _reduce(dob.day), destiny: _reduce(dobDigits));
}


/// Website rule: first digit = day if day < 10 else the tens digit of the day; second = last digit of the year.
(int, int) luckyNumber(DateTime dob) => (dob.day < 10 ? dob.day : dob.day ~/ 10, dob.year % 10);

typedef LuckyMeaning = ({String title, String text, String benefit, String colour, String day});

const List<LuckyMeaning> luckyMeanings = [
  (
    title: 'Zero - Infinite Possibilities',
    text: 'You have limitless potential. You believe in starting afresh and reinventing yourself again and again.',
    benefit: 'Benefit: The courage to begin anew will carry you through even the toughest times.',
    colour: 'Colour: White',
    day: 'Day: Sunday',
  ),
  (
    title: 'One - The Leader',
    text: 'You are a natural leader. Self-reliance, confidence and the ability to forge new paths define you.',
    benefit: 'Benefit: This number will help you advance in your career and make your own decisions.',
    colour: 'Colour: Red',
    day: 'Day: Sunday',
  ),
  (
    title: 'Two - The Seeker of Balance',
    text: 'You are sensitive and cooperative by nature. Keeping relationships balanced and bringing others along is your strength.',
    benefit: 'Benefit: This number brings sweetness to relationships and success in teamwork.',
    colour: 'Colour: White',
    day: 'Day: Monday',
  ),
  (
    title: 'Three - Creative Energy',
    text: 'You have a deep power of creativity and expression. You feel at ease with conversation, art and new ideas.',
    benefit: 'Benefit: This number brings growth in writing, art or public speaking.',
    colour: 'Colour: Yellow',
    day: 'Day: Thursday',
  ),
  (
    title: 'Four - Hardworking and Steady',
    text: 'You are disciplined, organised and dependable. Building on solid foundations and fulfilling responsibilities is your strength.',
    benefit: 'Benefit: Whatever you build through hard work will last; stability and trust will bring you success.',
    colour: 'Colour: Blue',
    day: 'Day: Sunday',
  ),
  (
    title: 'Five - Free and Adventurous',
    text: 'You love change and adventure. New places, new experiences and freedom attract you the most.',
    benefit: 'Benefit: Travel, new opportunities and change will open paths to progress for you.',
    colour: 'Colour: Light green',
    day: 'Day: Wednesday',
  ),
  (
    title: 'Six - The Caregiver',
    text: 'Family, relationships and responsibility matter most to you. You find peace in caring for others.',
    benefit: 'Benefit: This number brings happiness, peace and support in family and home matters.',
    colour: 'Colour: Pink',
    day: 'Day: Friday',
  ),
  (
    title: 'Seven - Reflective and Deep',
    text: 'You have a tendency towards deep thought and introspection. Spirituality and the pursuit of knowledge are dear to you.',
    benefit: 'Benefit: This number gives depth and clarity in study, research and self-reflection.',
    colour: 'Colour: Purple',
    day: 'Day: Tuesday',
  ),
  (
    title: 'Eight - Ambitious and Successful',
    text: 'You have power, discipline and the drive to succeed. Earning wealth and prestige is in your nature.',
    benefit: 'Benefit: This number gives you the ability to achieve big goals in business, wealth and career.',
    colour: 'Colour: Black',
    day: 'Day: Saturday',
  ),
  (
    title: 'Nine - Kind and Idealistic',
    text: "You are generous, compassionate and driven towards big goals. Thinking of others' welfare is in your nature.",
    benefit: 'Benefit: This number supports you in social service, leadership and fulfilling big dreams.',
    colour: 'Colour: Red',
    day: 'Day: Tuesday',
  ),
];

String luckySummary(int d1, int d2) {
  String q(int d) => luckyMeanings[d].title.split(' - ')[1];
  return 'Your lucky number is formed by combining $d1 and $d2. This means your life will be influenced by ${q(d1)} as well as ${q(d2)}. '
      'This combination will help you bring balance to your decisions, strength to your relationships and new opportunities in your career.';
}
