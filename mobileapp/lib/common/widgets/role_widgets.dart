import 'package:material_ui/material_ui.dart';
import '../design/am_widgets.dart';
import '../design/brand.dart';
import '../../models/enums.dart';
import '../../models/user.dart' as app_user;
import '../../services/api/seller_api_service.dart';

/// Pieces shared by the seller and pandit apps.

/// Plain page title used on the seller list tabs (Products, Orders).
class SellerHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  const SellerHeader({super.key, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 14, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: B.ink, fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(color: B.mute, fontSize: 13)),
        ]),
      );
}

/// Avatar + small overline + bold name (+ trailing badge/icon). Shared by the seller and pandit apps.
class RoleHeader extends StatelessWidget {
  final String name;
  final String overline;
  final String? photo;
  final Widget? trailing;
  const RoleHeader({super.key, required this.name, required this.overline, this.photo, this.trailing});

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 14, 16, 4),
      child: Row(children: [
        CircleAvatar(
          radius: 24,
          backgroundColor: B.yellow,
          foregroundImage: (photo ?? '').isEmpty ? null : NetworkImage(photo!),
          child: Text(initials, style: const TextStyle(color: B.ink, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(overline, style: const TextStyle(fontSize: 12, color: B.mute)),
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: B.ink)),
          ]),
        ),
        ?trailing,
      ]),
    );
  }
}

/// Status badge for an expert/seller account.
AmBadge accountBadge(app_user.User u) => u.isAdminVerified
    ? const AmBadge('Approved', tone: AmTone.success)
    : u.verificationStatus == VerificationStatus.rejected
        ? const AmBadge('Changes needed', tone: AmTone.danger)
        : u.isProfileComplete
            ? const AmBadge('Under review', tone: AmTone.warn)
            : const AmBadge('Incomplete', tone: AmTone.neutral);

/// The not-yet-approved card: icon tile, title (+ badge), text, the reviewer's quoted note, main action and "Check approval status".
class ApprovalStateCard extends StatelessWidget {
  final IconData icon;
  final bool problem;
  final String title;
  final String text;
  final String? badge;
  final String? quote;
  final String? action;
  final VoidCallback? onAction;
  final Future<void> Function() onRefresh;
  const ApprovalStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    required this.onRefresh,
    this.problem = false,
    this.badge,
    this.quote,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: B.card(B.rCard),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: problem ? B.red50 : B.yellow, borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: problem ? B.red : B.ink),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink))),
              if (badge != null) AmBadge(badge!, tone: AmTone.warn),
            ]),
            const SizedBox(height: 6),
            Text(text, style: const TextStyle(fontSize: 13.5, height: 1.45, color: B.mute)),
            if (quote != null) ...[
              const SizedBox(height: 12),
              AmNote('"$quote"', icon: Icons.chat_bubble_outline, tone: AmTone.danger),
            ],
          ]),
        ),
        const SizedBox(height: 14),
        if (action != null) ...[
          AmButton(action!, icon: Icon(problem ? Icons.edit_outlined : Icons.arrow_forward), onPressed: onAction),
          const SizedBox(height: 10),
        ],
        AmButton('Check approval status', kind: AmButtonKind.outline, icon: const Icon(Icons.refresh), onPressed: onRefresh),
      ]);
}

/// Error body for a seller list: "waiting for approval" for SELLER_NOT_APPROVED, else the message + retry.
Widget sellerErrorView(Object error, {required VoidCallback onRetry, required VoidCallback onNotApproved}) {
  final notApproved = error is SellerApiError && error.notApproved;
  return AmEmpty(
    icon: notApproved ? Icons.hourglass_top_rounded : Icons.wifi_off,
    title: notApproved ? 'Waiting for approval' : 'Something went wrong',
    text: '$error',
    action: AmButton(notApproved ? 'Check again' : 'Try again', kind: AmButtonKind.outline, small: true, expand: false,
        onPressed: notApproved ? onNotApproved : onRetry),
  );
}
