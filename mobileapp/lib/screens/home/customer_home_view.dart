import 'dart:ui' show ImageFilter;

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/design/brand.dart';
import '../../common/design/expert_list_widgets.dart' show LiveStatus, statusDot;
import '../../models/astrologer.dart';
import '../../models/booking.dart';
import '../../models/enums.dart' show VerificationStatus;
import '../../models/product.dart';
import '../../models/site_content.dart';
import '../../services/service_locator.dart';
import '../bookings/puja_services.dart' show PujaDetailScreen;
import 'articles.dart';
import '../notifications/notifications.dart' show NotificationBell;
import '../../common/utils/format.dart';

/// Customer home (approved design 2026-11-28): one admin banner image with glass chips on top,
/// then a sheet holding the original card grid and the content sections.
/// Data and actions come from HomeScreen, which keeps the calling/chat/wallet logic; the banner is fetched here.
class CustomerHomeView extends StatefulWidget {
  final String userName;
  final String? userImage;
  final double walletBalance;
  final List<Astrologer> astrologers;
  /// Home lists: null while loading (or after a failed load, see [loadFailed]); a real empty list hides the section.
  final List<Product>? products;
  final List<PujaService>? plans, pujas, mantras;
  final List<BlogPost>? blogs;

  /// A home list failed to load: unloaded sections show Retry instead of a spinner.
  final bool loadFailed;
  final bool loadingAstrologers;
  final int cartCount;
  final Future<void> Function() onRefresh;
  final void Function(Astrologer) onCall;
  final void Function(Astrologer) onOpenAstrologer;
  final VoidCallback onCallList,
      onChatList,
      onWallet,
      onStore,
      onGemstones,
      onCart,
      onProfile,
      onSupport,
      onHoroscope;
  final void Function(Product) onProduct;
  final void Function(String type)
  onPuja; // 'puja' | 'mantra' | 'consultation' (price plans)
  final void Function(String tool)
  onTool; // 'kundli' | 'milan' | 'panchang' | 'loshu' | 'lucky' | 'mobile' | 'chaldean'

  /// Wallet chip "Add"; falls back to [onWallet].
  final VoidCallback? onAddMoney;

  /// Banner tap with the admin's `target` map ({type:'screen'|'url', screen?, id?, url?}).
  final void Function(Map<String, dynamic> target)? onBannerTap;

  const CustomerHomeView({
    super.key,
    required this.userName,
    this.userImage,
    required this.walletBalance,
    required this.astrologers,
    this.products,
    this.loadFailed = false,
    this.plans,
    this.pujas,
    this.mantras,
    this.blogs,
    required this.loadingAstrologers,
    required this.cartCount,
    required this.onRefresh,
    required this.onCall,
    required this.onOpenAstrologer,
    required this.onCallList,
    required this.onChatList,
    required this.onWallet,
    required this.onStore,
    required this.onGemstones,
    required this.onCart,
    required this.onProfile,
    required this.onSupport,
    required this.onHoroscope,
    required this.onProduct,
    required this.onTool,
    required this.onPuja,
    this.onAddMoney,
    this.onBannerTap,
  });

  @override
  State<CustomerHomeView> createState() => _CustomerHomeViewState();
}

class _CustomerHomeViewState extends State<CustomerHomeView> {
  // ponytail: in-memory only; the banner is cheap to refetch on every open
  static Map<String, dynamic>? _banner;
  static bool _bannerFetched = false; // spinner until the first answer (later refetches keep the current banner)
  int _bannerReq = 0; // only the latest fetch may set the banner (they can finish out of order)

  CustomerHomeView get w => widget;

  @override
  void initState() {
    super.initState();
    _loadBanner();
  }

  @override
  void didUpdateWidget(CustomerHomeView old) {
    super.didUpdateWidget(old);
    // Low-balance banner swaps in/out with the wallet, so refetch when the balance changes
    if (old.walletBalance != w.walletBalance) _loadBanner();
  }

  /// GET /app/home-banner (shared Dio adds the base URL and Bearer token). null / error / timeout → fallback asset.
  Future<void> _loadBanner() async {
    final req = ++_bannerReq;
    try {
      final r = await getIt<Dio>().get('/app/home-banner').timeout(const Duration(seconds: 10));
      final d = r.data;
      if (d is! Map || d['success'] != true) throw Exception('bad response');
      final b = (d['data'] as Map?)?['banner'];
      final next = b is Map && (b['image_url'] as String?)?.isNotEmpty == true ? Map<String, dynamic>.from(b) : null;
      if (mounted && req == _bannerReq) setState(() => _banner = next);
    } catch (_) {
      // Error / timeout → bundled fallback banner
      if (mounted && req == _bannerReq) setState(() => _banner = null);
    } finally {
      _bannerFetched = true;
    }
  }

