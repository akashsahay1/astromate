import 'package:flutter/material.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/widgets/delete_account.dart';
import '../../models/enums.dart';
import '../../models/user.dart' as app_user;
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../bookings/assigned_bookings.dart';
import '../profile/profile.dart';
import '../profile/profile_completion_wizard.dart';
import '../support/help.dart';

/// Pandit app: Bookings dashboard + Profile. Mirrors the astrologer home: until the admin approves the
/// profile it shows the complete-profile / under-review / rejected banners instead of bookings.
class PanditHomeScreen extends StatefulWidget {
  const PanditHomeScreen({super.key});

  @override
  State<PanditHomeScreen> createState() => _PanditHomeScreenState();
}

class _PanditHomeScreenState extends State<PanditHomeScreen> {
  final _auth = getIt<AuthService>();
  late app_user.User? _user = _auth.currentUser;
  int _tab = 0;
  bool _reviewDialogShown = false;

  @override
  void initState() {
    super.initState();
    _refreshUser();
  }

  /// Picks up admin approval / rejection without a re-login.
  Future<void> _refreshUser() async {
    final fresh = await _auth.refreshCurrentUser();
    if (!mounted) return;
    setState(() => _user = fresh ?? _auth.currentUser);
    _maybeShowReviewDialog();
  }

  void _maybeShowReviewDialog() {
    final u = _user;
    if (_reviewDialogShown || u == null || !u.isProfileComplete || u.isAdminVerified || u.verificationStatus == VerificationStatus.rejected) return;
    _reviewDialogShown = true;
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.hourglass_top_rounded, color: AD.astro, size: 44),
        title: const Text('Verification pending'),
        content: const Text('Your profile is under review by our team. You\'ll be notified once approved. '
            'You can still update your profile while waiting.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Continue'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AC.sheet,
      body: _tab == 0
          ? (_user?.isAdminVerified == true && _user?.isActive == true
              ? AssignedBookingsView(name: _user!.publicName, role: 'pandit')
              : _ReviewState(user: _user, onRefresh: _refreshUser))
          : _PanditProfile(user: _user, onChanged: _refreshUser),
      bottomNavigationBar: AstroPillNav(
        items: const [AstroNavItem('Bookings', Icons.event_note_outlined), AstroNavItem('Profile', Icons.person_outline)],
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
      ),
    );
  }
}

/// Not approved yet: what to do next (same three states as the astrologer home).
class _ReviewState extends StatelessWidget {
  final app_user.User? user;
  final Future<void> Function() onRefresh;
  const _ReviewState({required this.user, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final u = user;
    final rejected = u?.verificationStatus == VerificationStatus.rejected;
    final complete = u?.isProfileComplete ?? false;
    final (IconData icon, Color color, String title, String text, String? action) = rejected
        ? (Icons.error_outline, AD.primary, 'Profile needs changes', 'Reason: ${u?.rejectionReason ?? 'not given'}. Update your profile to resubmit it.', 'Update profile')
        : !complete
            ? (Icons.person_outline, const Color(0xFFB7791F), 'Complete your profile',
                'Add your bio, experience, languages, puja specialties, address and bank details to get approved and receive puja bookings.', 'Complete profile')
            : (Icons.hourglass_top_rounded, AD.astro, 'Awaiting approval',
                'Our team is reviewing your profile. Puja bookings will appear here once you are approved. Pull down to refresh.', null);
    return RefreshIndicator(
      color: AD.offer,
      onRefresh: onRefresh,
      child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
        ExpertHeader(name: u?.name, subtitle: 'Pandit account'),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: AD.card(radius: 18, borderColor: color.withValues(alpha: 0.35)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, color: color, size: 28),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color))),
              ]),
              const SizedBox(height: 8),
              Text(text, style: const TextStyle(fontSize: 14, height: 1.4, color: AD.ink)),
              if (action != null) ...[
                const SizedBox(height: 14),
                AstroButton(action, height: 46, color: color, onPressed: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileCompletionWizard()));
                  await onRefresh();
                }),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Profile tab: links into the shared expert profile screens, help, logout, delete account.
class _PanditProfile extends StatelessWidget {
  final app_user.User? user;
  final Future<void> Function() onChanged;
  const _PanditProfile({required this.user, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final u = user;
    final status = u == null
        ? ''
        : u.isAdminVerified
            ? 'Verified pandit'
            : u.verificationStatus == VerificationStatus.rejected
                ? 'Changes requested'
                : (u.isProfileComplete ? 'Under review' : 'Profile incomplete');
    Future<void> push(Widget w) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
      await onChanged();
    }

    return ListView(padding: EdgeInsets.zero, children: [
      ExpertHeader(name: u?.name, subtitle: [if ((u?.username ?? '').isNotEmpty) '@${u!.username}', status].join(' · ')),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Container(
            decoration: AD.card(radius: 18),
            child: Column(children: [
              _row(Icons.person_outline, 'My profile', 'Personal info, username, specialties, address, bank', () => push(const ProfileScreen())),
              if (u != null && !u.isAdminVerified) ...[
                const Divider(height: 1, color: AC.line),
                _row(Icons.checklist, 'Complete profile', 'Step-by-step setup for approval', () => push(const ProfileCompletionWizard())),
              ],
              const Divider(height: 1, color: AC.line),
              _row(Icons.help_outline, 'Help & support', 'FAQs and contact', () => push(const HelpScreen())),
            ]),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton(
              onPressed: () => _logout(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB3261E),
                side: const BorderSide(color: Color(0xFFEFC9C6)),
                shape: const StadiumBorder(),
              ),
              child: const Text('Logout', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
          TextButton(
            onPressed: () => confirmAndDeleteAccount(context),
            child: const Text('Delete account', style: TextStyle(color: AC.mute, fontSize: 13, decoration: TextDecoration.underline)),
          ),
          const SizedBox(height: 90),
        ]),
      ),
    ]);
  }

  Widget _row(IconData icon, String title, String sub, VoidCallback onTap) => ListTile(
        onTap: onTap,
        leading: Icon(icon, color: AD.astro),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: AD.ink)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 12, color: AD.mutedFg)),
        trailing: const Icon(Icons.chevron_right, color: AD.mutedFg),
      );

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You can log in again to come back.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Logout', style: TextStyle(color: Color(0xFFB3261E)))),
        ],
      ),
    );
    if (ok != true) return;
    await getIt<AuthService>().signOut();
    if (context.mounted) Navigator.of(context).pushNamedAndRemoveUntil('/onboarding', (r) => false);
  }
}
