// "Our astrologers" cards: same padding on every side, Call sits just under the price.
// Set CARD_SHOT=<path.png> to also save a picture of the home screen.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astromate/models/astrologer.dart';
import 'package:astromate/screens/home/customer_home_view.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Astrologer astro(String id, String name, List<String> langs, List<String> skills, double rate, int yrs) => Astrologer.fromJson({
      'id': id,
      'full_name': name,
      'username': name,
      'languages': langs,
      'skills': skills,
      'call_rate': rate,
      'experience_years': yrs,
      'rating': 4.7,
      'verification_status': 'verified',
      'is_online': true,
    });

Future<void> loadPoppins() async {
  final f = FontLoader('Poppins');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    f.addFont(rootBundle.load('assets/fonts/Poppins-$w.ttf'));
  }
  await f.load();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadPoppins();
  });

  testWidgets('astrologer cards have even padding and no gap above Call', (tester) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2.75; // ~393 x 1164 logical, a common Android size
    addTearDown(tester.view.reset);

    final list = [
      astro('f', 'Featured', ['Hindi'], ['Vedic'], 105, 7),
      astro('a', 'HenaDevi', ['Hindi', 'English'], ['Tarot Reading', 'Vastu'], 74, 10),
      astro('b', 'DevaniSharma', ['Hindi'], ['Vastu Shastra', 'Tarot'], 34, 4),
      astro('c', 'KrishviRathore', ['Hindi', 'Punjabi'], ['Tarot Reading', 'Numerology'], 46, 4),
      astro('d', 'Brahmendra', ['Telugu', 'Hindi'], ['Vedic Astrology', 'Palmistry'], 40, 10),
    ];
    void none() {}
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: RepaintBoundary(
        key: key,
        child: CustomerHomeView(
          userName: 'Akash', walletBalance: 500, astrologers: list, loadingAstrologers: false, cartCount: 0,
          onRefresh: () async {}, onCall: (_) {}, onOpenAstrologer: (_) {}, onCallList: none, onChatList: none,
          onWallet: none, onStore: none, onGemstones: none, onCart: none, onProfile: none, onSupport: none,
          onHoroscope: none, onProduct: (_) {}, onTool: (_) {}, onPuja: (_) {},
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));

    // Featured card: stretched to the right column's height, but the spare height goes to the photo
    {
      final card = find.ancestor(
        of: find.text('Featured'),
        matching: find.byWidgetPredicate((w) => w is Container && w.clipBehavior == Clip.antiAlias),
      ).first;
      final c = tester.getRect(card);
      final b = tester.getRect(find.descendant(of: card, matching: find.byWidgetPredicate((w) => w is Material)).last);
      final price = tester.getRect(find.descendant(of: card, matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('/min'))).first);
      final photo = tester.getRect(find.descendant(of: card, matching: find.byType(Stack)).first);
      final left = b.left - c.left, bottom = c.bottom - b.bottom, gap = b.top - price.bottom;
      // ignore: avoid_print
      print('Featured card ${c.width.toStringAsFixed(0)}x${c.height.toStringAsFixed(0)}  photo ${photo.height.toStringAsFixed(0)}  left $left bottom $bottom  price->Call gap ${gap.toStringAsFixed(1)}');
      expect((bottom - left).abs(), lessThan(1), reason: 'featured: bottom padding should match the sides');
      expect(gap, lessThan(14), reason: 'featured: no empty band between price and Call');
      expect(photo.height, greaterThanOrEqualTo(152));
    }

    // bring the grid on screen
    await tester.scrollUntilVisible(find.text('KrishviRathore'), 300, scrollable: find.byType(Scrollable).first);
    await tester.pump();

    for (final name in ['HenaDevi', 'DevaniSharma', 'KrishviRathore', 'Brahmendra']) {
      final card = find.ancestor(
        of: find.text(name),
        matching: find.byWidgetPredicate((w) => w is Container && w.padding == const EdgeInsets.all(12)),
      );
      final c = tester.getRect(card.first);
      final call = tester.getRect(find.descendant(of: card.first, matching: find.text('Call')).first);
      final button = tester.getRect(find.ancestor(of: find.text('Call').first, matching: find.byType(Material)).first);
      final b = tester.getRect(find.descendant(of: card.first, matching: find.byWidgetPredicate((w) => w is Material)).last);
      final price = tester.getRect(find.descendant(of: card.first, matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('/min'))).first);
      final left = b.left - c.left, right = c.right - b.right, bottom = c.bottom - b.bottom;
      final gap = b.top - price.bottom;
      // ignore: avoid_print
      print('$name card ${c.width.toStringAsFixed(0)}x${c.height.toStringAsFixed(0)}  left $left right $right bottom $bottom  price->Call gap ${gap.toStringAsFixed(1)}  (call text ${call.height}, ${button.height})');
      expect((bottom - left).abs(), lessThan(1), reason: '$name: bottom padding should match the sides');
      expect(gap, lessThan(14), reason: '$name: no empty band between price and Call');
    }

    final shot = Platform.environment['CARD_SHOT'];
    if (shot != null) {
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await boundary.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File(shot).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });
}
