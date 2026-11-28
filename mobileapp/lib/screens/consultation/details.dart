import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../astrologer/consultations.dart';

/// Receipt-style consultation summary (approved design: consultation/details.dart).
class ConsultationDetailsScreen extends StatelessWidget {
  final ConsultationItem consultation;
  final bool isAstrologer;

  const ConsultationDetailsScreen({
    super.key,
    required this.consultation,
    this.isAstrologer = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = consultation;
    final mins = c.duration.inMinutes;
    final secs = c.duration.inSeconds % 60;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: const Text('Consultation'),
        backgroundColor: B.bg,
        foregroundColor: B.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _card(Row(children: [
            _avatar(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.clientName.isEmpty ? 'Customer' : c.clientName,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text('${_getTypeLabel()} · ${DateFormat('d MMM, h:mm a').format(c.scheduledTime)}',
                    style: const TextStyle(color: B.mute, fontSize: 13)),
              ]),
            ),
            AmBadge(_getStatusLabel(), tone: _statusTone()),
          ])),
          const SizedBox(height: 12),
          _card(Column(children: [
            _kv('Duration', secs > 0 ? '$mins min $secs s' : '$mins min', first: true),
            _kv(isAstrologer ? 'Amount' : 'Charged', '₹${c.amount.toStringAsFixed(2)}'),
            _kv('Session ID', c.id),
          ])),
          if (c.notes?.isNotEmpty == true) ...[
            const SizedBox(height: 12),
            _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Notes', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 6),
              Text(c.notes!, style: const TextStyle(color: B.ink2, fontSize: 13.5, height: 1.4)),
            ])),
          ],
          if (c.rating != null) ...[
            const SizedBox(height: 12),
            _card(Column(children: [
              Text(isAstrologer ? 'Customer rating' : 'How was it?', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 4),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < 5; i++)
                  Icon(i < c.rating!.round() ? Icons.star_rounded : Icons.star_outline_rounded, color: B.yellow600, size: 30),
              ]),
              if (c.review?.isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text(c.review!, textAlign: TextAlign.center, style: const TextStyle(color: B.mute, fontSize: 13)),
              ],
            ])),
          ],
        ],
      ),
    );
  }

  Widget _card(Widget child) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
        child: child,
      );

  Widget _kv(String k, String v, {bool first = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: first ? null : const BoxDecoration(border: Border(top: BorderSide(color: B.line))),
        child: Row(children: [
          Text(k, style: const TextStyle(color: B.mute, fontSize: 13)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(v,
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, fontFeatures: [FontFeature.tabularFigures()])),
          ),
        ]),
      );

  Widget _avatar() {
    final initial = consultation.clientName.isEmpty ? '?' : consultation.clientName[0].toUpperCase();
    final fallback = Text(initial, style: const TextStyle(color: B.warnInk, fontWeight: FontWeight.w700, fontSize: 18));
    return CircleAvatar(
      radius: 24,
      backgroundColor: B.yellow100,
      child: consultation.clientImage.isEmpty
          ? fallback
          : ClipOval(
              child: Image.network(consultation.clientImage, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback),
            ),
    );
  }

  String _getTypeLabel() {
    switch (consultation.type) {
      case ConsultationType.chat:
        return 'Chat';
      case ConsultationType.voiceCall:
        return 'Voice call';
      case ConsultationType.videoCall:
        return 'Video call';
    }
  }

  String _getStatusLabel() {
    switch (consultation.status) {
      case ConsultationStatus.active:
        return 'Active';
      case ConsultationStatus.upcoming:
        return 'Upcoming';
      case ConsultationStatus.completed:
        return 'Completed';
      case ConsultationStatus.cancelled:
        return 'Cancelled';
    }
  }

  AmTone _statusTone() {
    switch (consultation.status) {
      case ConsultationStatus.active:
        return AmTone.success;
      case ConsultationStatus.upcoming:
        return AmTone.warn;
      case ConsultationStatus.completed:
        return AmTone.neutral;
      case ConsultationStatus.cancelled:
        return AmTone.danger;
    }
  }
}
