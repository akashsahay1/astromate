import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/design/brand.dart';
import '../../config/config.dart';
import '../../common/widgets/delete_account.dart';
import '../../models/enums.dart';
import '../../models/user.dart' as app_user;
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../bookings/assigned_bookings.dart';
import '../profile/profile.dart';
import '../seller/seller_home.dart' show ApprovalStateCard, RoleHeader, accountBadge;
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
    showAmDialog(context,
        icon: Icons.schedule,
        tone: AmTone.warn,
        title: 'Verification pending',
        message: 'Our team is reviewing your profile. We will let you know once you are approved. You can still update your profile meanwhile.',
        primary: 'Continue');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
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

String _overline(app_user.User? u) => ['Pandit', if ((u?.displayId ?? '').isNotEmpty) u!.displayId!].join(' · ');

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
    final reason = (u?.rejectionReason ?? '').trim();
    Future<void> open() async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileCompletionWizard()));
      await onRefresh();
    }

    final card = rejected
        ? ApprovalStateCard(
            icon: Icons.error_outline,
            problem: true,
            title: 'Changes needed',
            text: 'Update your profile with what our team asked for. Saving sends it back for review.',
            quote: reason.isEmpty ? 'No reason given' : reason,
            action: 'Fix my profile',
            onAction: open,
            onRefresh: onRefresh,
          )
        : !complete
            ? ApprovalStateCard(
                icon: Icons.person_outline,
                title: 'Complete your profile',
                text: 'Add your bio, experience, languages, puja specialties, address and bank details to get approved and receive puja bookings.',
                action: 'Complete profile',
                onAction: open,
                onRefresh: onRefresh,
              )
            : ApprovalStateCard(
                icon: Icons.schedule,
                title: 'Under review',
                badge: '1–2 days',
                text: 'Thank you. Our team is checking your profile. Puja bookings will appear here once you are approved.',
                onRefresh: onRefresh,
              );
    return RefreshIndicator(
      color: B.red,
      onRefresh: onRefresh,
      child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
        RoleHeader(name: u?.name ?? '', overline: _overline(u), photo: u?.profilePicture, trailing: u == null ? null : accountBadge(u)),
        Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), child: card),
        const Center(child: Text('Need help? ${Config.supportEmail}', style: TextStyle(fontSize: 12.5, color: B.mute))),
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
    Future<void> push(Widget w) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
      await onChanged();
    }

    return ListView(padding: EdgeInsets.zero, children: [
      RoleHeader(
        name: u?.name ?? '',
        overline: [_overline(u), if ((u?.username ?? '').isNotEmpty) '@${u!.username}'].join(' · '),
        photo: u?.profilePicture,
        trailing: u == null ? null : accountBadge(u),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AmGroup(children: [
            AmRow(icon: Icons.person_outline, iconTone: AmTone.danger, title: 'My profile', subtitle: 'Personal info, username, specialties, address, bank',
                onTap: () => push(const ProfileScreen())),
            if (u != null && !u.isAdminVerified)
              AmRow(icon: Icons.checklist, iconTone: AmTone.warn, title: 'Complete profile', subtitle: 'Step-by-step setup for approval',
                  onTap: () => push(const ProfileCompletionWizard())),
          ]),
          const SizedBox(height: 14),
          AmGroup(children: [
            AmRow(icon: Icons.help_outline, title: 'Help & support', subtitle: 'Common answers and contact', onTap: () => push(const HelpScreen())),
            AmRow(icon: Icons.logout, title: 'Log out', trailing: const SizedBox.shrink(), onTap: () => _logout(context)),
          ]),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () => confirmAndDeleteAccount(context),
              child: const Text('Delete account', style: TextStyle(color: B.mute, fontSize: 13, decoration: TextDecoration.underline)),
            ),
          ),
        ]),
      ),
    ]);
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await amConfirm(context, title: 'Log out?', message: 'You can log in again to come back.', confirm: 'Log out', icon: Icons.logout);
    if (ok != true) return;
    await getIt<AuthService>().signOut();
    if (context.mounted) Navigator.of(context).pushNamedAndRemoveUntil('/onboarding', (r) => false);
  }
}
