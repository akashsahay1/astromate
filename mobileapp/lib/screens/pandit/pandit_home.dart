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
import '../../services/socket/socket_service.dart';
import '../bookings/assigned_bookings.dart';
import '../consultation/incoming_calls.dart';
import '../profile/profile.dart';
import '../profile/profile_completion_wizard.dart';
import '../support/help.dart';
import '../../common/widgets/role_widgets.dart';

/// Pandit app: Bookings dashboard + Profile. Mirrors the astrologer home: until the admin approves the
/// profile it shows the complete-profile / under-review / rejected banners instead of bookings.
class PanditHomeScreen extends StatefulWidget {
  const PanditHomeScreen({super.key});

  @override
  State<PanditHomeScreen> createState() => _PanditHomeScreenState();
}

class _PanditHomeScreenState extends State<PanditHomeScreen> with IncomingCalls {
  final _auth = getIt<AuthService>();
  late app_user.User? _user = _auth.currentUser;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _refreshUser();
    _listenForCalls();
  }

  /// Free in-app calls with booking customers (no phone numbers): ring and answer like Home does.
  Future<void> _listenForCalls() async {
    await initCallNotifications();
    try {
      await getIt<SocketService>().connect();
      if (mounted) listenForCalls();
    } catch (e) {
      debugPrint('❌ Pandit socket connect failed: $e');
    }
  }

  @override
  void dispose() {
    cancelCallListeners();
    getIt<SocketService>().disconnect();
    super.dispose();
  }

  /// Picks up admin approval / rejection without a re-login.
  Future<void> _refreshUser() async {
    final fresh = await _auth.refreshCurrentUser();
    if (!mounted) return;
    setState(() => _user = fresh ?? _auth.currentUser); // the "Under review" card says it; no extra dialog
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      body: _user?.isAdminVerified == true && _user?.isActive == true
          ? BookingPrompter(role: 'pandit', child: _tab == 0 ? const AssignedBookingsView(role: 'pandit') : _PanditProfile(user: _user, onChanged: _refreshUser))
          : _tab == 0
              ? _ReviewState(user: _user, onRefresh: _refreshUser)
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
    final complete = u?.profileMissing?.isEmpty ?? false; // the server's rule only (see approval_pending)
    final reason = (u?.rejectionReason ?? '').trim();
    Future<void> open() async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileCompletionWizard()));
      await onRefresh();
    }

    final card = u != null && u.isAdminVerified && !u.isActive
        ? ApprovalStateCard(
            icon: Icons.block,
            problem: true,
            title: 'Account inactive',
            text: 'Your account is not active right now. Please contact support.',
            onRefresh: onRefresh,
          )
        : rejected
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
    if (context.mounted) Navigator.of(context).pushNamedAndRemoveUntil('/welcome', (r) => false);
  }
}
