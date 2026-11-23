import 'package:flutter/material.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/widgets/delete_account.dart';
import '../../config/config.dart';
import '../../models/enums.dart';
import '../../models/user.dart' as app_user;
import '../../services/api/seller_api_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../bookings/puja_services.dart' show BookingsMessage, rupees;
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
      backgroundColor: AC.sheet,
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

/// Red gradient header used on every seller tab.
class SellerHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  const SellerHeader({super.key, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 22),
        decoration: const BoxDecoration(gradient: AD.offerGradient, borderRadius: BorderRadius.vertical(bottom: Radius.circular(24))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: AD.white, fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(color: AD.white.withValues(alpha: 0.85), fontSize: 13)),
        ]),
      );
}

/// Error body for a seller list: "waiting for approval" for SELLER_NOT_APPROVED, else the message + retry.
Widget sellerErrorView(Object error, {required VoidCallback onRetry, required VoidCallback onNotApproved}) {
  final notApproved = error is SellerApiError && error.notApproved;
  return SizedBox(
    height: 340,
    child: BookingsMessage(
      icon: notApproved ? Icons.hourglass_top_rounded : Icons.wifi_off,
      text: notApproved ? 'Waiting for approval. $error' : '$error',
      action: notApproved ? 'Check again' : 'Try again',
      onAction: notApproved ? onNotApproved : onRetry,
    ),
  );
}

String _shopName(app_user.User? u) => (u?.businessName ?? '').trim().isNotEmpty ? u!.businessName!.trim() : (u?.name ?? 'Your shop');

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
    final (IconData icon, Color color, String title, String text, String? action, Widget? screen) = inactive
        ? (Icons.block, AD.primary, 'Account not active', 'Your seller account is not active right now. Please contact ${Config.supportEmail}.', null, null)
        : rejected
            ? (
                Icons.error_outline,
                AD.primary,
                'Application needs changes',
                'Reason: ${(u?.rejectionReason ?? '').trim().isEmpty ? 'not given' : u!.rejectionReason}.\n'
                    'Fix the details below — saving any section sends your application for review again.',
                'Fix & resubmit',
                const ProfileScreen(),
              )
            : !complete
                ? (
                    Icons.storefront_outlined,
                    const Color(0xFFB7791F),
                    'Complete your seller profile',
                    'Add your business name, contact details, address, bank account and PAN card. '
                        'Our team reviews it before you can list products.',
                    'Complete profile',
                    const ProfileCompletionWizard(),
                  )
                : (
                    Icons.hourglass_top_rounded,
                    AD.astro,
                    'Under review',
                    'Thanks! Our team is reviewing your seller profile. You can add products and receive orders once you are approved. '
                        'Pull down to refresh.',
                    null,
                    null,
                  );
    return RefreshIndicator(
      color: AD.offer,
      onRefresh: onRefresh,
      child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
        SellerHeader(title: _shopName(u), subtitle: 'Seller account'),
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
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => screen!));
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
      color: AD.offer,
      onRefresh: _refresh,
      child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
        SellerHeader(title: _shopName(widget.user), subtitle: 'Your products and orders'),
        FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator(color: AD.astro)));
            }
            if (snap.hasError) return sellerErrorView(snap.error!, onRetry: _refresh, onNotApproved: widget.onNotApproved);
            final d = snap.data!;
            int n(String group, String key) => ((d[group] as Map?)?[key] as num?)?.toInt() ?? 0;
            final revenue = ((d['revenue'] as Map?)?['delivered_total'] as num?)?.toDouble() ?? 0;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 10, runSpacing: 10, children: [
                  _tile('To ship', '${n('orders', 'to_fulfil')}', Icons.local_shipping_outlined),
                  _tile('Total orders', '${n('orders', 'total')}', Icons.receipt_long_outlined),
                  _tile('Live products', '${n('products', 'live')}', Icons.storefront_outlined),
                  _tile('In review', '${n('products', 'pending')}', Icons.hourglass_top_rounded),
                  if (n('products', 'rejected') > 0) _tile('Need changes', '${n('products', 'rejected')}', Icons.error_outline),
                  _tile('Delivered sales', rupees(revenue), Icons.currency_rupee),
                ]),
                const SizedBox(height: 18),
                AstroButton('Add a product', icon: Icons.add, onPressed: () async {
                  final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const SellerProductForm()));
                  if (saved == true) _refresh();
                }),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => widget.goTo(2),
                  icon: const Icon(Icons.local_shipping_outlined, size: 18),
                  label: Text(n('orders', 'to_fulfil') > 0 ? 'Ship ${n('orders', 'to_fulfil')} pending order(s)' : 'View orders',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AD.astro,
                    side: const BorderSide(color: AD.border),
                    minimumSize: const Size.fromHeight(46),
                    shape: const StadiumBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('New products and changes to name, price or photos are reviewed by our team before they appear in the shop. '
                    'Sales shown are the value of your delivered items; payouts are settled by Astromate.',
                    style: TextStyle(fontSize: 12, color: AD.mutedFg, height: 1.4)),
              ]),
            );
          },
        ),
      ]),
    );
  }

  Widget _tile(String label, String value, IconData icon) => Builder(
        builder: (context) => Container(
          width: (MediaQuery.of(context).size.width - 32 - 10) / 2, // two per row
          padding: const EdgeInsets.all(14),
          decoration: AD.card(radius: 16),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: AD.muted, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: AD.astro, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AD.astro)),
                Text(label, style: const TextStyle(fontSize: 12, color: AD.mutedFg)),
              ]),
            ),
          ]),
        ),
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
    final status = u == null
        ? ''
        : u.isAdminVerified
            ? 'Approved seller'
            : u.verificationStatus == VerificationStatus.rejected
                ? 'Changes requested'
                : (u.isProfileComplete ? 'Under review' : 'Profile incomplete');
    Future<void> push(Widget w) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
      await onChanged();
    }

    return ListView(padding: EdgeInsets.zero, children: [
      SellerHeader(title: _shopName(u), subtitle: [if ((u?.name ?? '').isNotEmpty) u!.name, status].join(' · ')),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Container(
            decoration: AD.card(radius: 18),
            child: Column(children: [
              _row(Icons.person_outline, 'My profile', 'Business, contact, address, bank & PAN', () => push(const ProfileScreen())),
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
