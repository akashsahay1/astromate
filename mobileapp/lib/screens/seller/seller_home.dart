import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/design/brand.dart';
import '../../common/widgets/delete_account.dart';
import '../../config/config.dart';
import '../../models/enums.dart';
import '../../models/user.dart' as app_user;
import '../../services/api/seller_api_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../bookings/puja_services.dart' show rupees;
import '../profile/profile.dart';
import '../profile/profile_completion_wizard.dart';
import '../support/help.dart';
import 'seller_orders.dart';
import 'seller_products.dart';

/// Merch seller app: Dashboard / Products / Orders / Profile. Until the admin approves the seller, the first three
/// tabs show the complete-profile / under-review / rejected state instead (the seller API refuses them anyway).
class SellerHomeScreen extends StatefulWidget {
  const SellerHomeScreen({super.key});

  @override
  State<SellerHomeScreen> createState() => _SellerHomeScreenState();
}

class _SellerHomeScreenState extends State<SellerHomeScreen> {
  final _auth = getIt<AuthService>();
  late app_user.User? _user = _auth.currentUser;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _refreshUser();
  }

  /// Picks up admin approval / rejection without a re-login.
  Future<void> _refreshUser() async {
    final fresh = await _auth.refreshCurrentUser();
    if (mounted) setState(() => _user = fresh ?? _auth.currentUser);
  }

  @override
  Widget build(BuildContext context) {
    final approved = _user?.isAdminVerified == true && _user?.isActive == true;
    return Scaffold(
      backgroundColor: B.bg,
      body: switch (_tab) {
        3 => _SellerProfile(user: _user, onChanged: _refreshUser),
        _ when !approved => _ReviewState(user: _user, onRefresh: _refreshUser),
        0 => _Dashboard(user: _user!, onNotApproved: _refreshUser, goTo: (t) => setState(() => _tab = t)),
        1 => SellerProductsTab(onNotApproved: _refreshUser),
        _ => SellerOrdersTab(onNotApproved: _refreshUser),
      },
      bottomNavigationBar: AstroPillNav(
        items: const [
          AstroNavItem('Home', Icons.dashboard_outlined),
          AstroNavItem('Products', Icons.inventory_2_outlined),
          AstroNavItem('Orders', Icons.local_shipping_outlined),
          AstroNavItem('Profile', Icons.person_outline),
        ],
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
      ),
    );
  }
}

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
          decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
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

String _shopName(app_user.User? u) => (u?.businessName ?? '').trim().isNotEmpty ? u!.businessName!.trim() : (u?.name ?? 'Your shop');

String _overline(app_user.User? u) => ['Seller', if ((u?.displayId ?? '').isNotEmpty) u!.displayId!].join(' · ');

/// Not approved yet: what to do next.
class _ReviewState extends StatelessWidget {
  final app_user.User? user;
  final Future<void> Function() onRefresh;
  const _ReviewState({required this.user, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final u = user;
    final rejected = u?.verificationStatus == VerificationStatus.rejected;
    final complete = u?.isProfileComplete ?? false;
    final inactive = u?.isAdminVerified == true; // verified but the account isn't active
    final reason = (u?.rejectionReason ?? '').trim();
    Future<void> open(Widget screen) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
      await onRefresh();
    }

    final card = inactive
        ? ApprovalStateCard(
            icon: Icons.block,
            problem: true,
            title: 'Account not active',
            text: 'Your seller account is not active right now. Please contact ${Config.supportEmail}.',
            onRefresh: onRefresh,
          )
        : rejected
            ? ApprovalStateCard(
                icon: Icons.error_outline,
                problem: true,
                title: 'Changes needed',
                text: 'Fix the details our team asked for. Saving any section sends your application for review again.',
                quote: reason.isEmpty ? 'No reason given' : reason,
                action: 'Fix my profile',
                onAction: () => open(const ProfileScreen()),
                onRefresh: onRefresh,
              )
            : !complete
                ? ApprovalStateCard(
                    icon: Icons.storefront_outlined,
                    title: 'Complete your seller profile',
                    text: 'Add your business name, contact details, address, bank account and PAN card. '
                        'Our team reviews it before you can list products.',
                    action: 'Complete profile',
                    onAction: () => open(const ProfileCompletionWizard()),
                    onRefresh: onRefresh,
                  )
                : ApprovalStateCard(
                    icon: Icons.schedule,
                    title: 'Under review',
                    badge: '1–2 days',
                    text: 'Thank you. Our team is checking your seller profile. You can add products and receive orders once you are approved.',
                    onRefresh: onRefresh,
                  );
    return RefreshIndicator(
      color: B.red,
      onRefresh: onRefresh,
      child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
        RoleHeader(name: _shopName(u), overline: _overline(u), photo: u?.profilePicture),
        Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), child: card),
        if (!inactive)
          const Center(child: Text('Need help? ${Config.supportEmail}', style: TextStyle(fontSize: 12.5, color: B.mute))),
      ]),
    );
  }
}

