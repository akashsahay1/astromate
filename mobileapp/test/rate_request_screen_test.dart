// Rates screen after approval: rates locked, "Request rate change" opens the sheet, a pending request shows its card.
// Set RATES_SHOT=<dir> to also save pictures of each state.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astromate/common/themes/app_theme.dart';
import 'package:astromate/models/user.dart';
import 'package:astromate/screens/profile/edit_session_rates.dart';
import 'package:astromate/services/auth/auth_service.dart';
import 'package:astromate/services/service_locator.dart';
import 'package:dio/dio.dart';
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

User astrologer(String status) => User.fromJson({
      'id': 'user_t1',
      'user_id': 'user_t1',
      'full_name': 'Test Astro',
      'user_type': 'astrologer',
      'account_status': 'active',
      'verification_status': status,
      'chat_rate': 20,
      'call_rate': 25,
      'video_rate': 40,
      'created_at': '2026-12-01T00:00:00Z',
      'updated_at': '2026-12-01T00:00:00Z',
    });

final _past = {
  'id': 'r0', 'status': 'approved', 'current': {'chat': 15, 'call': 25, 'video': 40}, 'requested': {'chat': 20, 'call': 25, 'video': 40},
  'message': 'x', 'created_at': '2026-11-20T10:00:00Z', 'decided_at': '2026-11-21T10:00:00Z', 'reject_reason': null,
};
final _pending = {
  'id': 'r1', 'status': 'pending', 'current': {'chat': 20, 'call': 25, 'video': 40}, 'requested': {'chat': 25, 'call': 30, 'video': 40},
  'message': 'Fully booked', 'created_at': '2026-12-12T10:00:00Z', 'decided_at': null, 'reject_reason': null,
};

/// Dio that answers the rate-request endpoint from [requests] and records what was posted.
Dio fakeDio(List<Map<String, dynamic>> requests, List<Object?> posted) => Dio()
  ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
    if (o.method == 'POST') posted.add(o.data);
    h.resolve(Response(requestOptions: o, statusCode: 200, data: {'success': true, 'locked': true, 'requests': requests}));
  }));

Future<void> loadPoppins() async {
  final f = FontLoader('Poppins');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    f.addFont(rootBundle.load('assets/fonts/Poppins-$w.ttf'));
  }
  await f.load();
}

void main() {
  setUpAll(loadPoppins);
  final shots = Platform.environment['RATES_SHOT'];
  final key = GlobalKey();

  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> open(WidgetTester t, String status, List<Map<String, dynamic>> reqs, List<Object?> posted) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await getIt.reset();
    getIt.registerSingleton<AuthService>(_FakeAuth(astrologer(status)));
    getIt.registerSingleton<Dio>(fakeDio(reqs, posted));
    await t.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(theme: AppTheme.light, home: const EditSessionRatesScreen())));
    await t.pumpAndSettle();
  }

  testWidgets('before approval: rates are editable', (t) async {
    await open(t, 'pending', [], []);
    expect(find.byType(TextFormField), findsNWidgets(3));
    expect(find.text('Save rates'), findsOneWidget);
    expect(find.text('Request rate change'), findsNothing);
  });

  testWidgets('after approval: locked, request sheet sends all three rates and a message', (t) async {
    final posted = <Object?>[];
    await open(t, 'verified', [_past], posted);
    expect(find.byType(TextFormField), findsNothing, reason: 'no editable rate fields');
    expect(find.byIcon(Icons.lock_outline), findsWidgets);
    expect(find.text('PAST REQUESTS'), findsOneWidget);
    await shot(t, 'rates_1_locked');

    await t.tap(find.text('Request rate change'));
    await t.pumpAndSettle();
    expect(find.text('Request new rates'), findsOneWidget);
    await shot(t, 'rates_2_sheet');

    await t.tap(find.text('Send request'));
    await t.pumpAndSettle();
    expect(posted, isEmpty, reason: 'same rates + no message must not send');

    await t.enterText(find.byType(TextFormField).at(1), '30');
    await t.enterText(find.byType(TextFormField).last, 'Fully booked most evenings now');
    await t.tap(find.text('Send request'));
    await t.pumpAndSettle();
    expect(posted.single, {'chat_rate': 20.0, 'call_rate': 30.0, 'video_rate': 40.0, 'message': 'Fully booked most evenings now'});
  });

  testWidgets('pending request: under-review card, no new request', (t) async {
    await open(t, 'verified', [_pending, _past], []);
    expect(find.text('Under review'), findsOneWidget);
    expect(find.text('Request under review'), findsOneWidget);
    expect(find.text('Withdraw request'), findsOneWidget);
    expect(find.text('Request rate change'), findsNothing);
    await shot(t, 'rates_3_pending');
  });
}
