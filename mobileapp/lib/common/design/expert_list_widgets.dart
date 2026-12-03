import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'brand.dart';
import '../../models/astrologer.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import 'astro_design.dart';

/// Client design pieces for the Chat / Call astrologer lists (Lovable routes/astrologers.index.tsx).
class EX {
  EX._();
  static const red = B.red;
  static const coral = Color(0xFFEA1A1F);
  static const yellow = B.yellow;
  static const goldLine = B.yellow;
  static const green = B.success;
  static const blue = B.red; // was blue: action buttons are red
  static const heading = Color(0xFFA8672A);
  static const banner = Color(0xFFF1EDE3);
  static const line = B.line;
  static const sub = B.mute;
  static const bg = B.bg;
}

/// Red→coral header: greeting + logo pill + small yellow dot.
class ExpertListHeader extends StatelessWidget {
  const ExpertListHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final name = (getIt<AuthService>().currentUser?.name ?? '').split(' ').first;
    final h = DateTime.now().hour;
    final greeting = h < 12 ? 'good morning' : (h < 17 ? 'good afternoon' : 'good evening');
    return Stack(clipBehavior: Clip.none, children: [
      Container(
        padding: EdgeInsets.fromLTRB(18, MediaQuery.of(context).padding.top + 14, 18, 22),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [EX.red, EX.coral], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(8)),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(greeting, style: const TextStyle(color: AD.white, fontSize: 11)),
              Text(name.isEmpty ? 'hello' : 'hello, $name',
                  style: const TextStyle(color: AD.white, fontSize: 19, fontWeight: FontWeight.w700)),
            ]),
          ),
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: AD.white, borderRadius: BorderRadius.circular(24)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/images/logo_mark.png', width: 26, height: 26),
              const SizedBox(width: 5),
              Image.asset('assets/images/logo_wordmark.png', height: 18),
            ]),
          ),
        ]),
      ),
      Positioned(
        left: 68,
        bottom: -8,
        child: Container(width: 16, height: 16, decoration: const BoxDecoration(color: EX.yellow, shape: BoxShape.circle)),
      ),
    ]);
  }
}

/// Bordered bar: yellow category chip (opens filters) + heading that is also the search field.
class ExpertFilterBar extends StatelessWidget {
  final String title; // "Chat with Astrologer" / "Call with Astrologer"
  final String filterLabel;
  final TextEditingController searchController;
  final VoidCallback onFilter;
  const ExpertFilterBar({super.key, required this.title, required this.searchController, required this.onFilter, this.filterLabel = 'All'});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: AD.white,
        border: Border.all(color: const Color(0xFFCCCCCC), width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        GestureDetector(
          onTap: onFilter,
          child: Container(
            constraints: const BoxConstraints(minWidth: 84),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: EX.yellow,
              border: Border.all(color: EX.goldLine, width: 2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.grid_view_rounded, size: 16, color: AD.ink),
              const SizedBox(width: 5),
              Text(filterLabel, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AD.ink)),
              const Icon(Icons.keyboard_arrow_down, size: 18, color: AD.ink),
            ]),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: searchController,
            style: const TextStyle(fontSize: 16, color: AD.ink),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              hintText: title,
              hintStyle: const TextStyle(color: EX.heading, fontSize: 17),
              suffixIcon: ValueListenableBuilder(
                valueListenable: searchController,
                builder: (_, v, _) => v.text.isEmpty
                    ? const Icon(Icons.search, color: EX.heading, size: 20)
                    : GestureDetector(onTap: searchController.clear, child: const Icon(Icons.close, size: 18, color: EX.sub)),
              ),
              suffixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 20),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Rotating question banner with dots.
class ExpertQuestionBanner extends StatefulWidget {
  const ExpertQuestionBanner({super.key});
  @override
  State<ExpertQuestionBanner> createState() => _ExpertQuestionBannerState();
}

