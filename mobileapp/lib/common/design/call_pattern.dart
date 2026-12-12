import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Faint repeating doodle of astrology icons behind the call screens (like WhatsApp's call wallpaper).
/// The Android lock-screen ring screen uses a PNG tile of this same painter
/// (packages/flutter_callkit_incoming/.../drawable-nodpi/call_pattern.png, made by
/// test/call_pattern_tile_test.dart), so both look identical.
class CallPattern extends StatelessWidget {
  const CallPattern({super.key, this.opacity = 0.07});
  final double opacity;

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(painter: CallPatternPainter(Colors.white.withValues(alpha: opacity)), size: Size.infinite));
}

class CallPatternPainter extends CustomPainter {
  CallPatternPainter(this.color);
  final Color color;

  /// One tile; it repeats seamlessly (no icon crosses the tile edge).
  static const double tile = 168;

  // (icon, x, y, size, turns): placed by hand so the doodle looks scattered, not gridded
  static const _icons = <(IconData, double, double, double, double)>[
    (Icons.nightlight_outlined, 18, 14, 22, -0.08),
    (Icons.auto_awesome_outlined, 78, 8, 18, 0.05),
    (Icons.wb_sunny_outlined, 128, 26, 22, 0.0),
    (Icons.star_border_rounded, 46, 54, 16, 0.12),
    (Icons.public, 98, 62, 20, -0.06),
    (Icons.spa_outlined, 14, 92, 22, 0.0),
    (Icons.brightness_3_outlined, 142, 94, 18, 0.2),
    (Icons.explore_outlined, 62, 104, 20, 0.1),
    (Icons.auto_awesome_outlined, 112, 128, 14, -0.1),
    (Icons.star_border_rounded, 30, 136, 14, -0.15),
    (Icons.visibility_outlined, 76, 142, 18, 0.0),
    (Icons.nightlight_outlined, 140, 140, 14, 0.3),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final cache = <(IconData, double), TextPainter>{};
    for (var ty = 0.0; ty < size.height; ty += tile) {
      for (var tx = 0.0; tx < size.width; tx += tile) {
        for (final (icon, x, y, s, turns) in _icons) {
          final tp = cache[(icon, s)] ??= TextPainter(
            text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: s, color: color)),
            textDirection: TextDirection.ltr,
          )..layout();
          canvas
            ..save()
            ..translate(tx + x + s / 2, ty + y + s / 2)
            ..rotate(turns * math.pi);
          tp.paint(canvas, Offset(-s / 2, -s / 2));
          canvas.restore();
        }
      }
    }
  }

  @override
  bool shouldRepaint(CallPatternPainter old) => old.color != color;
}
