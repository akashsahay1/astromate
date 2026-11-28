import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../models/site_content.dart';
import '../../services/api/bookings_api_service.dart';
import '../bookings/puja_services.dart' show BookingsMessage, BookingsTopBar;

/// Loading / error / empty / list states for a site-content list screen.
class _ContentList<T> extends StatefulWidget {
  final String title, emptyText;
  final Future<List<T>> Function() load;
  final Widget Function(BuildContext, T) item;
  const _ContentList({
    super.key,
    required this.title,
    required this.emptyText,
    required this.load,
    required this.item,
  });

  @override
  State<_ContentList<T>> createState() => _ContentListState<T>();
}

class _ContentListState<T> extends State<_ContentList<T>> {
  late Future<List<T>> _future = widget.load();

  Future<void> _refresh() async {
    setState(() => _future = widget.load());
    await _future.catchError((_) => <T>[]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AC.sheet,
    body: SafeArea(
      child: Column(
        children: [
          BookingsTopBar(widget.title),
          Expanded(
            child: RefreshIndicator(
              color: AD.offer,
              onRefresh: _refresh,
              child: FutureBuilder<List<T>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(
                      child: CircularProgressIndicator(color: AD.astro),
                    );
                  }
                  if (snap.hasError) {
                    return BookingsMessage(
                      icon: Icons.wifi_off,
                      text: snap.error.toString().replaceFirst(
                        'Exception: ',
                        '',
                      ),
                      action: 'Try again',
                      onAction: _refresh,
                    );
                  }
                  final list = snap.data!;
                  if (list.isEmpty) {
                    return BookingsMessage(
                      icon: Icons.menu_book_outlined,
                      text: widget.emptyText,
                      action: 'Refresh',
                      onAction: _refresh,
                    );
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (c, i) => widget.item(c, list[i]),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _rowCard({
  required String semantics,
  required VoidCallback onTap,
  required Widget leading,
  required List<Widget> text,
}) => Semantics(
  button: true,
  label: semantics,
  excludeSemantics: true,
  child: GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: AD.card(radius: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: text,
            ),
          ),
          const Icon(Icons.chevron_right, color: AD.mutedFg),
        ],
      ),
    ),
  ),
);

/// Network image with the design's placeholder art.
Widget _netImage(
  String? url, {
  double? width,
  double? height,
  String fallback = 'ved-mantra',
}) {
  final fb = DesignImage(
    fallback,
    width: width,
    height: height,
    fit: BoxFit.cover,
  );
  return url == null
      ? fb
      : Image.network(
          url,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fb,
        );
}

String readTime(BlogPost p) => p.readMinutes != null && p.readMinutes! > 0
    ? '${p.readMinutes} min read'
    : 'Read';

// ---------------- Blog (ब्लॉग एवं लेख) ----------------

class BlogListScreen extends StatelessWidget {
  const BlogListScreen({super.key});

  @override
  Widget build(BuildContext context) => _ContentList<BlogPost>(
    title: 'Blog & Articles',
    emptyText: 'No articles have been published yet.',
    load: BookingsApi.blogPosts,
    item: (c, p) => _rowCard(
      semantics: '${p.titleEn}, ${readTime(p)}',
      onTap: () => Navigator.push(
        c,
        MaterialPageRoute(builder: (_) => BlogPostScreen(post: p)),
      ),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: _netImage(p.imageUrl, width: 84, height: 84),
      ),
      text: [
        if (p.tagEn != null)
          Text(
            p.tagEn!.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AD.primary,
            ),
          ),
        Text(
          p.titleEn,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AD.ink,
          ),
        ),
        if (p.summaryEn != null) ...[
          const SizedBox(height: 2),
          Text(
            p.summaryEn!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, color: AD.mutedFg),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          readTime(p),
          style: const TextStyle(
            fontSize: 12,
            color: AD.mutedFg,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class BlogPostScreen extends StatelessWidget {
  final BlogPost post;
  const BlogPostScreen({super.key, required this.post});

  @override
  Widget build(BuildContext context) {
    final p = post;
    final meta = [
      p.authorEn,
      readTime(p),
      if (p.createdAt != null) DateFormat('d MMM y').format(p.createdAt!),
    ].whereType<String>().join(' · ');
    return Scaffold(
      backgroundColor: AD.white,
      body: SafeArea(
        child: Column(
          children: [
            const BookingsTopBar('Article'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AD.radiusCard),
                    child: _netImage(
                      p.imageUrl,
                      height: 200,
                      width: double.infinity,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (p.tagEn != null)
                    Text(
                      p.tagEn!.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AD.primary,
                      ),
                    ),
                  Text(
                    p.titleEn,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AD.astro,
                      height: 1.2,
                    ),
                  ),
                  if (p.titleHi.isNotEmpty && p.titleHi != p.titleEn)
                    Text(
                      p.titleHi,
                      style: const TextStyle(fontSize: 16, color: AD.mutedFg),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    meta,
                    style: const TextStyle(fontSize: 13, color: AD.mutedFg),
                  ),
                  if (p.summaryEn != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      p.summaryEn!,
                      style: const TextStyle(
                        fontSize: 16,
                        fontStyle: FontStyle.italic,
                        color: AD.ink,
                        height: 1.4,
                      ),
                    ),
                  ],
                  if (p.bodyEn != null) ...[
                    const SizedBox(height: 14),
                    _body(p.bodyEn!, AD.ink, 15.5),
                  ],
                  if (p.bodyHi != null) ...[
                    const SizedBox(height: 20),
                    const Divider(color: AD.border),
                    const SizedBox(height: 8),
                    const Text(
                      'हिंदी में',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AD.astro,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _body(p.bodyHi!, AD.mutedFg, 15),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(String text, Color color, double size) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final para
          in text
              .split(RegExp(r'\n\s*\n'))
              .map((x) => x.trim())
              .where((x) => x.isNotEmpty))
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            para,
            style: TextStyle(fontSize: size, height: 1.5, color: color),
          ),
        ),
    ],
  );
}

// ---------------- Astro Insights (astrology guides) ----------------

class AstroInsightsScreen extends StatelessWidget {
  const AstroInsightsScreen({super.key});

  @override
  Widget build(BuildContext context) => _ContentList<AstroArticle>(
    title: 'Astro Insights',
    emptyText: 'No astrology guides are available right now.',
    load: BookingsApi.articles,
    item: (c, a) => _rowCard(
      semantics: '${a.title}. ${a.short ?? ''}',
      onTap: () => Navigator.push(
        c,
        MaterialPageRoute(builder: (_) => AstroArticleScreen(article: a)),
      ),
      leading: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: AD.muted,
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: Text(
          a.title.isEmpty ? '?' : a.title[0],
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AD.astro,
          ),
        ),
      ),
      text: [
        Text(
          a.title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AD.ink,
          ),
        ),
        if (a.short != null) ...[
          const SizedBox(height: 2),
          Text(
            a.short!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              color: AD.mutedFg,
              height: 1.35,
            ),
          ),
        ],
      ],
    ),
  );
}

class AstroArticleScreen extends StatelessWidget {
  final AstroArticle article;
  const AstroArticleScreen({super.key, required this.article});

  @override
  Widget build(BuildContext context) {
    final a = article;
    return Scaffold(
      backgroundColor: AD.white,
      body: SafeArea(
        child: Column(
          children: [
            BookingsTopBar(a.title),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: AD.offerGradient,
                      borderRadius: BorderRadius.circular(AD.radiusCard),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.title,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AD.white,
                          ),
                        ),
                        if (a.heroSub ?? a.short case final sub?) ...[
                          const SizedBox(height: 6),
                          Text(
                            sub,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: AD.white.withValues(alpha: 0.9),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (a.intro != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      a.intro!,
                      style: const TextStyle(
                        fontSize: 15.5,
                        height: 1.5,
                        color: AD.ink,
                      ),
                    ),
                  ],
                  if (a.cards.isNotEmpty) ...[
                    _heading(a.sectionA),
                    for (final c in a.cards)
                      _tile(c.title, c.desc, Icons.auto_awesome),
                  ],
                  if (a.spreads.isNotEmpty) ...[
                    _heading(a.sectionB),
                    for (final s in a.spreads)
                      _tile(s.title, s.desc, Icons.check_circle_outline),
                  ],
                  if (a.reveals.isNotEmpty) ...[
                    _heading(a.sectionC),
                    for (final r in a.reveals)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 3),
                              child: Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: AD.gold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                r,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  height: 1.4,
                                  color: AD.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (a.ctaTitle != null) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AD.service,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.ctaTitle!,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AD.astro,
                            ),
                          ),
                          if (a.ctaSub != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              a.ctaSub!,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: AD.ink,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heading(String? text) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(
      text ?? '',
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: AD.astro,
      ),
    ),
  );

  Widget _tile(String title, String desc, IconData icon) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: AD.card(radius: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AD.primary, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AD.ink,
                ),
              ),
              if (desc.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: AD.mutedFg,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
