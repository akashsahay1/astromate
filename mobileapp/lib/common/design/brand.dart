import 'package:material_ui/material_ui.dart';

/// Astromate brand tokens: the single source for colour, type, shape and depth.
/// 60% yellow (dominant), 30% red (accents, main actions), 10% white/black (text, space). No indigo or blue.
/// Reference: design system page "Astromate Design System" (approved 2026-11-28).
class B {
  B._();

  // Yellow — dominant
  static const yellow = Color(0xFFFEBC0C);
  static const yellow600 = Color(0xFFE5A700);
  static const yellow50 = Color(0xFFFFF8E1);
  static const yellow100 = Color(0xFFFFEDB3);

  // Red — accents and the one main action per screen
  static const red = Color(0xFFDB0007);
  static const red600 = Color(0xFFB30006);
  static const red700 = Color(0xFF8C0005);
  static const red50 = Color(0xFFFFF1F0);
  static const red100 = Color(0xFFFFDCDA);

  // Neutrals (warm)
  static const ink = Color(0xFF171412);
  static const ink2 = Color(0xFF3B3632);
  static const mute = Color(0xFF6F6862);
  static const faint = Color(0xFFA39C95);
  static const line = Color(0xFFE9E3DA);
  static const fill = Color(0xFFF4F0EA);
  static const bg = Color(0xFFFAF8F4);
  static const surface = Colors.white;

  // Status only
  static const success = Color(0xFF1E8C4E);
  static const success50 = Color(0xFFE7F6EC);
  static const warnInk = Color(0xFF8A5300);

  // Dark warm surfaces (call screens) — replaces the old violet/indigo
  static const night = Color(0xFF120E0C);
  static const nightRed = Color(0xFF4A0A06);

  // Shape
  static const rField = 12.0;
  static const rCard = 20.0;
  static const rSheet = 28.0;

  // Depth: two levels only
  static final sh1 = [
    BoxShadow(color: ink.withValues(alpha: 0.06), blurRadius: 2, offset: const Offset(0, 1)),
    BoxShadow(color: ink.withValues(alpha: 0.06), blurRadius: 14, offset: const Offset(0, 4)),
  ];
  static final sh2 = [BoxShadow(color: ink.withValues(alpha: 0.16), blurRadius: 30, offset: const Offset(0, 10))];

  static const font = 'Poppins';

  /// White card with the soft shadow (tools, home grid, horoscope, help; panels pass [rCard]).
  static BoxDecoration card([double radius = rCard - 4]) =>
      BoxDecoration(color: surface, borderRadius: BorderRadius.circular(radius), boxShadow: sh1);

  // Field label (above every input box)
  static const label = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink2);
}
