import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:astromate/common/themes/app_theme.dart';
import 'package:astromate/screens/onboarding/onboarding.dart';

// The full app needs Firebase and the service locator, so this smoke test
// renders the first screen a new user sees, with the real brand theme.
void main() {
  testWidgets('Onboarding shows the first slide', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const OnboardingScreen()));
    await tester.pump();

    expect(find.text('Guidance from verified astrologers'), findsOneWidget);
  });
}