class _ExpertQuestionBannerState extends State<ExpertQuestionBanner> {
  static const _items = [
    ('When will I get married?', 'kundli-milan-rings'),
    ('What does my future hold?', 'kundli-chart'),
    ('What do my stars say?', 'horoscope-wheel'),
    ('Which gemstone is right for me?', 'gemstone'),
  ];
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 4), (_) => setState(() => _i = (_i + 1) % _items.length));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (text, img) = _items[_i];
    return Column(children: [
      Container(
        height: 92,
        margin: const EdgeInsets.symmetric(horizontal: 14),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: EX.banner, border: Border.all(color: EX.line), borderRadius: BorderRadius.circular(8)),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Row(key: ValueKey(_i), children: [
            Expanded(child: Text(text, style: const TextStyle(fontSize: 15, color: EX.sub))),
            DesignImage(img, width: 84, height: 84),
          ]),
        ),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var k = 0; k < _items.length; k++)
          GestureDetector(
            onTap: () => setState(() => _i = k),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: k == _i ? AD.ink : const Color(0xFFBBBBBB), shape: BoxShape.circle),
              ),
            ),
          ),
      ]),
    ]);
  }
}

/// List card: avatar with gold ring + rating + orders | name ✓, green ₹/min badge, skills, languages, experience, outline action.
class ExpertCard extends StatelessWidget {
  final Astrologer astrologer;
  final double rate;
  final String actionLabel;
  final VoidCallback onTap;
  final VoidCallback onAction;
  const ExpertCard({super.key, required this.astrologer, required this.rate, required this.actionLabel, required this.onTap, required this.onAction});

  @override
  Widget build(BuildContext context) {
    final a = astrologer;
    final img = a.profileImage;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AD.white,
          border: Border.all(color: EX.line),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: AD.ink.withValues(alpha: 0.08), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 68,
            child: Column(children: [
              Stack(clipBehavior: Clip.none, children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: EX.goldLine, width: 2)),
                  child: ClipOval(
                    child: img == null || img.isEmpty
                        ? Container(color: AD.muted, alignment: Alignment.center, child: Text(a.displayName.isNotEmpty ? a.displayName[0] : '?', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AD.astro)))
                        : Image.network(img, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.person, color: AD.mutedFg)),
                  ),
                ),
                if (a.isOnline)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(color: EX.green, shape: BoxShape.circle, border: Border.all(color: AD.white, width: 2)),
                    ),
                  ),
              ]),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(a.rating > 0 ? a.rating.toStringAsFixed(1) : 'New', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(width: 3),
                const Icon(Icons.star_rounded, size: 15, color: EX.yellow),
              ]),
              Text('${a.totalConsultations} ${a.totalConsultations == 1 ? 'Order' : 'Orders'}', style: const TextStyle(fontSize: 11, color: EX.sub)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Username gets the full row so every name (max 15 chars) shows at the same size.
              // FittedBox only kicks in on a very narrow phone; price moved to the line below for room.
              Row(children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(a.displayName, maxLines: 1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.2)),
                  ),
                ),
                const SizedBox(width: 5),
                const Icon(Icons.verified_outlined, size: 18, color: EX.green),
              ]),
              const SizedBox(height: 8),
              // one specialty on one line, same as Home: "Tarot Reading & More" when there are several
              Row(children: [
                Expanded(
                  child: Text(a.skills.isEmpty ? '' : (a.skills.length > 1 ? '${a.skills.first} & More' : a.skills.first),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: EX.sub, height: 1.4)),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(color: B.yellow, borderRadius: BorderRadius.circular(6)),
                  child: Text('₹${rate.toStringAsFixed(rate % 1 == 0 ? 0 : 1)}/min',
                      style: const TextStyle(color: B.ink, fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 6),
              _meta(Icons.translate, a.languages.join(' & ')),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: _meta(Icons.schedule, 'Experience: ${a.experienceYears} Years')),
                SizedBox(
                  width: 74,
                  height: 30,
                  child: OutlinedButton(
                    onPressed: onAction,
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      foregroundColor: _quiet ? B.ink2 : B.red,
                      side: BorderSide(color: _quiet ? B.ink2 : B.red, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: Text(actionLabel, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  // busy/offline experts get a grey "Notify" instead of the red call/chat action
  bool get _quiet => actionLabel.toLowerCase().startsWith('notify');

  Widget _meta(IconData icon, String text) => Row(children: [
        Icon(icon, size: 14, color: EX.sub),
        const SizedBox(width: 7),
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: EX.sub, height: 1.4))),
      ]);
}
