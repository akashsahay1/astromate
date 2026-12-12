import 'package:material_ui/material_ui.dart';
import 'brand.dart';
import 'package:astromate/common/design/am_widgets.dart';

/// Design image with a soft placeholder if the file is missing (images are generated placeholders for now).
class DesignImage extends StatelessWidget {
  final String name;
  final double? width, height;
  final BoxFit fit;
  const DesignImage(this.name, {super.key, this.width, this.height, this.fit = BoxFit.contain});

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/design/$name.png',
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.auto_awesome, color: B.mute),
        ),
      );
}

class AstroNavItem {
  final String label;
  final IconData icon;
  const AstroNavItem(this.label, this.icon);
}

/// Floating yellow pill bottom bar; the active item becomes a red chip with its label.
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
        decoration: BoxDecoration(color: B.yellow, borderRadius: BorderRadius.circular(32), boxShadow: B.sh2),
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
                      color: i == currentIndex ? B.red : Colors.transparent,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(items[i].icon, size: 24, color: i == currentIndex ? Colors.white : B.ink.withValues(alpha: 0.72)),
                        if (i == currentIndex) ...[
                          const SizedBox(width: 8),
                          Text(items[i].label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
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
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: B.sh1),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(fit: StackFit.expand, children: [
                  ColoredBox(
                    color: B.fill,
                    child: imageUrl == null
                        ? Padding(padding: const EdgeInsets.all(8), child: fallback)
                        : netImage(imageUrl!, fit: BoxFit.cover,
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
                          colors: [B.ink.withValues(alpha: 0.8), B.ink.withValues(alpha: 0)],
                        ),
                      ),
                      child: Text(title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white, height: 1.15)),
                    ),
                  ),
                ]),
              ),
              Container(
                color: B.ink,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(bar, maxLines: 1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ),
            ]),
          ),
          if (description != null) ...[
            const SizedBox(height: 6),
            Text(description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, height: 1.35, color: B.mute)),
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
