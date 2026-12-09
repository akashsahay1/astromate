import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../design/brand.dart';

/// The one app theme (every role), built from the brand tokens in [B].
class AppTheme {
  AppTheme._();

  static OutlineInputBorder _border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: BorderSide(color: c, width: w));

  static const _button = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.2);
  static const _body = TextStyle(fontSize: 14, height: 1.5);
  static const _h5 = TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.4);
  static const _h6 = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.4);
  static const _labelL = TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.4);

  static final ThemeData light = ThemeData(
    useMaterial3: true,
    fontFamily: B.font, // brand font (same as the website)
    brightness: Brightness.light,
    colorScheme: const ColorScheme.light(
      primary: B.red,
      onPrimary: Colors.white,
      primaryContainer: B.red,
      onPrimaryContainer: Colors.white,
      secondary: B.yellow,
      onSecondary: Colors.white,
      secondaryContainer: B.yellow,
      onSecondaryContainer: Colors.white,
      tertiary: B.success,
      onTertiary: Colors.white,
      error: B.red,
      onError: Colors.white,
      errorContainer: B.red50,
      onErrorContainer: B.red,
      surface: B.surface,
      onSurface: B.ink,
      surfaceContainerHighest: B.fill,
      onSurfaceVariant: B.mute,
      outline: B.line,
      outlineVariant: B.line,
    ),
    scaffoldBackgroundColor: B.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: B.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: B.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(fontFamily: B.font, fontSize: 17, fontWeight: FontWeight.w600, color: B.ink),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: B.surface,
      selectedItemColor: B.red,
      unselectedItemColor: B.mute,
      type: BottomNavigationBarType.fixed,
      elevation: 8,
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: B.red,
      unselectedLabelColor: B.mute,
      labelStyle: _labelL,
      unselectedLabelStyle: _labelL,
      indicator: UnderlineTabIndicator(borderSide: BorderSide(color: B.red, width: 2)),
    ),
    cardTheme: CardThemeData(
      color: B.surface,
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: B.red,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        textStyle: _button,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: B.ink,
        side: const BorderSide(color: B.line, width: 1.5),
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        textStyle: _button,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: B.red,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        textStyle: _button,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: B.surface,
      border: _border(B.line),
      enabledBorder: _border(B.line),
      disabledBorder: _border(B.fill),
      focusedBorder: _border(B.ink, 1.5),
      errorBorder: _border(B.red, 1.5),
      focusedErrorBorder: _border(B.red, 1.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: const TextStyle(color: B.faint),
      labelStyle: const TextStyle(color: B.ink2, fontWeight: FontWeight.w600),
      floatingLabelBehavior: FloatingLabelBehavior.always, // label sits above, never inside the border text
      errorStyle: const TextStyle(color: B.red, fontSize: 12),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? B.red : Colors.transparent),
      checkColor: WidgetStateProperty.all(Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? B.red : B.faint),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? B.success : B.faint),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: B.red, foregroundColor: Colors.white, elevation: 6),
    dividerTheme: const DividerThemeData(color: B.line, thickness: 1, space: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: B.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      elevation: 8,
      titleTextStyle: _h5,
      contentTextStyle: _body,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: B.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(B.rSheet))),
      elevation: 8,
      showDragHandle: true,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: B.ink,
      contentTextStyle: _body.copyWith(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      behavior: SnackBarBehavior.floating,
    ),
    textTheme: const TextTheme(
      displayLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, height: 1.2),
      displayMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, height: 1.2),
      displaySmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, height: 1.3),
      headlineLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, height: 1.3),
      headlineMedium: _h5,
      headlineSmall: _h6,
      titleLarge: _h5,
      titleMedium: _h6,
      titleSmall: _labelL,
      bodyLarge: TextStyle(fontSize: 16, height: 1.5),
      bodyMedium: _body,
      bodySmall: TextStyle(fontSize: 12, height: 1.4),
      labelLarge: _labelL,
      labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.3),
      labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, height: 1.3),
    ),
  );
}
