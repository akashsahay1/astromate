// ABC tile → Chaldean numerology: the name and date of the signed-in user are filled in, Calculate shows the
// verdict in Arvind ji's wording. Set CHALDEAN_SHOT=<dir> to also save a picture.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astromate/common/themes/app_theme.dart';
import 'package:astromate/models/user.dart';
import 'package:astromate/screens/tools/chaldean_numerology.dart';
import 'package:astromate/services/auth/auth_service.dart';
import 'package:astromate/services/service_locator.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAuth implements AuthService {
  _FakeAuth(this._u);
  final User _u;
  @override
  User? get currentUser => _u;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

User customer(String name, String dob) => User.fromJson({
      'id': 'user_c1', 'user_id': 'user_c1', 'full_name': name, 'user_type': 'customer', 'account_status': 'active',
      'date_of_birth': dob, 'created_at': '2026-12-01T00:00:00Z', 'updated_at': '2026-12-01T00:00:00Z',
    });

Future<void> _fonts() async {
  final l = FontLoader('Poppins');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    l.addFont(Future.value(ByteData.view(File('assets/fonts/Poppins-$w.ttf').readAsBytesSync().buffer)));
  }
  await l.load();
}

Future<void> _run(WidgetTester t, String name, String dob, String expectText, String shot) async {
  await getIt.reset();
  getIt.registerSingleton<AuthService>(_FakeAuth(customer(name, dob)));
  t.view.physicalSize = const Size(390 * 2, 1500 * 2);
  t.view.devicePixelRatio = 2;
  final key = GlobalKey();
  await t.pumpWidget(MaterialApp(theme: AppTheme.light, home: RepaintBoundary(key: key, child: const ChaldeanNumerologyScreen())));
  await t.tap(find.text('Calculate'));
  await t.pumpAndSettle();
  expect(find.textContaining(expectText), findsOneWidget);
  final dir = const String.fromEnvironment('CHALDEAN_SHOT');
  if (dir.isNotEmpty) {
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
      File('$dir/$shot.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }
}

void main() {
  testWidgets('friend: no change needed', (t) async {
    await t.runAsync(_fonts);
    await _run(t, 'Rahul Sharma', '1990-05-14', 'Aapka naam Bhagyank ke anukool hai', 'chaldean-friend');
    expect(find.textContaining('R (2) + A (1)'), findsOneWidget);
  });
  testWidgets('enemy: shows what to change and the friendly numbers', (t) async {
    await t.runAsync(_fonts);
    await _run(t, 'F', '2000-01-07', 'Naam mein sudhaar ki zaroorat hai', 'chaldean-enemy');
    expect(find.textContaining('Kya karein'), findsOneWidget);
  });
}
