import 'package:flutter/material.dart';
import '../../common/design/astro_design.dart';
import '../../models/astrologer.dart';
import '../../models/booking.dart';
import '../../models/product.dart';
import '../../models/site_content.dart';
import '../bookings/puja_services.dart' show PujaDetailScreen, rupees;
import 'articles.dart';

/// Customer home in the client design (Lovable reference `routes/index.tsx`).
/// Pure view: all data and actions come from HomeScreen, which keeps the calling/chat/wallet logic.
class CustomerHomeView extends StatelessWidget {
  final String userName;
  final double walletBalance;
  final List<Astrologer> astrologers;
  final List<Product> products;

  /// Site content sections; null while loading, empty (also on error) hides the section.
  final List<PujaService>? plans, pujas, mantras;
  final List<BlogPost>? blogs;
  final bool loadingAstrologers;
  final int cartCount;
  final Future<void> Function() onRefresh;
  final void Function(Astrologer) onCall;
  final void Function(Astrologer) onOpenAstrologer;
  final VoidCallback onCallList,
      onChatList,
      onWallet,
      onStore,
      onCart,
      onProfile,
      onSupport,
      onHoroscope;
  final void Function(Product) onProduct;
  final void Function(String type)
  onPuja; // 'puja' | 'mantra' | 'consultation' (price plans)
  final void Function(String tool)
  onTool; // 'kundli' | 'milan' | 'panchang' | 'loshu' | 'lucky' | 'mobile'

  const CustomerHomeView({
    super.key,
    required this.userName,
    required this.walletBalance,
    required this.astrologers,
    required this.products,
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
    required this.onCart,
    required this.onProfile,
    required this.onSupport,
    required this.onHoroscope,
    required this.onProduct,
    required this.onTool,
    required this.onPuja,
  });

  /// Fixed-height cards grow with the phone's text size (capped at 1.3 in main.dart).
  double _scale(BuildContext c) => MediaQuery.textScalerOf(c).scale(100) / 100;

  String get _greeting {
    final h = DateTime.now().hour;
    return h < 12
        ? 'good morning'
        : (h < 17 ? 'good afternoon' : 'good evening');
  }

