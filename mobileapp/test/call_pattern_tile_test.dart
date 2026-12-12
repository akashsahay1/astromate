import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:astromate/common/design/call_pattern.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:material_ui/material_ui.dart';

/// Renders one tile of the call-screen doodle as a PNG for the Android lock-screen ring screen.
/// Run with `CALL_TILE_OUT=path` to (re)write it; otherwise it only checks the painter draws.
void main() {
  testWidgets('call pattern tile renders', (tester) async {
    // tests use a blank font unless the real icon font is loaded
    await tester.runAsync(() async => (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load());
    const scale = 3.0; // xxhdpi; the drawable lives in drawable-nodpi and is scaled by the layer-list
    const side = CallPatternPainter.tile * scale;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(scale);
    CallPatternPainter(Colors.white.withValues(alpha: 0.07)).paint(canvas, const Size(CallPatternPainter.tile, CallPatternPainter.tile));
    final img = await tester.runAsync(() => rec.endRecording().toImage(side.toInt(), side.toInt()));
    final png = await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
    expect(png!.lengthInBytes, greaterThan(1000));
    final out = Platform.environment['CALL_TILE_OUT'];
    if (out != null) File(out).writeAsBytesSync(png.buffer.asUint8List());
  });
}
