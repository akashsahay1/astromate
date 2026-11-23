// Expected values produced by running the website TS (Panchang.tsx getPanchang, LoShuGrid.tsx, LuckyNumber.tsx) with node.
import 'package:astromate/services/astro/numerology.dart';
import 'package:astromate/services/astro/panchang.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('panchang matches website', () {
    // [y, m, d, vaar, tithi, paksha, nakshatra, yoga, karana, masa, samvat, rashi, rashiDeg, lunarAge, moon, fests]
    final cases = [
      [
        2026,
        11,
        22,
        'Sunday',
        'Trayodashi',
        'Shukla',
        'Ashlesha',
        'Sadhya',
        'Taitila',
        'Margashirsha',
        2083,
        'Karka',
        28,
        12.7,
        '🌔',
        ['Pradosh Vrat'],
      ],
      [
        2024,
        1,
        1,
        'Monday',
        'Shashthi',
        'Krishna',
        'Mula',
        'Parigha',
        'Shakuni',
        'Margashirsha',
        2080,
        'Dhanu',
        4,
        19.8,
        '🌖',
        ["New Year's Day"],
      ],
      [
        2025,
        8,
        15,
        'Friday',
        'Saptami',
        'Krishna',
        'Magha',
        'Vyatipata',
        'Kinstughna',
        'Shravana',
        2082,
        'Simha',
        5,
        21.2,
        '🌖',
        ['Independence Day'],
      ],
      [2020, 2, 29, 'Saturday', 'Shashthi', 'Shukla', 'Magha', 'Siddha', 'Bava', 'Pausha', 2076, 'Simha', 11, 5.8, '🌒', <String>[]],
      [2099, 12, 31, 'Thursday', 'Panchami', 'Krishna', 'Jyeshtha', 'Siddha', 'Vanija', 'Chaitra', 2156, 'Vrishchika', 24, 19.1, '🌖', <String>[]],
      [2026, 10, 20, 'Tuesday', 'Dashami', 'Shukla', 'Rohini', 'Siddhi', 'Shakuni', 'Kartika', 2083, 'Vrishabha', 14, 9.3, '🌓', <String>[]],
    ];
    for (final c in cases) {
      final p = getPanchang(c[0] as int, c[1] as int, c[2] as int);
      expect(
        [p.vaar, p.tithi, p.paksha, p.nakshatra, p.yoga, p.karana, p.masa, p.samvat, p.rashi, p.rashiDeg, p.lunarAge, p.moonPhase, p.fests],
        c.sublist(3),
        reason: '${c[0]}-${c[1]}-${c[2]}',
      );
    }
  });

  test('lo shu matches website', () {
    // name, dob, male, driver, conductor, conductorSum, kua, kuaCalc, nameNumber, nameSum, frequency 1..9
    final cases = [
      [
        'Akash Sahay',
        DateTime(1977, 3, 15),
        true,
        6,
        6,
        33,
        5,
        '11 - 6 = 5',
        5,
        23,
        [2, 0, 1, 0, 1, 0, 2, 0, 1],
      ],
      [
        'Priya',
        DateTime(2000, 1, 1),
        false,
        1,
        4,
        4,
        6,
        '4 + 2 = 6',
        4,
        13,
        [2, 1, 0, 0, 0, 0, 0, 0, 0],
      ],
      [
        'Rahul Kumar',
        DateTime(1991, 11, 29),
        true,
        2,
        6,
        33,
        9,
        '11 - 2 = 9',
        5,
        32,
        [4, 1, 0, 0, 0, 0, 0, 0, 3],
      ],
      [
        'Neha',
        DateTime(1999, 9, 9),
        false,
        9,
        1,
        46,
        5,
        '4 + 10 = 14 → 1+4 = 5',
        7,
        16,
        [1, 0, 0, 0, 0, 0, 0, 0, 5],
      ],
      [
        'Zoe-Quinn',
        DateTime(2009, 2, 28),
        true,
        1,
        5,
        23,
        9,
        '11 - 2 = 9',
        1,
        37,
        [0, 3, 0, 0, 0, 0, 0, 1, 1],
      ],
    ];
    for (final c in cases) {
      final r = loShu(name: c[0] as String, dob: c[1] as DateTime, male: c[2] as bool);
      expect(
        [
          r.driverNumber,
          r.conductorNumber,
          r.conductorSum,
          r.kuaNumber,
          r.kuaCalculation,
          r.nameNumber,
          r.nameSum,
          [for (var i = 1; i <= 9; i++) r.frequency[i]],
        ],
        c.sublist(3),
        reason: c[0] as String,
      );
    }
  });

  test('lucky number matches website', () {
    expect(luckyNumber(DateTime(1977, 3, 15)), (1, 7));
    expect(luckyNumber(DateTime(2000, 12, 5)), (5, 0));
    expect(luckyNumber(DateTime(1988, 7, 31)), (3, 8));
    // 9876543210: 45 -> 9; 31/7/1988: birth 3+1=4, destiny 3+1+7+1+9+8+8=37 -> 1
    expect(luckyMobile('+91 98765 43210', DateTime(1988, 7, 31)), (total: 45, root: 9, birth: 4, destiny: 1));
    expect(luckyMobile('12345', DateTime(1988, 7, 31)), isNull);
    expect(luckyNumber(DateTime(2024, 1, 9)), (9, 4));
  });
}
