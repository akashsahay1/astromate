import 'package:flutter_test/flutter_test.dart';
import 'package:astromate/services/astro/numerology.dart';

// Same answers as Arvind ji's Chaldean Numerology Calculator.html
void main() {
  test('Rahul Sharma, 14 May 1990: name 33 → 6, Bhagyank 29 → 2, friend', () {
    final r = chaldeanCheck('Rahul Sharma', DateTime(1990, 5, 14));
    expect((r.nameTotal, r.nameNumber, r.dobTotal, r.bhagyank, r.match), (33, 6, 29, 2, NameMatch.friend));
    expect(r.friends, [1, 5, 3, 6]);
  });
  test('enemy and neutral', () {
    expect(chaldeanCheck('H', DateTime(2000, 1, 7)).bhagyank, 1); // 2+1+7 = 10 → 1
    expect(chaldeanCheck('F', DateTime(2000, 1, 7)).match, NameMatch.enemy); // F = 8, enemy of 1
    expect(chaldeanCheck('D', DateTime(2000, 1, 7)).match, NameMatch.neutral); // D = 4, neutral for 1
  });
  test('every Bhagyank sorts all nine name numbers', () {
    for (final e in bhagyankRelations.entries) {
      expect(e.value.expand((l) => l).toSet(), {1, 2, 3, 4, 5, 6, 7, 8, 9}, reason: 'Bhagyank ${e.key}');
    }
  });
}
