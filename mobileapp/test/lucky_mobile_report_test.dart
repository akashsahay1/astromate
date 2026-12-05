import 'package:astromate/services/astro/mobile_numerology.dart';
import 'package:flutter_test/flutter_test.dart';

// Expected values worked out by hand from website/src/components/NumerologyCalculator.tsx.
void main() {
  test('core numbers, combos, rules and suggestions', () {
    final r = mobileReport(name: 'Radha Kishore', dob: DateTime(1990, 8, 15), mobile: '98765 43210')!;
    expect(r.mobile, '9876543210');
    expect(r.namank, 2); // 13 + 25 = 38 -> 11 -> 2
    expect(r.moolank, 6); // "15"
    expect(r.bhagyank, 6); // 1+5+0+8+1+9+9+0 = 33 -> forced -> 6
    expect(r.mobileYog, 9); // 45 -> 9
    expect([r.d7, r.d8, r.d9, r.d10], [3, 2, 1, 0]);

    final combos = comboPairs(r.mobile);
    expect(combos.map((c) => '${c.combo}:${c.info.type.name}').toList(), [
      '98:bad', '87:good', '76:good', '54:bad', '43:bad', '32:good', '21:bad', '10:bad', // 65 has no entry
    ]);
    expect(combos.last.positions, '9-10');
    expect(combos.last.info.pair, '10 / 20 / 30 / 40 / 60 / 70 / 80 / 90');

    expect(specialRules(r).map((x) => x.ok).toList(), [false, false, true, true, true]);
    expect(specialRules(r)[1].detail, '0 has no friendly numbers');
    expect(compatibility(r.mobileYog, r.namank), (Relation.bad, 'Enemy'));

    final (positions, digits) = moolankRules[r.moolank]!;
    expect(positions.any((p) => digits.contains(r.digit(p))), isFalse); // 7, 4, 1 at positions 3, 6, 9

    final friends = commonFriends(r.moolank, r.bhagyank);
    expect(friends, [1, 2, 4, 5, 6, 7, 8, 9]);
    expect(avoidNumbers(r.moolank, r.bhagyank), [3]);
    expect(suggestedEndings(friends).map((c) => c.join()).toList(), ['5165', '1245', '2456', '4567', '5678', '6789']);
  });

  test('day 29 keeps master moolank 11 with no friends or moolank rule', () {
    final r = mobileReport(name: 'Ravi', dob: DateTime(2000, 2, 29), mobile: '1234567890')!;
    expect([r.namank, r.moolank, r.bhagyank, r.mobileYog], [1, 11, 6, 9]);
    expect(commonFriends(r.moolank, r.bhagyank), isEmpty);
    expect(avoidNumbers(r.moolank, r.bhagyank), [3]);
    expect(moolankRules[r.moolank], isNull);
    expect(specialRules(r).first.detail, 'Moolank 11: Neutral | Bhagyank 6: Friend');
    expect(specialRules(r).first.ok, isTrue);
  });

  test('suggestions stop once a rotation repeats (website loop quirk)', () {
    final friends = commonFriends(8, 2);
    expect(friends, [3, 5, 6, 7]);
    expect(suggestedEndings(friends).map((c) => c.join()).toList(), ['3565', '3567', '5673', '6735', '7356']);
  });

  test('rejects numbers that are not 10 digits', () {
    expect(mobileReport(name: 'A', dob: DateTime(2000), mobile: '12345'), isNull);
  });
}