  Future<void> _refresh() => Future.wait([w.onRefresh(), _loadBanner()]);

  /// Fixed-height cards grow with the phone's text size (capped at 1.3 in main.dart).
  double _scale(BuildContext c) => MediaQuery.textScalerOf(c).scale(100) / 100;

  /// Big featured card: prefers an astrologer who is logged in and online (logout sets them offline);
  /// when nobody is online it still shows one (the admin's featured astrologer, who the server sorts first).
  Astrologer? get _featured => w.astrologers.where((a) => a.isOnline).firstOrNull ?? w.astrologers.firstOrNull;

  @override
  Widget build(BuildContext context) {
    final featured = _featured;
    return ColoredBox(
      color: B.bg,
      child: RefreshIndicator(
        onRefresh: _refresh,
        color: B.red,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _hero(context),
            // Sheet overlaps the banner by 26px
            Transform.translate(
              offset: const Offset(0, -26),
              child: Container(
                decoration: const BoxDecoration(
                  color: B.bg,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                ),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _servicesGrid(featured),
                    const SizedBox(height: 28),
                    _sect('Our astrologers', w.onCallList),
                    const SizedBox(height: 10),
                    _astrologerGrid(context),
                    const SizedBox(height: 24),
                    _divider('more from Astromate'),
                    const SizedBox(height: 16),
                    _quickLinks(context),
                    const SizedBox(height: 28),
                    // Real lowest per-minute rate instead of the design's "Save 50% Off" badges
                    _promoPair(
                      context,
                      ('Chat', _fromRate(w.astrologers.map((a) => a.chatRate)), 'With Astrology\nExperts', 'chat-expert', w.onChatList),
                      ('Call', _fromRate(w.astrologers.map((a) => a.callRate)), 'To Get Personal\nGuidance', 'call-expert', w.onCallList),
                    ),
                    ..._serviceSection(context, 'Price plans', w.plans, 'price-plan', () => w.onPuja('consultation')),
                    const SizedBox(height: 28),
                    _promoPair(
                      context,
                      (
                        'Astro Insights',
                        null,
                        'Astrology Readings\nFor You',
                        'ved-mantra',
                        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AstroInsightsScreen())),
                      ),
                      ('Pooja', _startsAt(w.pujas), 'Personalised Pooja\nServices', 'pooja', () => w.onPuja('puja')),
                    ),
                    ..._serviceSection(context, 'Puja services', w.pujas, 'pooja', () => w.onPuja('puja')),
                    const SizedBox(height: 28),
                    _promoPair(
                      context,
                      ('Ved Mantra Jaap', _startsAt(w.mantras), 'By Verified\nVedic Pandits', 'ved-mantra-jaap', () => w.onPuja('mantra')),
                      ('Price Plan', _startsAt(w.plans), 'To Get Personal\nGuidance', 'price-plan', () => w.onPuja('consultation')),
                    ),
                    ..._serviceSection(context, 'Ved mantra jaap', w.mantras, 'ved-mantra-jaap', () => w.onPuja('mantra')),
                    if (w.products?.isEmpty != true) ...[
                      const SizedBox(height: 28),
                      _sect('Suggested for you', w.onStore),
                      const SizedBox(height: 12),
                      w.products == null ? _loadingGrid('products') : _productGrid(context),
                    ],
                    ..._blogSection(context),
                    const SizedBox(height: 28),
                    _helpCard(),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────── Banner + glass chips ─────────────

  Widget _hero(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final top = MediaQuery.paddingOf(context).top;
    final url = _banner?['image_url'] as String?;
    final target = _banner?['target'];
    // Bundled fallback: only when there is no admin banner, the fetch failed, or the image fails to load.
    // The yellow gradient + logo only shows if the asset itself is missing.
    final gradient = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [B.yellow100, B.yellow, B.yellow600]),
      ),
      alignment: const Alignment(0, 0.25),
      child: Container(
        width: 72,
        height: 72,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(20), boxShadow: B.sh1),
        child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.asset('assets/images/app_icon.png')),
      ),
    );
    final placeholder = Image.asset(
      'assets/images/home_banner_fallback.jpg',
      fit: BoxFit.cover,
      alignment: Alignment.bottomCenter,
      errorBuilder: (_, _, _) => gradient,
    );
    // While the banner is being fetched / downloaded: plain grey with a grey spinner
    // (not the fallback picture, which made it flash fallback → admin banner)
    final loading = Container(
      color: B.fill,
      alignment: const Alignment(0, 0.2),
      child: const SizedBox(width: 30, height: 30, child: CircularProgressIndicator(strokeWidth: 3, color: B.red)),
    );
    // No admin banner → the fallback opens the horoscope
    final Map<String, dynamic> tapTarget =
        url != null && target is Map ? Map<String, dynamic>.from(target) : const {'type': 'screen', 'screen': 'horoscope'};
    // Banner is 1080:706 (= 375x245, same as the admin preview). Top 37% sits under the status bar and chips,
    // bottom 11% under the card sheet; admin keeps those plain. Phones with a taller status bar get the extra on top.
    return SizedBox(
      height: width * 706 / 1080 + (top - 44).clamp(0, 40),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            button: true,
            label: 'Banner',
            child: GestureDetector(
              onTap: w.onBannerTap == null ? null : () => w.onBannerTap!(tapTarget),
              child: url == null
                  ? (_bannerFetched ? placeholder : loading)
                  : netImage(
                      url,
                      fit: BoxFit.cover,
                      alignment: Alignment.bottomCenter,
                      gaplessPlayback: true, // keep the current banner on screen while a refetched one loads
                      loading: loading,
                      errorBuilder: (_, _, _) => placeholder,
                    ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            top: top + 6,
            child: Row(
              children: [
                Expanded(child: Align(alignment: Alignment.centerLeft, child: _userChip())),
                // cart only once something is in it, just left of the logo
                if (w.cartCount > 0) ...[const SizedBox(width: 10), _cartChip()],
                const SizedBox(width: 10),
                NotificationBell(
                  button: (tap) => GestureDetector(
                    onTap: tap,
                    child: _glass(
                      shape: BoxShape.circle,
                      child: const SizedBox(width: 40, height: 40, child: Icon(Icons.notifications_outlined, color: Colors.white, size: 20)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // colour logo on a solid white circle
                Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: B.sh1),
                  child: Image.asset('assets/images/logo_mark.png', semanticLabel: 'Astromate'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _glass({required Widget child, BorderRadius? radius, BoxShape shape = BoxShape.rectangle}) {
    final inner = BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Container(
        decoration: BoxDecoration(color: B.ink.withValues(alpha: 0.32), shape: shape),
        child: child,
      ),
    );
    return shape == BoxShape.circle ? ClipOval(child: inner) : ClipRRect(borderRadius: radius ?? BorderRadius.circular(99), child: inner);
  }

  Widget _userChip() {
    final first = w.userName.trim().split(' ').first;
    return _glass(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              label: 'Account',
              child: GestureDetector(
                onTap: w.onProfile,
                child: Container(
                  width: 32,
                  height: 32,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                  // the user's own photo; the person icon only when there is none (or it fails to load)
                  child: (w.userImage ?? '').isEmpty
                      ? const Icon(Icons.person_outline, color: Colors.white, size: 18)
                      : netImage(w.userImage!, fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(Icons.person_outline, color: Colors.white, size: 18)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: GestureDetector(
                onTap: w.onWallet,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      first.isEmpty ? 'Hello' : first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700, height: 1.15),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'Wallet ${rupees(w.walletBalance)} · ',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 10.5, height: 1.2),
                          ),
                        ),
                        Semantics(
                          button: true,
                          label: 'Add money',
                          excludeSemantics: true,
                          child: GestureDetector(
                            onTap: w.onAddMoney ?? w.onWallet,
                            child: const Text(
                              'Add',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                                decoration: TextDecoration.underline,
                                decorationColor: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartChip() => Semantics(
    button: true,
    label: 'Cart, ${w.cartCount} items',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: w.onCart,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _glass(
            shape: BoxShape.circle,
            child: const SizedBox(width: 40, height: 40, child: Icon(Icons.shopping_bag_outlined, color: Colors.white, size: 20)),
          ),
          Positioned(
              right: -2,
              top: -2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 16),
                height: 16,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: B.yellow, borderRadius: BorderRadius.circular(8)),
                alignment: Alignment.center,
                child: Text('${w.cartCount}', style: const TextStyle(fontSize: 10, color: B.ink, fontWeight: FontWeight.w800, height: 1)),
              ),
            ),
        ],
      ),
    ),
  );

  // ───────────── Card grid (Arvind ji's layout) ─────────────

  Widget _servicesGrid(Astrologer? featured) {
    final luckyMobile = _serviceTile('Lucky Mobile Number', 'explore more', 'lucky-number-phone', () => w.onTool('mobile'));
    final horoscope = _serviceTile('Horoscope', 'explore more', 'horoscope-wheel', w.onHoroscope);
    final addMoney = _serviceTile('Add Money Wallet', 'add money', 'add-money-rupee', w.onAddMoney ?? w.onWallet);
    // IntrinsicHeight + stretch: the left card matches the right column's height (bottoms aligned)
    final top = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: featured != null ? _featuredCard(featured) : _kundliCard()),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              children: [
                if (featured != null) ...[
                  _kundliCard(),
                  const SizedBox(height: 10),
                  Expanded(child: luckyMobile),
                ] else ...[
                  luckyMobile,
                  const SizedBox(height: 10),
                  horoscope,
                ],
              ],
            ),
          ),
        ],
      ),
    );
    // Featured spans two rows beside Kundli + Lucky Mobile Number; Horoscope | Add Money below
    return Column(
      children: [
        top,
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (featured != null) ...[Expanded(child: horoscope), const SizedBox(width: 10)],
              Expanded(child: addMoney),
            ],
          ),
        ),
      ],
    );
  }

  Widget _featuredCard(Astrologer a) {
    // Whole card opens the profile; the Call button handles its own tap
    return LiveStatus(a, (st) => GestureDetector(
      onTap: () => w.onOpenAstrologer(a),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: B.card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The card matches the right column's height: the photo takes any spare height (at least
            // 152), so the details below stay tight and Call sits right under the price.
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 152),
                child: Stack(children: [
              Positioned.fill(child: _photo(a, height: 152)),
              // Green "Online" / amber "Busy" label, none when offline
              if (statusDot(st) != null)
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
                    decoration: BoxDecoration(color: statusDot(st), borderRadius: BorderRadius.circular(99), boxShadow: B.sh1),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.circle, size: 8, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(st == 'busy' ? 'Busy' : 'Online', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                    ]),
                  ),
                ),
            ]),
              ),
            ),
            Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _nameTick(a, 16)),
                        const SizedBox(width: 4),
                        _rating(a, 13),
                      ],
                    ),
                    const SizedBox(height: 3),
                    _langRow(a),
                    const SizedBox(height: 3),
                    Text(
                      // one specialty on one line: "Tarot Reading & More" when there are several
                      _specialty(a),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: B.ink2),
                    ),
                    const SizedBox(height: 4),
                    // experience on the price line, so the name sits right above the languages
                    Row(children: [
                      _rate(a.callRate, 18),
                      const Spacer(),
                      AmBadge('${a.experienceYears}+ yrs', tone: AmTone.warn),
                    ]),
                    const SizedBox(height: 10),
                    _callOrBusy(a, st),
                  ],
                ),
            ),
          ],
        ),
      ),
    ));
  }

  /// Call button, or a disabled "Busy" in its place while they are on a call or chat (no way to reach them)
  Widget _callOrBusy(Astrologer a, String status) => status == 'busy'
      ? const AmButton('Busy', small: true, icon: Icon(Icons.schedule))
      : AmButton('Call', small: true, icon: const Icon(Icons.call_outlined), onPressed: () => w.onCall(a));

  /// Free Kundli: title on top, large chart, red button (the bigger card in the right column).
  Widget _kundliCard() {
    return GestureDetector(
      onTap: () => w.onTool('kundli'),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: B.card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Free Kundli', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: B.ink)),
            const SizedBox(height: 6),
            const DesignImage('kundli-chart', height: 124), // tight-cropped chart fills the card width
            const SizedBox(height: 10),
            AmButton('Get now', small: true, onPressed: () => w.onTool('kundli')),
          ],
        ),
      ),
    );
  }

  /// Title + subtitle on the left, picture on the right (vertically centred); clipped so it never overflows.
  Widget _serviceTile(String title, String sub, String img, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: '$title, $sub',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 96),
          clipBehavior: Clip.antiAlias,
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: B.card(),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.2, color: B.ink),
                    ),
                    const SizedBox(height: 3),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: B.mute)),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              DesignImage(img, width: 48, height: 48),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────── Sections ─────────────

  /// Section header: bold title, red "See all" link.
  Widget _sect(String title, VoidCallback? onSeeAll) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: B.ink))),
      if (onSeeAll != null)
        TextButton(
          onPressed: onSeeAll,
          style: TextButton.styleFrom(
            foregroundColor: B.red,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(0, 36),
            textStyle: const TextStyle(fontFamily: B.font, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          child: const Text('See all'),
        ),
    ],
  );

  Widget _astrologerGrid(BuildContext context) {
    if (w.loadingAstrologers) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(color: B.red)),
      );
    }
    // Everyone (online or not), minus the one already in the featured card
    final featured = _featured;
    final list = w.astrologers.where((a) => a != featured).take(4).toList();
    if (list.isEmpty) {
      if (w.loadFailed && w.astrologers.isEmpty) return _failed('astrologers');
      // the only one is already in the featured card
      if (featured != null) return const SizedBox.shrink();
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text('No astrologers available', style: TextStyle(color: B.mute)),
      );
    }
    // Rows of two, each row as tall as its taller card: the card fits its content (same padding on
    // every side, no empty band above Call) and both Call buttons in a row still line up.
    return Column(children: [
      for (var r = 0; r < list.length; r += 2) ...[
        if (r > 0) const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _astrologerCard(list[r])),
            const SizedBox(width: 10),
            Expanded(child: r + 1 < list.length ? _astrologerCard(list[r + 1]) : const SizedBox()),
          ]),
        ),
      ],
    ]);
  }

  Widget _astrologerCard(Astrologer a) {
    return LiveStatus(a, (st) => GestureDetector(
      onTap: () => w.onOpenAstrologer(a),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: B.card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(color: B.yellow, shape: BoxShape.circle),
                    child: ClipOval(child: _photo(a, height: 56, width: 56)),
                  ),
                  // green dot online, amber busy, like the featured card's label
                  if (statusDot(st) != null)
                    Positioned(
                      right: 2,
                      bottom: 2,
                      child: Semantics(
                        label: st == 'busy' ? 'Busy' : 'Online',
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(color: statusDot(st), shape: BoxShape.circle, border: Border.all(color: B.surface, width: 2)),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(width: 6),
                // shrinks a little on narrow cards instead of overflowing
                Expanded(child: Align(alignment: Alignment.topRight, child: FittedBox(fit: BoxFit.scaleDown, child: _ratingExp(a, 16)))),
              ],
            ),
            const SizedBox(height: 8),
            // fixed line height: a long name is shrunk to fit, but the card height stays the same
            SizedBox(height: 18, child: Align(alignment: Alignment.centerLeft, child: _nameTick(a, 15))),
            const SizedBox(height: 2),
            _langRow(a),
            const SizedBox(height: 4),
            Text(
              _specialty(a),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: B.ink2),
            ),
            const SizedBox(height: 4),
            _rate(a.callRate, 16),
            // only used when the other card in the row is taller: keeps the Call buttons level
            const Spacer(),
            const SizedBox(height: 10),
            _callOrBusy(a, st),
          ],
        ),
      ),
    ));
  }

  /// Star rating (or "New") over an "N+ yrs" badge, right-aligned; [star] is the icon size.
  Widget _rating(Astrologer a, double star) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.star_rounded, size: star, color: B.yellow600),
        Text(a.rating > 0 ? a.rating.toStringAsFixed(1) : 'New',
            style: TextStyle(fontSize: star * 0.8, fontWeight: FontWeight.w700, color: B.ink)),
      ]);

  Widget _ratingExp(Astrologer a, double star) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      _rating(a, star),
      const SizedBox(height: 4),
      AmBadge('${a.experienceYears}+ yrs', tone: AmTone.warn),
    ],
  );

  /// One specialty on one line: "Tarot Reading & More" when there are several.
  String _specialty(Astrologer a) => a.skills.isEmpty ? '' : (a.skills.length > 1 ? '${a.skills.first} & More' : a.skills.first);

  /// Username (max 15 chars) on one line; shrinks a little on narrow phones instead of being cut.
  /// Name with the green verified tick right after it (the tick is about the astrologer, not the languages).
  Widget _nameTick(Astrologer a, double size) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Text(a.displayName, maxLines: 1,
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: B.ink, height: 1.15)),
      if (a.verificationStatus == VerificationStatus.verified) ...[
        const SizedBox(width: 4),
        Icon(Icons.verified_outlined, size: size, color: B.success),
      ],
    ]),
  );

  Widget _langRow(Astrologer a) => Row(
    children: [
      const Icon(Icons.translate, size: 14, color: B.mute),
      const SizedBox(width: 4),
      Expanded(
        child: Text(a.languages.take(2).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: B.mute)),
      ),
    ],
  );

  Widget _rate(double rate, double size) => RichText(
    text: TextSpan(
      style: TextStyle(color: B.ink, fontFamily: B.font, fontSize: size, fontWeight: FontWeight.w800),
      children: [
        TextSpan(text: '₹${rate.toStringAsFixed(rate % 1 == 0 ? 0 : 2)}'),
        TextSpan(text: '/min', style: TextStyle(fontSize: size * 0.62, fontWeight: FontWeight.w500)),
      ],
    ),
  );

  Widget _photo(Astrologer a, {required double height, double? width}) {
    final url = a.profileImage;
    final fallback = Container(
      height: height,
      width: width,
      color: B.yellow50,
      alignment: Alignment.center,
      child: Text(
        a.displayName.isNotEmpty ? a.displayName[0].toUpperCase() : '?',
        style: TextStyle(fontSize: height / 3, fontWeight: FontWeight.w800, color: B.warnInk),
      ),
    );
    if (url == null || url.isEmpty) return fallback;
    return netImage(
      url,
      height: height,
      width: width ?? double.infinity,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter, // faces are near the top
      errorBuilder: (_, _, _) => fallback,
    );
  }

  Widget _divider(String text) => Row(
    children: [
      const Expanded(child: Divider(color: B.line)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(text, style: const TextStyle(fontSize: 12.5, color: B.mute)),
      ),
      const Expanded(child: Divider(color: B.line)),
    ],
  );

  Widget _quickLinks(BuildContext context) {
    final links = <(String, String, VoidCallback)>[
      ('Numerology', 'abc-numerology', () => w.onTool('chaldean')), // ABC tile, Arvind ji 2026-12-26 (was "Chat now"; chat stays in the tab bar)
      ('Store', 'astromate-store', w.onStore), // one line, so all six cards stay the same height
      ('Kundli Milan', 'kundli-milan-rings', () => w.onTool('milan')),
      ('Gemstone', 'gemstone', w.onGemstones),
      ('Panchang', 'panchang-kalash', () => w.onTool('panchang')),
      ('Lo Shu Grid', 'lo-sho-grid', () => w.onTool('loshu')),
    ];
    return GridView.count(
      crossAxisCount: 3,
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
      childAspectRatio: 0.98 / _scale(context),
      children: [
        for (final (label, img, tap) in links)
          GestureDetector(
            onTap: tap,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: B.card(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: B.yellow50, borderRadius: BorderRadius.circular(10)),
                      child: DesignImage(img),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.2),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// "From ₹3/min": lowest non-zero rate among the listed astrologers (null when none).
  String? _fromRate(Iterable<double> rates) {
    final r = rates.where((x) => x > 0);
    if (r.isEmpty) return null;
    final m = r.reduce((a, b) => a < b ? a : b);
    return 'From ₹${m.toStringAsFixed(m % 1 == 0 ? 0 : 2)}/min';
  }

  /// "Starts @₹599": lowest price in a loaded service list (null while loading / empty).
  String? _startsAt(List<PujaService>? list) {
    final prices = (list ?? const <PujaService>[]).map((s) => s.price).where((p) => p > 0);
    return prices.isEmpty ? null : 'Starts @${rupees(prices.reduce((a, b) => a < b ? a : b))}';
  }

  Widget _promoPair(
    BuildContext context,
    (String, String?, String, String, VoidCallback) a,
    (String, String?, String, String, VoidCallback) b,
  ) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _promoCard(context, a.$1, a.$2, a.$3, a.$4, a.$5)),
        const SizedBox(width: 10),
        Expanded(child: _promoCard(context, b.$1, b.$2, b.$3, b.$4, b.$5)),
      ],
    ),
  );

  /// Spinner while a list loads; Retry once a load has failed.
  Widget _loadingGrid(String what) => w.loadFailed
      ? _failed(what)
      : const SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator(color: B.red)),
        );

  Widget _failed(String what) => AmEmpty(
    icon: Icons.cloud_off_outlined,
    title: "Couldn't load $what",
    text: 'Check your connection and try again.',
    action: AmButton('Retry', kind: AmButtonKind.outline, small: true, expand: false, onPressed: _refresh),
  );

  /// Price plans / Puja services / Ved mantra jaap: up to six "Just ₹X" tiles; hidden when the list is really empty.
  List<Widget> _serviceSection(
    BuildContext context,
    String title,
    List<PujaService>? list,
    String fallback,
    VoidCallback onSeeAll,
  ) {
    if (list != null && list.isEmpty) return const [];
    return [
      const SizedBox(height: 28),
      _sect(title, onSeeAll),
      const SizedBox(height: 10),
      if (list == null)
        _loadingGrid(title.toLowerCase())
      else
        AstroTileGrid(
          children: [
            for (final s in list.take(6))
              AstroTileCard(
                title: s.nameEn,
                bar: 'Just ${rupees(s.price)}',
                description: s.descriptionEn ?? s.descriptionHi,
                imageUrl: s.imageUrl,
                fallbackImage: fallback,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PujaDetailScreen(service: s))),
              ),
          ],
        ),
    ];
  }

  /// Blogs & articles: three latest posts (read time in the bar), See all opens the blog list.
  List<Widget> _blogSection(BuildContext context) {
    final list = w.blogs;
    if (list != null && list.isEmpty) return const [];
    return [
      const SizedBox(height: 28),
      _sect('Blogs & articles', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BlogListScreen()))),
      const SizedBox(height: 10),
      if (list == null)
        _loadingGrid('articles')
      else
        AstroTileGrid(
          children: [
            for (final p in list.take(3))
              AstroTileCard(
                title: p.titleEn,
                bar: readTime(p),
                description: p.summaryEn ?? p.summaryHi,
                imageUrl: p.imageUrl,
                fallbackImage: 'ved-mantra',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BlogPostScreen(post: p))),
              ),
          ],
        ),
    ];
  }

  Widget _promoCard(BuildContext context, String title, String? badge, String sub, String img, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: [title, ?badge, sub.replaceAll('\n', ' ')].join('. '),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          // min, not fixed: a wrapped title + badge can grow the card at large text sizes
          constraints: BoxConstraints(minHeight: 150 * _scale(context)),
          clipBehavior: Clip.antiAlias,
          decoration: B.card(),
          child: Stack(
            children: [
              Positioned(
                right: 4,
                bottom: -24,
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: const BoxDecoration(color: B.yellow50, shape: BoxShape.circle),
                ),
              ),
              Positioned(right: 2, bottom: 0, child: DesignImage(img, height: 84, width: 84)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Wrap, not Row: a long real-price badge moves under the title instead of squeezing it
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
                        if (badge != null) AmBadge(badge, tone: AmTone.danger),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(sub, style: const TextStyle(fontSize: 11, color: B.mute, height: 1.3)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _productGrid(BuildContext context) {
    final list = w.products!.take(6).toList();
    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: list.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 16,
        mainAxisExtent: 206 * _scale(context),
      ),
      itemBuilder: (_, i) {
        final p = list[i];
        final img = p.fixedImageUrl;
        return GestureDetector(
          onTap: () => w.onProduct(p),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 4 / 5,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    color: img == null ? B.fill : B.surface, // white behind the photo, so no grey bars
                    child: img == null
                        ? const Icon(Icons.shopping_bag_outlined, color: B.mute)
                        : netImage(
                            img,
                            fit: BoxFit.contain, // whole product photo, never cropped
                            errorBuilder: (_, _, _) => const Icon(Icons.image_not_supported_outlined, color: B.mute),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              Text(rupees(p.price), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            ],
          ),
        );
      },
    );
  }

  Widget _helpCard() {
    final items = <(String, IconData, VoidCallback)>[
      ('Support', Icons.chat_bubble_outline, w.onSupport),
      ('Profile', Icons.person_outline, w.onProfile),
      ('Wallet', Icons.account_balance_wallet_outlined, w.onWallet),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: B.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Help and support', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (label, icon, tap) in items)
                Expanded(
                  child: GestureDetector(
                    onTap: tap,
                    child: Column(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: const BoxDecoration(color: B.yellow50, shape: BoxShape.circle),
                          child: Icon(icon, color: B.red),
                        ),
                        const SizedBox(height: 6),
                        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
