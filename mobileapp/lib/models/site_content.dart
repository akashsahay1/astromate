import '../config/config.dart';

String? _str(dynamic v) =>
    (v == null || '$v'.trim().isEmpty) ? null : '$v'.trim();

/// Blog post (public GET /site/blog_posts). Hindi fields are the originals, *_en the translations.
class BlogPost {
  final String id, titleEn, titleHi;
  final String? summaryEn, summaryHi, bodyEn, bodyHi, tagEn, authorEn, imageUrl;
  final int? readMinutes;
  final DateTime? createdAt;

  const BlogPost({
    required this.id,
    required this.titleEn,
    required this.titleHi,
    this.summaryEn,
    this.summaryHi,
    this.bodyEn,
    this.bodyHi,
    this.tagEn,
    this.authorEn,
    this.imageUrl,
    this.readMinutes,
    this.createdAt,
  });

  factory BlogPost.fromJson(Map<String, dynamic> j) {
    var img = _str(j['image_url']);
    if (img != null && !img.startsWith('http')) {
      img = '${Config.socketUrlSync}${img.startsWith('/') ? '' : '/'}$img';
    }
    return BlogPost(
      id: '${j['id']}',
      titleEn: _str(j['title_en']) ?? _str(j['title']) ?? 'Article',
      titleHi: _str(j['title']) ?? '',
      summaryEn: _str(j['summary_en']),
      summaryHi: _str(j['summary']),
      bodyEn: _str(j['body_en']),
      bodyHi: _str(j['body']),
      tagEn: _str(j['tag_en']) ?? _str(j['tag']),
      authorEn: _str(j['author_en']) ?? _str(j['author']),
      imageUrl: img,
      readMinutes: int.tryParse(
        '${j['read_time'] ?? ''}'.replaceAll(RegExp(r'\D'), ''),
      ),
      createdAt: DateTime.tryParse('${j['created_at']}')?.toLocal(),
    );
  }
}

/// "About `topic`" guide (public GET /site/astrology_articles): intro, three titled sections and a closing note.
class AstroArticle {
  final String id, title;
  final String? short,
      heroSub,
      intro,
      sectionA,
      sectionB,
      sectionC,
      ctaTitle,
      ctaSub;
  final List<({String title, String desc})> cards, spreads;
  final List<String> reveals;

  const AstroArticle({
    required this.id,
    required this.title,
    this.short,
    this.heroSub,
    this.intro,
    this.sectionA,
    this.sectionB,
    this.sectionC,
    this.ctaTitle,
    this.ctaSub,
    this.cards = const [],
    this.spreads = const [],
    this.reveals = const [],
  });

  static List<({String title, String desc})> _pairs(dynamic v) => [
    if (v is List)
      for (final x in v)
        if (x is Map && _str(x['title']) != null)
          (title: _str(x['title'])!, desc: _str(x['desc']) ?? ''),
  ];

  factory AstroArticle.fromJson(Map<String, dynamic> j) => AstroArticle(
    id: '${j['id']}',
    // stored as "Kundali About" (website page names); the app shows the topic
    title: (_str(j['title']) ?? _str(j['slug']) ?? 'Astrology').replaceFirst(
      RegExp(r'\s+About$'),
      '',
    ),
    short: _str(j['short']),
    heroSub: _str(j['hero_sub']),
    intro: _str(j['intro']),
    sectionA: _str(j['section_a']),
    sectionB: _str(j['section_b']),
    sectionC: _str(j['section_c']),
    ctaTitle: _str(j['cta_title']),
    ctaSub: _str(j['cta_sub']),
    cards: _pairs(j['grid_cards']),
    spreads: _pairs(j['spreads']),
    reveals: [
      if (j['reveals'] is List)
        for (final r in j['reveals'] as List) ?_str(r),
    ],
  );
}
