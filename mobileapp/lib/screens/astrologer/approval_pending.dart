import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../config/config.dart';
import '../../models/enums.dart';
import '../../models/user.dart' as app_user;
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../profile/profile_completion_wizard.dart';
import 'astrologer_details.dart' show formatRate;

/// The only screen an astrologer sees until the admin approves them: their status, finishing or
/// fixing the profile, checking again, and logging out. No dashboard, consultations or wallet.
class ApprovalPendingScreen extends StatefulWidget {
  const ApprovalPendingScreen({super.key});

  @override
  State<ApprovalPendingScreen> createState() => _ApprovalPendingScreenState();
}

class _ApprovalPendingScreenState extends State<ApprovalPendingScreen> {
  final _auth = getIt<AuthService>();
  bool _checking = false;

  app_user.User? get _u => _auth.currentUser;

  Future<void> _refresh({bool tell = false}) async {
    setState(() => _checking = true);
    try {
      await _auth.refreshCurrentUser();
    } catch (_) {/* keep showing the last known status */}
    if (!mounted) return;
    setState(() => _checking = false);
    final u = _u;
    if (u != null && u.isAdminVerified && u.isActive) {
      Navigator.pushNamedAndRemoveUntil(context, '/home', (r) => false);
    } else if (tell) {
      showAmToast(context, 'Still waiting for approval', tone: AmTone.warn);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _openProfile() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileCompletionWizard()));
    if (mounted) _refresh();
  }

  // Under review: the submitted details, read-only
  void _showDetails() {
    final u = _u;
    if (u == null) return;
    String list(List<String>? l) => (l ?? []).where((e) => e.trim().isNotEmpty).join(', ');
    String rate(double? r) => r == null || r <= 0 ? '—' : '${formatRate(r)}/min';
    final acct = u.accountNumber ?? '';
    final rows = <(String, String)>[
      ('Name', u.name),
      ('Username', u.username ?? ''),
      ('Email', u.email ?? ''),
      ('Phone', u.phone ?? ''),
      ('Experience', u.experienceYears == null ? '' : '${u.experienceYears} years'),
      ('Languages', list(u.languages)),
      ('Skills', list(u.skills)),
      ('Qualifications', list(u.qualifications)),
      ('About', u.bio ?? ''),
      ('Chat / Call / Video', '${rate(u.chatRate)} · ${rate(u.callRate)} · ${rate(u.videoRate)}'),
      ('City', [u.city, u.state].where((e) => (e ?? '').isNotEmpty).join(', ')),
      ('Bank', [u.bankName, if (acct.length > 4) '••••${acct.substring(acct.length - 4)}', u.ifscCode].where((e) => (e ?? '').isNotEmpty).join(' · ')),
    ];
    showAmSheet(
      context,
      title: 'My submitted details',
      child: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const AmNote('Under review. These can\'t be changed until our team responds.', icon: Icons.schedule),
        const SizedBox(height: 12),
        AmGroup(children: [for (final (k, v) in rows) AmRow(title: k, subtitle: v.isEmpty ? '—' : v)]),
      ]),
    );
  }

  Future<void> _logout() async {
    await _auth.signOut();
    if (mounted) Navigator.pushNamedAndRemoveUntil(context, '/welcome', (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    final u = _u;
    final rejected = u?.verificationStatus == VerificationStatus.rejected;
    // Only the server's list decides; without it (refresh failed) the local guess could hide "Complete profile"
    final complete = u?.profileMissing?.isEmpty ?? false;
    final approvedButInactive = u != null && u.isAdminVerified && !u.isActive;
    final missing = u?.profileMissing ?? const <String>[];
    final reason = u?.rejectionReason ?? '';
    final (IconData icon, bool red, String title, String text) = approvedButInactive
        ? (Icons.block, true, 'Account inactive', 'Your account is not active right now. Please contact support.')
        : rejected
            ? (Icons.error_outline, true, 'Changes needed', 'Your profile was not approved yet. Please fix it and it will be reviewed again.')
            : complete
                ? (Icons.schedule, false, 'Under review', 'Thank you. Our team is checking your profile and will email you once you\'re approved.')
                : (Icons.person_outline, false, 'Complete your profile', 'Add these so our team can review you. You can start consultations after approval.');
    final underReview = complete && !rejected && !approvedButInactive;
    final firstName = (u?.name ?? '').trim().split(' ').first;

    return Scaffold(
      backgroundColor: B.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: B.red,
          onRefresh: _refresh,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 24), children: [
            Text(firstName.isEmpty ? 'Namaste' : 'Namaste, $firstName', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: B.ink)),
            const SizedBox(height: 2),
            const Text('Astrologer account', style: TextStyle(fontSize: 13, color: B.mute)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: B.card(B.rCard),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: red ? B.red50 : B.yellow, borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: red ? B.red : B.ink, size: 22),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink))),
                  if (underReview) const AmBadge('1–2 days', tone: AmTone.warn),
                ]),
                // Changes needed: the reviewer's note is quoted instead of the generic text
                if (rejected && reason.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  AmNote('"$reason"', icon: Icons.chat_bubble_outline, tone: AmTone.danger),
                ] else ...[
                  const SizedBox(height: 6),
                  Text(text, style: const TextStyle(fontSize: 13.5, height: 1.4, color: B.mute)),
                ],
                if (!complete && missing.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('STILL NEEDED', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
                  const SizedBox(height: 6),
                  for (final m in missing)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(children: [
                        const Icon(Icons.close, size: 16, color: B.red),
                        const SizedBox(width: 8),
                        Expanded(child: Text(m, style: const TextStyle(fontSize: 13.5, color: B.ink))),
                      ]),
                    ),
                ],
              ]),
            ),
            const SizedBox(height: 16),
            if (!approvedButInactive) ...[
              underReview
                  ? AmButton('View my submitted details', kind: AmButtonKind.dark, icon: const Icon(Icons.visibility_outlined), onPressed: _showDetails)
                  : AmButton(rejected ? 'Fix my profile' : 'Complete profile', icon: rejected ? const Icon(Icons.edit_outlined) : null, onPressed: _openProfile),
              const SizedBox(height: 10),
            ],
            AmButton('Check approval status',
                kind: AmButtonKind.outline, icon: const Icon(Icons.refresh), loading: _checking, onPressed: () => _refresh(tell: true)),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => launchUrl(Uri.parse('mailto:${Config.supportEmail}')),
              style: TextButton.styleFrom(foregroundColor: B.mute),
              child: const Text('Need help? ${Config.supportEmail}', style: TextStyle(fontSize: 13)),
            ),
            TextButton(
              onPressed: _logout,
              style: TextButton.styleFrom(foregroundColor: B.mute),
              child: const Text('Log out', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}
