import 'package:astromate/screens/consultation/active_call.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<int> _swipe(WidgetTester t, double dx) async {
  var ended = 0;
  await t.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 340, child: SwipeToEnd(onEnd: () => ended++))))));
  await t.drag(find.byIcon(Icons.call_end), Offset(dx, 0));
  await t.pumpAndSettle();
  return ended;
}

void main() {
  testWidgets('a short drag or a tap does not end the call', (t) async {
    expect(await _swipe(t, -80), 0);
    await t.tap(find.byIcon(Icons.call_end));
    await t.pumpAndSettle();
    expect(find.text('Swipe'), findsOneWidget);
  });
  testWidgets('dragging the knob to the left ends it once', (t) async {
    expect(await _swipe(t, -320), 1);
  });
}