  @override
  Widget build(BuildContext context) {
    final featured = astrologers.isNotEmpty ? astrologers.first : null;
    return ColoredBox(
      color: AD.white,
      child: RefreshIndicator(
        onRefresh: onRefresh,
        color: AD.offer,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _header(context),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _servicesGrid(featured),
                  const SizedBox(height: 36),
                  AstroSectionHeader(
                    'Our Astrologist',
                    onSeeAll: onCallList,
                    seeAllText: 'See All',
                  ),
                  const SizedBox(height: 12),
                  _astrologerGrid(context),
                  const SizedBox(height: 28),
                  _divider('more from Astromate'),
                  const SizedBox(height: 20),
                  _quickLinks(context),
                  const SizedBox(height: 36),
                  // Design badges were "Save 50% Off" / "Upto 70% Off"; we show the real lowest per-minute rate instead
                  _promoPair(
                    context,
                    (
                      'Chat',
                      _fromRate(astrologers.map((a) => a.chatRate)),
                      'With Astrology\nExperts',
                      'chat-expert',
                      onChatList,
                    ),
                    (
                      'Call',
                      _fromRate(astrologers.map((a) => a.callRate)),
                      'To Get Personal\nGuidance',
                      'call-expert',
                      onCallList,
                    ),
                  ),
                  ..._serviceSection(
                    context,
                    'मूल्य योजना',
                    plans,
                    'price-plan',
                    () => onPuja('consultation'),
                  ),
                  const SizedBox(height: 36),
                  _promoPair(
                    context,
                    (
                      'Astro Insights',
                      null,
                      'Astrology Readings\nFor You',
                      'ved-mantra',
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AstroInsightsScreen(),
                        ),
                      ),
                    ),
                    (
                      'Pooja',
                      _startsAt(pujas),
                      'Personalised Pooja\nServices',
                      'pooja',
                      () => onPuja('puja'),
                    ),
                  ),
                  ..._serviceSection(
                    context,
                    'पूजा सेवाएं',
                    pujas,
                    'pooja',
                    () => onPuja('puja'),
                  ),
                  const SizedBox(height: 36),
                  // Design badges "Save 50% Off" / "Upto 70% Off" replaced by the real starting prices
                  _promoPair(
                    context,
                    (
                      'Ved Mantra Jaap',
                      _startsAt(mantras),
                      'By Verified\nVedic Pandits',
                      'ved-mantra-jaap',
                      () => onPuja('mantra'),
                    ),
                    (
                      'Price Plan',
                      _startsAt(plans),
                      'To Get Personal\nGuidance',
                      'price-plan',
                      () => onPuja('consultation'),
                    ),
                  ),
                  ..._serviceSection(
                    context,
                    'वेद मंत्र जाप',
                    mantras,
                    'ved-mantra-jaap',
                    () => onPuja('mantra'),
                  ),
                  if (products.isNotEmpty) ...[
                    const SizedBox(height: 36),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Suggested For You',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: AD.ink,
                            ),
                          ),
                        ),
                        _arrowPill(onStore),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _productGrid(context),
                  ],
                  ..._blogSection(context),
                  const SizedBox(height: 36),
                  _helpCard(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Red header: greeting + logo pill + wallet banner (design's cashback slot, real balance instead of a fake offer)
  Widget _header(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AD.offerGradient),
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 16,
        20,
        18,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _greeting,
                      style: const TextStyle(
                        color: AD.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'hello, ${userName.split(' ').first}',
                      style: const TextStyle(
                        color: AD.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: onCart,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Icons.shopping_bag_outlined, color: AD.white),
                    ),
                    if (cartCount > 0)
                      Positioned(
                        right: 0,
                        top: 0,
                        child: CircleAvatar(
                          radius: 8,
                          backgroundColor: AD.gold,
                          child: Text(
                            '$cartCount',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AD.astro,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                decoration: BoxDecoration(
                  color: AD.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/logo_mark.png',
                      width: 22,
                      height: 22,
                    ),
                    const SizedBox(width: 6),
                    Image.asset('assets/images/logo_wordmark.png', height: 14),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: onWallet,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AD.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'wallet',
                    style: TextStyle(
                      color: AD.offer,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '₹${walletBalance.toStringAsFixed(walletBalance % 1 == 0 ? 0 : 2)}',
                      style: const TextStyle(
                        color: AD.white,
                        fontSize: 56,
                        fontWeight: FontWeight.w900,
                        height: 1,
                        letterSpacing: -1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AD.gold,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'add money',
                    style: TextStyle(
                      color: AD.astro,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _servicesGrid(Astrologer? featured) {
    final luckyMobile = _serviceTile(
      'Lucky Mobile\nNumber',
      'explore more',
      'lucky-number-phone',
      () => onTool('mobile'),
    );
    final horoscope = _serviceTile(
      'Horoscope',
      'explore more',
      'horoscope-wheel',
      onHoroscope,
    );
    final addMoney = _serviceTile(
      'Add Money\nWallet',
      'add money instantly',
      'add-money-rupee',
      onWallet,
    );
    // IntrinsicHeight + stretch: the left card matches the right column's height (bottoms aligned)
    final top = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: featured != null ? _featuredCard(featured) : _kundliCard(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              children: [
                if (featured != null) ...[
                  _kundliCard(),
                  const SizedBox(height: 12),
                  Expanded(child: luckyMobile),
                ] else ...[
                  luckyMobile,
                  const SizedBox(height: 12),
                  horoscope,
                ],
              ],
            ),
          ),
        ],
      ),
    );
    // Design grid: featured spans two rows beside Kundli + Lucky Mobile Number; Horoscope | Add Money below
    return Column(
      children: [
        top,
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (featured != null) ...[
                Expanded(child: horoscope),
                const SizedBox(width: 12),
              ],
              Expanded(child: addMoney),
            ],
          ),
        ),
      ],
    );
  }

  Widget _featuredCard(Astrologer a) {
    // Whole card opens the profile; the Call button handles its own tap
    return GestureDetector(
      onTap: () => onOpenAstrologer(a),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: AD.card(borderColor: AD.brandSoft),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onTap: () => onOpenAstrologer(a),
              child: _photo(a, height: 210),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.verified_outlined,
                          size: 15,
                          color: AD.primary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            a.languages.take(2).join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AD.mutedFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      a.skills.take(2).join(' & '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    _rate(a.callRate, 22),
                    const Spacer(),
                    const SizedBox(height: 12),
                    AstroButton(
                      'Call',
                      icon: Icons.call_outlined,
                      onPressed: () => onCall(a),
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

  Widget _kundliCard() {
    return Container(
      height: 210,
      padding: const EdgeInsets.all(12),
      decoration: AD.card(),
      child: Column(
        children: [
          const Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: DesignImage('kundli-chart'),
            ),
          ),
          AstroButton(
            'free kundli',
            height: 44,
            color: AD.primary,
            onPressed: () => onTool('kundli'),
          ),
        ],
      ),
    );
  }

  Widget _serviceTile(
    String title,
    String sub,
    String img,
    VoidCallback onTap,
  ) {
    return Semantics(
      button: true,
      label: '${title.replaceAll('\n', ' ')}, $sub',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 94),
          padding: const EdgeInsets.all(14),
          decoration: AD.card(),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      sub,
                      style: const TextStyle(fontSize: 13, color: AD.ink),
                    ),
                  ],
                ),
              ),
              DesignImage(img, width: 46, height: 46),
            ],
          ),
        ),
      ),
    );
  }

  Widget _astrologerGrid(BuildContext context) {
    if (loadingAstrologers) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(color: AD.astro)),
      );
    }
    final list = astrologers.length > 1
        ? astrologers.skip(1).take(4).toList()
        : astrologers;
    if (list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'No astrologers online right now',
          style: TextStyle(color: AD.mutedFg),
        ),
      );
    }
    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: list.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: 268 * _scale(context),
      ),
      itemBuilder: (_, i) => _astrologerCard(list[i]),
    );
  }

  Widget _astrologerCard(Astrologer a) {
    return GestureDetector(
      onTap: () => onOpenAstrologer(a),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: AD.card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipOval(child: _photo(a, height: 64, width: 64)),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 17,
                          color: AD.gold,
                        ),
                        Text(
                          a.rating > 0 ? a.rating.toStringAsFixed(1) : 'New',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AD.astro,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'EXP ${a.experienceYears}+ Yrs',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AD.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              a.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AD.astro,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                const Icon(Icons.translate, size: 13, color: AD.mutedFg),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    a.languages.take(2).join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AD.mutedFg),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              a.skills.take(2).join(', '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            ),
            const Spacer(),
            _rate(a.callRate, 19),
            const SizedBox(height: 10),
            AstroButton(
              'Call',
              icon: Icons.call_outlined,
              height: 40,
              radius: 10,
              onPressed: () => onCall(a),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rate(double rate, double size) => RichText(
    text: TextSpan(
      style: TextStyle(
        color: AD.ink,
        fontFamily: 'NunitoSans',
        fontSize: size,
        fontWeight: FontWeight.w800,
      ),
      children: [
        TextSpan(text: '₹${rate.toStringAsFixed(rate % 1 == 0 ? 0 : 2)}'),
        TextSpan(
          text: '/min',
          style: TextStyle(fontSize: size * 0.6, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );

  Widget _photo(Astrologer a, {required double height, double? width}) {
    final url = a.profileImage;
    final fallback = Container(
      height: height,
      width: width,
      color: AD.muted,
      alignment: Alignment.center,
      child: Text(
        a.displayName.isNotEmpty ? a.displayName[0] : '?',
        style: TextStyle(
          fontSize: height / 3,
          fontWeight: FontWeight.w800,
          color: AD.astro,
        ),
      ),
    );
    if (url == null || url.isEmpty) return fallback;
    return Image.network(
      url,
      height: height,
      width: width ?? double.infinity,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      errorBuilder: (_, _, _) => fallback,
    );
  }

  Widget _divider(String text) => Row(
    children: [
      const Expanded(child: Divider(color: AD.border)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          text,
          style: const TextStyle(fontSize: 14, color: AD.mutedFg),
        ),
      ),
      const Expanded(child: Divider(color: AD.border)),
    ],
  );

  Widget _quickLinks(BuildContext context) {
    final links = <(String, String, VoidCallback)>[
      (
        'Chat now',
        'free-chat',
        onChatList,
      ), // design said "Free chat"; chats are paid, so no free claim
      ('Astromate Store', 'astromate-store', onStore),
      ('Kundli Milan', 'kundli-milan-rings', () => onTool('milan')),
      (
        'Lucky Number',
        'lucky-number-phone',
        () => onTool('lucky'),
      ), // was Gemstone (same as Store)
      ('Panchang', 'panchang-kalash', () => onTool('panchang')),
      ('Lo Sho Grid Calculator', 'lo-sho-grid', () => onTool('loshu')),
    ];
    return GridView.count(
      crossAxisCount: 3,
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 0.98 / _scale(context),
      children: [
        for (final (label, img, tap) in links)
          GestureDetector(
            onTap: tap,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: AD.card(radius: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: DesignImage(img)),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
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
    final prices = (list ?? const <PujaService>[])
        .map((s) => s.price)
        .where((p) => p > 0);
    return prices.isEmpty
        ? null
        : 'Starts @${rupees(prices.reduce((a, b) => a < b ? a : b))}';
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
        const SizedBox(width: 12),
        Expanded(child: _promoCard(context, b.$1, b.$2, b.$3, b.$4, b.$5)),
      ],
    ),
  );

  Widget _loadingGrid() => const SizedBox(
    height: 120,
    child: Center(child: CircularProgressIndicator(color: AD.astro)),
  );

  /// मूल्य योजना / पूजा सेवाएं / वेद मंत्र जाप: up to six "Just ₹X" tiles; hidden when the list is empty.
  List<Widget> _serviceSection(
    BuildContext context,
    String title,
    List<PujaService>? list,
    String fallback,
    VoidCallback onSeeAll,
  ) {
    if (list != null && list.isEmpty) return const [];
    return [
      const SizedBox(height: 36),
      AstroSectionHeader(title, chip: true, onSeeAll: onSeeAll),
      const SizedBox(height: 16),
      if (list == null)
        _loadingGrid()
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
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PujaDetailScreen(service: s),
                  ),
                ),
              ),
          ],
        ),
    ];
  }

  /// ब्लॉग एवं लेख: three latest posts (read time in the bar), arrow opens the blog list.
  List<Widget> _blogSection(BuildContext context) {
    final list = blogs;
    if (list != null && list.isEmpty) return const [];
    return [
      const SizedBox(height: 36),
      AstroSectionHeader(
        'ब्लॉग एवं लेख',
        chip: true,
        onSeeAll: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BlogListScreen()),
        ),
      ),
      const SizedBox(height: 16),
      if (list == null)
        _loadingGrid()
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
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => BlogPostScreen(post: p)),
                ),
              ),
          ],
        ),
    ];
  }

  Widget _promoCard(
    BuildContext context,
    String title,
    String? badge,
    String sub,
    String img,
    VoidCallback onTap,
  ) {
    return Semantics(
      button: true,
      label: [title, ?badge, sub.replaceAll('\n', ' ')].join('. '),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          // min, not fixed: a wrapped title + badge can grow the card at large text sizes
          constraints: BoxConstraints(minHeight: 168 * _scale(context)),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AD.white,
            borderRadius: BorderRadius.circular(AD.radiusCard),
            boxShadow: AD.shadowCard,
          ),
          child: Stack(
            children: [
              Positioned(
                right: 8,
                bottom: -24,
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: const BoxDecoration(
                    color: AD.muted,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Positioned(
                right: 4,
                bottom: 0,
                child: DesignImage(img, height: 96, width: 96),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Wrap, not Row: a long real-price badge moves under the title instead of squeezing it
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AD.astro,
                          ),
                        ),
                        if (badge != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AD.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              badge,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AD.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      sub,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AD.mutedFg,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _arrowPill(VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 48,
      height: 32,
      decoration: BoxDecoration(
        color: AD.ink,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(
        Icons.arrow_forward,
        color: AD.white,
        size: 20,
        semanticLabel: 'See all',
      ),
    ),
  );

  Widget _productGrid(BuildContext context) {
    final list = products.take(6).toList();
    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: list.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 20,
        mainAxisExtent: 214 * _scale(context),
      ),
      itemBuilder: (_, i) {
        final p = list[i];
        final img = p.fixedImageUrl;
        return GestureDetector(
          onTap: () => onProduct(p),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 4 / 5,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    color: AD.muted,
                    child: img == null
                        ? const Icon(
                            Icons.shopping_bag_outlined,
                            color: AD.mutedFg,
                          )
                        : Image.network(
                            img,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.image_not_supported_outlined),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                p.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '₹${p.price.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _helpCard() {
    final items = <(String, IconData, VoidCallback)>[
      ('support', Icons.chat_bubble_outline, onSupport),
      ('update profile', Icons.person_outline, onProfile),
      ('wallet', Icons.account_balance_wallet_outlined, onWallet),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AD.white,
        borderRadius: BorderRadius.circular(AD.radiusCard),
        boxShadow: AD.shadowCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'help and support',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (label, icon, tap) in items)
                Expanded(
                  child: GestureDetector(
                    onTap: tap,
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            color: AD.muted,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, color: AD.astro),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 14,
                            decoration: TextDecoration.underline,
                          ),
                        ),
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