class _Dashboard extends StatefulWidget {
  final app_user.User user;
  final VoidCallback onNotApproved;
  final ValueChanged<int> goTo;
  const _Dashboard({required this.user, required this.onNotApproved, required this.goTo});

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  late Future<Map<String, dynamic>> _future = SellerApi.summary();

  Future<void> _refresh() async {
    setState(() => _future = SellerApi.summary());
    await _future.catchError((_) => <String, dynamic>{});
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: B.red,
      onRefresh: _refresh,
      child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
        RoleHeader(name: _shopName(widget.user), overline: _overline(widget.user), photo: widget.user.profilePicture),
        FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator(color: B.red)));
            }
            if (snap.hasError) return sellerErrorView(snap.error!, onRetry: _refresh, onNotApproved: widget.onNotApproved);
            final d = snap.data!;
            int n(String group, String key) => ((d[group] as Map?)?[key] as num?)?.toInt() ?? 0;
            final revenue = ((d['revenue'] as Map?)?['delivered_total'] as num?)?.toDouble() ?? 0;
            final toShip = n('orders', 'to_fulfil'), pending = n('products', 'pending'), rejected = n('products', 'rejected');
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: _stat('To ship', '$toShip')),
                  const SizedBox(width: 10),
                  Expanded(child: _stat('Delivered sales', rupees(revenue))),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: _stat('Live products', '${n('products', 'live')}')),
                  const SizedBox(width: 10),
                  Expanded(child: _stat('Total orders', '${n('orders', 'total')}')),
                ]),
                if (pending > 0) ...[
                  const SizedBox(height: 12),
                  AmNote('$pending product${pending == 1 ? ' is' : 's are'} waiting for approval.', icon: Icons.inventory_2_outlined),
                ],
                if (rejected > 0) ...[
                  const SizedBox(height: 12),
                  AmNote('$rejected product${rejected == 1 ? ' needs' : 's need'} changes. Open Products to fix ${rejected == 1 ? 'it' : 'them'}.',
                      icon: Icons.error_outline, tone: AmTone.danger),
                ],
                const SizedBox(height: 18),
                AmGroup(header: 'To do', children: [
                  AmRow(
                    icon: Icons.local_shipping_outlined,
                    iconTone: toShip > 0 ? AmTone.warn : AmTone.neutral,
                    title: toShip > 0 ? 'Ship $toShip pending order${toShip == 1 ? '' : 's'}' : 'View orders',
                    subtitle: 'Pack, ship and deliver',
                    trailing: toShip > 0 ? const AmBadge('Pack', tone: AmTone.warn) : null,
                    onTap: () => widget.goTo(2),
                  ),
                  AmRow(
                    icon: Icons.add,
                    iconTone: AmTone.danger,
                    title: 'Add a product',
                    subtitle: 'Every product is reviewed before it goes live',
                    onTap: () async {
                      final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const SellerProductForm()));
                      if (saved == true) _refresh();
                    },
                  ),
                ]),
                const SizedBox(height: 14),
                const Text('New products and changes to name, price or photos are reviewed by our team before they appear in the shop. '
                    'Sales shown are the value of your delivered items; payouts are settled by Astromate.',
                    style: TextStyle(fontSize: 12, color: B.mute, height: 1.4)),
              ]),
            );
          },
        ),
      ]),
    );
  }

  Widget _stat(String label, String value) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: B.mute)),
          const SizedBox(height: 2),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: B.ink)),
        ]),
      );
}

/// Profile tab: shared profile screens (business, contact, address, bank + PAN), help, logout, delete account.
class _SellerProfile extends StatelessWidget {
  final app_user.User? user;
  final Future<void> Function() onChanged;
  const _SellerProfile({required this.user, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final u = user;
    Future<void> push(Widget w) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
      await onChanged();
    }

    return ListView(padding: EdgeInsets.zero, children: [
      RoleHeader(
        name: _shopName(u),
        overline: [_overline(u), if ((u?.name ?? '').isNotEmpty) u!.name].join(' · '),
        photo: u?.profilePicture,
        trailing: u == null ? null : accountBadge(u),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AmGroup(children: [
            AmRow(icon: Icons.person_outline, iconTone: AmTone.danger, title: 'My profile', subtitle: 'Business, contact, address, bank & PAN',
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
