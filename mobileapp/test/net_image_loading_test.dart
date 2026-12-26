// A network image that hasn't received its first byte yet must show the spinner, not a blank box.
import 'package:astromate/common/design/am_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('spinner before the first byte arrives', (t) async {
    await t.pumpWidget(MaterialApp(home: SizedBox(width: 300, height: 200, child: netImage('https://example.invalid/banner.jpg', fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()))));
    expect(find.byType(ImageLoading), findsOneWidget);
  });
  testWidgets('custom loading widget is used', (t) async {
    await t.pumpWidget(MaterialApp(home: SizedBox(width: 300, height: 200, child: netImage('https://example.invalid/b.jpg', loading: const Text('wait'), errorBuilder: (_, _, _) => const SizedBox()))));
    expect(find.text('wait'), findsOneWidget);
  });
}
