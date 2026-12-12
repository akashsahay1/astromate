import 'package:material_ui/material_ui.dart';
import 'brand.dart';
import '../../models/astrologer.dart';
import '../../services/socket/socket_service.dart';
import 'package:astromate/common/design/am_widgets.dart';

/// Rebuilds [builder] with the astrologer's live status ('online' | 'busy' | 'offline') whenever the
/// server pushes a change, so a card flips to Busy in place while the customer is scrolling.
class LiveStatus extends StatelessWidget {
  final Astrologer astrologer;
  final Widget Function(String status) builder;
  const LiveStatus(this.astrologer, this.builder, {super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: SocketService.liveStatus,
        builder: (_, live, _) => builder(live[astrologer.id] ?? astrologer.status),
      );
}

/// Photo dot: green online, amber busy, none offline
Color? statusDot(String status) => switch (status) { 'online' => B.success, 'busy' => B.yellow600, _ => null };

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
    return LiveStatus(a, (st) => GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: B.line),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: B.ink.withValues(alpha: 0.08), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 68,
            child: Column(children: [
              Stack(clipBehavior: Clip.none, children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: B.yellow, width: 2)),
                  child: ClipOval(
                    child: img == null || img.isEmpty
                        ? Container(color: B.fill, alignment: Alignment.center, child: Text(a.displayName.isNotEmpty ? a.displayName[0] : '?', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: B.ink)))
                        : netImage(img, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.person, color: B.mute)),
                  ),
                ),
                if (statusDot(st) != null)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(color: statusDot(st), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                    ),
                  ),
              ]),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(a.rating > 0 ? a.rating.toStringAsFixed(1) : 'New', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(width: 3),
                const Icon(Icons.star_rounded, size: 15, color: B.yellow),
              ]),
              Text('${a.totalConsultations} ${a.totalConsultations == 1 ? 'Order' : 'Orders'}', style: const TextStyle(fontSize: 11, color: B.mute)),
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
                const Icon(Icons.verified_outlined, size: 18, color: B.success),
              ]),
              const SizedBox(height: 8),
              // one specialty on one line, same as Home: "Tarot Reading & More" when there are several
              Row(children: [
                Expanded(
                  child: Text(a.skills.isEmpty ? '' : (a.skills.length > 1 ? '${a.skills.first} & More' : a.skills.first),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: B.mute, height: 1.4)),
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
                    onPressed: st == 'busy' ? null : onAction, // busy: no way to reach them until they are free
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      foregroundColor: B.red,
                      side: const BorderSide(color: B.red, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: Text(st == 'busy' ? 'Busy' : actionLabel, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    ));
  }

  Widget _meta(IconData icon, String text) => Row(children: [
        Icon(icon, size: 14, color: B.mute),
        const SizedBox(width: 7),
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: B.mute, height: 1.4))),
      ]);
}
