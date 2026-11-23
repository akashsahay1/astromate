import 'package:flutter/material.dart';

/// Client design system (Lovable "astromate app" reference, _context/astromate app.zip).
/// Colours are the design's OKLCH tokens converted to sRGB.
class AD {
  AD._();

  static const ink = Color(0xFF131426); // --foreground
  static const astro = Color(0xFF141654); // --astro: deep indigo (buttons, headings, active nav)
  static const primary = Color(0xFFF92048); // --primary: pink-red accents
  static const gold = Color(0xFFF6B900); // --gold: nav bar, yellow buttons
  static const offer = Color(0xFFE60B1D); // --offer: red header
  static const offerLight = Color(0xFFF2252B);
  static const offerDark = Color(0xFFC80012);
  static const offerDeep = Color(0xFF9B0007);
  static const muted = Color(0xFFF3F3F7);
  static const mutedFg = Color(0xFF666875);
  static const border = Color(0xFFDDDDE3);
  static const canvas = Color(0xFFF1F1F4);
  static const brandSoft = Color(0xFFE98888);
  static const service = Color(0xFFF2F5FD);
  static const success = Color(0xFF1F9D55);
  static const white = Colors.white;

  // Calling screen
  static const callBase = Color(0xFF3B2A63);
  static const callViolet = Color(0xFF7A3FA8);
  static const callGreen = Color(0xFF24AD48);
  static const callRed = Color(0xFFE0262C);

  static const radiusCard = 22.0; // 1.35rem

  static final shadowCard = [BoxShadow(color: ink.withValues(alpha: 0.10), blurRadius: 15, offset: const Offset(0, 5))];
  static final shadowNav = [BoxShadow(color: ink.withValues(alpha: 0.10), blurRadius: 25, offset: const Offset(0, -8))];

  static const offerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [offerLight, offer, offerDark],
    stops: [0, 0.55, 1],
  );

  /// White card with border + soft shadow (service-card / quick-card / rounded-card).
  static BoxDecoration card({double radius = radiusCard, Color? borderColor}) => BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? border),
        boxShadow: shadowCard,
      );

  static String asset(String name) => 'assets/images/design/$name.png';
}

/// Design image with a soft placeholder if the file is missing (images are generated placeholders for now).
class DesignImage extends StatelessWidget {
  final String name;
  final double? width, height;
  final BoxFit fit;
  const DesignImage(this.name, {super.key, this.width, this.height, this.fit = BoxFit.contain});

  @override
  Widget build(BuildContext context) => Image.asset(
        AD.asset(name),
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(color: AD.muted, borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.auto_awesome, color: AD.mutedFg),
        ),
      );
}

class AstroNavItem {
  final String label;
  final IconData icon;
  const AstroNavItem(this.label, this.icon);
}

/// Floating yellow pill bottom bar; the active item becomes an indigo chip with its label.
class AstroPillNav extends StatelessWidget {
  final List<AstroNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  const AstroPillNav({super.key, required this.items, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Container(
        height: 64,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: AD.gold, borderRadius: BorderRadius.circular(32), boxShadow: AD.shadowNav),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < items.length; i++)
              Semantics(
                button: true,
                selected: i == currentIndex,
                label: items[i].label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 48,
                    padding: EdgeInsets.symmetric(horizontal: i == currentIndex ? 18 : 12),
                    decoration: BoxDecoration(
                      color: i == currentIndex ? AD.astro : Colors.transparent,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(items[i].icon, size: 24, color: i == currentIndex ? AD.white : AD.astro),
                        if (i == currentIndex) ...[
                          const SizedBox(width: 8),
                          Text(items[i].label, style: const TextStyle(color: AD.white, fontWeight: FontWeight.w700, fontSize: 14)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Section header: indigo extra-bold title (optionally on a muted chip) + black "see all" arrow pill.
class AstroSectionHeader extends StatelessWidget {
  final String title;
  final bool chip;
  final VoidCallback? onSeeAll;
  final String? seeAllText;
  const AstroSectionHeader(this.title, {super.key, this.chip = false, this.onSeeAll, this.seeAllText});

  @override
  Widget build(BuildContext context) {
    final text = Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AD.astro));
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: chip
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(color: AD.muted, borderRadius: BorderRadius.circular(4)),
                    child: text,
                  )
                : text,
          ),
        ),
        if (onSeeAll != null)
          seeAllText != null
              ? TextButton(
                  onPressed: onSeeAll,
                  child: Text(seeAllText!, style: const TextStyle(color: AD.mutedFg, fontWeight: FontWeight.w600, fontSize: 14)),
                )
              : Semantics(
                  button: true,
                  label: 'See all $title',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: onSeeAll,
                    child: Container(
                      width: 48,
                      height: 32,
                      decoration: BoxDecoration(color: AD.ink, borderRadius: BorderRadius.circular(16)),
                      child: const Icon(Icons.arrow_forward, color: AD.white, size: 20),
                    ),
                  ),
                ),
      ],
    );
  }
}

/// Indigo rounded button with icon (the design's "Call" buttons).
class AstroButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;
  final double radius;
  final Color color;
  final Color foreground;
  const AstroButton(this.label,
      {super.key, this.icon, this.onPressed, this.height = 48, this.radius = 24, this.color = AD.astro, this.foreground = AD.white});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: height,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: foreground,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
            padding: EdgeInsets.zero,
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Icon(icon, size: 16), const SizedBox(width: 8)],
            Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}

/// 3-column home grid card (मूल्य योजना / पूजा सेवाएं / वेद मंत्र जाप / ब्लॉग): square image with the
/// name on a dark gradient, navy bar ("Just ₹599" or "6 min read"), two-line description below.
class AstroTileCard extends StatelessWidget {
  final String title, bar;
  final String? description, imageUrl;
  final String fallbackImage; // design asset name
  final VoidCallback onTap;
  const AstroTileCard(
      {super.key, required this.title, required this.bar, this.description, this.imageUrl, required this.fallbackImage, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fallback = DesignImage(fallbackImage, fit: BoxFit.contain);
    return Semantics(
      button: true,
      label: [title, bar, ?description].join('. '),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: AD.white, borderRadius: BorderRadius.circular(12), boxShadow: AD.shadowCard),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(fit: StackFit.expand, children: [
                  ColoredBox(
                    color: AD.muted,
                    child: imageUrl == null
                        ? Padding(padding: const EdgeInsets.all(8), child: fallback)
                        : Image.network(imageUrl!, fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Padding(padding: const EdgeInsets.all(8), child: fallback)),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(6, 20, 6, 6),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [AD.ink.withValues(alpha: 0.8), AD.ink.withValues(alpha: 0)],
                        ),
                      ),
                      child: Text(title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AD.white, height: 1.15)),
                    ),
                  ),
                ]),
              ),
              Container(
                color: AD.astro,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(bar, maxLines: 1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AD.white)),
                ),
              ),
            ]),
          ),
          if (description != null) ...[
            const SizedBox(height: 6),
            Text(description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, height: 1.35, color: AD.mutedFg)),
          ],
        ]),
      ),
    );
  }
}

/// Lays [children] out three per row; rows take their natural height (no overflow at large text sizes).
class AstroTileGrid extends StatelessWidget {
  final List<Widget> children;
  const AstroTileGrid({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < children.length; i += 3) ...[
          if (i > 0) const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var j = i; j < i + 3; j++) ...[
              if (j > i) const SizedBox(width: 10),
              Expanded(child: j < children.length ? children[j] : const SizedBox.shrink()),
            ],
          ]),
        ],
      ]);
}
