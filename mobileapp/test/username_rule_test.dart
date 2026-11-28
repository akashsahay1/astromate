import 'package:flutter_test/flutter_test.dart';
import 'package:astromate/screens/auth/auth_kit.dart';

void main() {
  test('username suggestion and rule', () {
    expect(UsernameField.suggest('hena devi'), 'HenaDevi');
    expect(UsernameField.suggest('  A. P. J. Abdul Kalam Sahab Ji '), 'APJAbdulKalamSa');
    expect(UsernameField.suggest('99 Ravi'), 'Ravi');
    expect(UsernameField.problem('HenaDevi'), isNull);
    expect(UsernameField.problem('hena.devi_1'), isNull);
    expect(UsernameField.problem(''), isNotNull);
    expect(UsernameField.problem('1hena'), isNotNull);
    expect(UsernameField.problem('he'), isNotNull);
    expect(UsernameField.problem('hena..devi'), isNotNull);
    expect(UsernameField.problem('hena_'), isNotNull);
    expect(UsernameField.problem('abcdefghijklmnop'), isNotNull);
  });
}
