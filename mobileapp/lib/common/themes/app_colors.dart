import 'package:material_ui/material_ui.dart';
import '../design/brand.dart';

class AppColors {
  // Astromate brand: 60% yellow, 30% red, 10% white/black. No indigo/blue (see lib/common/design/brand.dart)
  static const Color brandYellow = Color(0xFFFEBC0C);
  static const Color brandRed = Color(0xFFDB0007);
  static const Color brandIndigo = B.ink; // legacy name; indigo removed from the brand

  // Primary (customer) - Astromate Red: buttons, CTAs, highlights
  static const Color primary = brandRed;
  static const Color primaryLight = Color(0xFFEA1A1F);
  static const Color primaryDark = B.red600;

  // Astrologer primary - Astromate Indigo (keeps the two roles visually distinct, both on-brand)
  static const Color astrologerPrimary = B.red; // astrologers use the same brand red
  static const Color astrologerPrimaryLight = Color(0xFFEA1A1F);
  static const Color astrologerPrimaryDark = B.red600;

  // Secondary - Astromate Yellow: nav bar, badges, gold accents
  static const Color secondary = brandYellow;
  static const Color secondaryLight = Color(0xFFFFD24D);
  static const Color secondaryDark = Color(0xFFD99E00);

  // Dark surfaces for call / incoming screens
  static const Color callBackground = B.night;

  // Accent Colors - Mystical Green
  static const Color accent = B.success;
  static const Color accentLight = Color(0xFF34D399); // Emerald-400
  static const Color accentDark = Color(0xFF059669); // Emerald-600

  // Neutral Colors - Warmer Greys
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color grey50 = Color(0xFFFAFAFA);
  static const Color grey100 = Color(0xFFF4F4F5); // Zinc-100
  static const Color grey200 = Color(0xFFE4E4E7); // Zinc-200
  static const Color grey300 = Color(0xFFD4D4D8); // Zinc-300
  static const Color grey400 = Color(0xFFA1A1AA); // Zinc-400
  static const Color grey500 = Color(0xFF71717A); // Zinc-500
  static const Color grey600 = Color(0xFF52525B); // Zinc-600
  static const Color grey700 = Color(0xFF3F3F46); // Zinc-700
  static const Color grey800 = Color(0xFF27272A); // Zinc-800
  static const Color grey900 = Color(0xFF18181B); // Zinc-900

  // Status Colors
  static const Color success = B.success;
  static const Color warning = B.yellow600;
  static const Color error = B.red;
  static const Color info = B.ink2; // was blue

  // Background Colors - Gradient-friendly
  static const Color backgroundLight = B.bg;
  static const Color backgroundDark = Color(0xFF121212);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceDark = Color(0xFF1E1E1E);

  // Gradient Colors for Mystical Theme (Customer - Red)
  static const Color gradientStart = brandRed;
  static const Color gradientMiddle = Color(0xFFE8333A);
  static const Color gradientEnd = Color(0xFFA30005);

  // Gradient Colors for Astrologer (Green)
  static const Color astrologerGradientStart = B.red;
  static const Color astrologerGradientMiddle = Color(0xFFEA1A1F);
  static const Color astrologerGradientEnd = B.red600;

  // Text Colors
  static const Color textPrimaryLight = B.ink;
  static const Color textSecondaryLight = B.mute;
  static const Color textPrimaryDark = Color(0xFFFFFFFF);
  static const Color textSecondaryDark = Color(0xFFBDBDBD);

  // Border Colors
  static const Color borderLight = B.line;
  static const Color borderDark = Color(0xFF424242);

  // Divider Colors
  static const Color dividerLight = Color(0xFFBDBDBD);
  static const Color dividerDark = Color(0xFF616161);

  // Astrology Specific Colors
  static const Color zodiacFire = Color(0xFFFF6B35);
  static const Color zodiacEarth = Color(
    0xFF8BC34A,
  ); // Taurus, Virgo, Capricorn
  static const Color zodiacAir = B.yellow600;
  static const Color zodiacWater = B.red700;

  // Chat Colors (Customer view - red bubbles for user messages)
  static const Color chatBubbleUser = brandRed;
  static const Color chatBubbleAstrologer = Color(0xFFE0E0E0);
  static const Color chatBubbleUserText = Color(0xFFFFFFFF);
  static const Color chatBubbleAstrologerText = Color(0xFF212121);

  // Chat Colors for Astrologer view (green bubbles for user messages)
  static const Color astrologerChatBubbleUser = B.red;
  static const Color astrologerChatBubbleAstrologer = Color(0xFFE0E0E0);
  static const Color astrologerChatBubbleUserText = Color(0xFFFFFFFF);
  static const Color astrologerChatBubbleAstrologerText = Color(0xFF212121);

  // Status Colors for Astrologers
  static const Color onlineStatus = B.success;
  static const Color offlineStatus = Color(0xFF9E9E9E);
  static const Color busyStatus = B.yellow600;

  // Wallet & Payment Colors
  static const Color walletBalance = B.success;
  static const Color paymentSuccess = B.success;
  static const Color paymentPending = B.yellow600;
  static const Color paymentFailed = B.red;

  // Alias colors for backward compatibility
  static const Color background = backgroundLight;
  static const Color lightGray = grey300;
  static const Color textPrimary = textPrimaryLight;
  static const Color textSecondary = textSecondaryLight;
}
