// Expected values produced by running website/src/lib/kundliMilan.ts with `npx tsx`.
import 'package:astromate/services/astro/kundli_milan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const charts = [
    ('1990-05-15', '10:30', 269.8423839414736, 'Sagittarius', 'Uttara Ashadha', 1),
    ('1992-11-03', null, 296.97635813669467, 'Capricorn', 'Dhanishta', 2),
    ('1985-01-01', '00:15', 3.434461232384308, 'Aries', 'Ashwini', 2),
    ('2000-02-29', '23:45', 254.75668407873218, 'Sagittarius', 'Purva Ashadha', 1),
    ('1978-08-20', '06:00', 325.0837909059088, 'Aquarius', 'Purva Bhadrapada', 2),
  ];

  test('charts match TS', () {
    for (final c in charts) {
      final r = getChart(c.$1, c.$2);
      expect(r.lon, closeTo(c.$3, 1e-9), reason: c.$1);
      expect(r.rashi, c.$4);
      expect(r.nak.name, c.$5);
      expect(r.pada, c.$6);
    }
  });

  test('matches match TS', () {
    Person p(int i) => Person(name: 'x', gender: 'Male', dob: charts[i].$1, tob: charts[i].$2);
    const cases = [
      (0, 1, 17.5, [1, 2, 1.5, 2, 3, 0, 0, 8]),
      (2, 3, 33.0, [1, 2, 3, 2, 5, 5, 7, 8]),
      (4, 0, 28.5, [0, 1, 1.5, 2, 3, 6, 7, 8]),
      (1, 3, 8.5, [0, 2, 1.5, 2, 3, 0, 0, 0]),
    ];
    for (final c in cases) {
      final r = computeMatch(p(c.$1), p(c.$2));
      expect(r.total, c.$3);
      expect(r.rows.map((x) => x.pts).toList(), c.$4);
    }
    expect(verdictFor(33).labelEn, 'Excellent match');
    expect(verdictFor(8.5).labelEn, 'Needs careful thought');
  });

  test('Varna is scored groom vs bride; Graha Maitri uses the classical table', () {
    String dobWithRashi(int r) {
      for (var d = DateTime(2000); ; d = d.add(const Duration(days: 1))) {
        final s = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        if (getChart(s, '12:00').rashiIndex == r) return s;
      }
    }
    final cancer = dobWithRashi(3), gemini = dobWithRashi(2); // Brahmin / Moon vs Shudra / Mercury
    Person p(String g, String dob) => Person(name: 'x', gender: g, dob: dob, tob: '12:00');
    double pts(MatchResult m, String k) => m.rows.firstWhere((r) => r.name == k).pts;
    // Cancer bride (Brahmin) with a Gemini groom (Shudra): 0, from either side's point of view
    expect(pts(computeMatch(p('Female', cancer), p('Male', gemini)), 'Varna'), 0);
    expect(pts(computeMatch(p('Male', gemini), p('Female', cancer)), 'Varna'), 0);
    expect(pts(computeMatch(p('Male', cancer), p('Female', gemini)), 'Varna'), 1);
    // Moon sees Mercury as friend, Mercury sees Moon as enemy: 1 point (not round(2/4*5) = 3)
    expect(pts(computeMatch(p('Male', cancer), p('Female', gemini)), 'Graha Maitri'), 1);
  });

  test('normalizeTime', () {
    expect(normalizeTime('3:05 PM'), '15:05');
    expect(normalizeTime('12:30 am'), '00:30');
    expect(normalizeTime('07:45'), '07:45');
    expect(normalizeTime('nope'), null);
  });
}
