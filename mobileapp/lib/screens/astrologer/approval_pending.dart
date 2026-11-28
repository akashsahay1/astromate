import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/astro_design.dart';
import '../../models/enums.dart';
import '../../models/user.dart' as app_user;
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../profile/profile_completion_wizard.dart';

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
      Navigator.pushNamedAndRemoveUntil(context, '/astrologer/dashboard', (r) => false);
    } else if (tell) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Still waiting for approval')));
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
    String rate(double? r) => r == null || r <= 0 ? '—' : '₹${r.toStringAsFixed(0)}/min';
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AD.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        builder: (_, ctrl) => ListView(controller: ctrl, padding: const EdgeInsets.fromLTRB(20, 20, 20, 32), children: [
          const Text('My submitted details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AD.ink)),
          const SizedBox(height: 4),
          const Text('Under review — these can\'t be changed until our team responds.', style: TextStyle(color: AD.mutedFg)),
          const SizedBox(height: 16),
          for (final (k, v) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k, style: const TextStyle(fontSize: 12, color: AD.mutedFg)),
                const SizedBox(height: 2),
                Text(v.isEmpty ? '—' : v, style: const TextStyle(fontSize: 15, color: AD.ink)),
              ]),
            ),
        ]),
      ),
    );
  }

  Future<void> _logout() async {
    await _auth.signOut();
    if (mounted) Navigator.pushNamedAndRemoveUntil(context, '/onboarding', (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    final u = _u;
    final rejected = u?.verificationStatus == VerificationStatus.rejected;
    final complete = u?.isProfileComplete ?? false;
    final approvedButInactive = u != null && u.isAdminVerified && !u.isActive;
    final (IconData icon, Color color, String title, String text) = approvedButInactive
        ? (Icons.block, AD.offer, 'Account inactive', 'Your account is not active right now. Please contact support.')
        : rejected
            ? (Icons.error_outline, AD.offer, 'Changes needed', 'Your profile was not approved yet. Please fix it and it will be reviewed again.')
            : complete
                ? (Icons.hourglass_top, AD.gold, 'Under review', 'Thank you! Our team is checking your profile. We will email you once you are approved.')
                : (Icons.assignment_ind_outlined, AD.astro, 'Complete your profile', 'Add your details so our team can review and approve you. You can start consultations after approval.');

    return Scaffold(
      backgroundColor: AD.canvas,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 28, 20, 24), children: [
            Text('Hi ${u?.name ?? ''}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AD.ink)),
            const SizedBox(height: 4),
            const Text('Astrologer account', style: TextStyle(color: AD.mutedFg)),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: AD.white, borderRadius: BorderRadius.circular(AD.radiusCard), border: Border.all(color: AD.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, color: color, size: 40),
                const SizedBox(height: 12),
                Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AD.ink)),
                const SizedBox(height: 8),
                Text(text, style: const TextStyle(fontSize: 14, height: 1.4, color: AD.mutedFg)),
                if (!complete && (u?.profileMissing ?? []).isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('Still needed:', style: TextStyle(fontWeight: FontWeight.w700, color: AD.ink)),
                  const SizedBox(height: 6),
                  for (final m in u!.profileMissing!)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(children: [
                        const Icon(Icons.radio_button_unchecked, size: 16, color: AD.mutedFg),
                        const SizedBox(width: 8),
                        Expanded(child: Text(m, style: const TextStyle(color: AD.ink))),
                      ]),
                    ),
                ],
                if (rejected && (u?.rejectionReason ?? '').isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AD.muted, borderRadius: BorderRadius.circular(12)),
                    child: Text('Reason: ${u!.rejectionReason}', style: const TextStyle(color: AD.ink)),
                  ),
                ],
              ]),
            ),
            const SizedBox(height: 20),
            if (!approvedButInactive)
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: complete && !rejected ? _showDetails : _openProfile,
                  style: ElevatedButton.styleFrom(backgroundColor: AD.astro, foregroundColor: AD.white, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: Text(complete && !rejected ? 'View my submitted details' : rejected ? 'Fix my profile' : 'Complete profile',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              height: 50,
              child: OutlinedButton(
                onPressed: _checking ? null : () => _refresh(tell: true),
                style: OutlinedButton.styleFrom(foregroundColor: AD.astro, side: const BorderSide(color: AD.border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: _checking
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Check approval status'),
              ),
            ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: () => launchUrl(Uri.parse('mailto:support@astromate.online')),
              child: const Text('Need help? support@astromate.online'),
            ),
            TextButton(onPressed: _logout, child: const Text('Log out', style: TextStyle(color: AD.mutedFg))),
          ]),
        ),
      ),
    );
  }
}
