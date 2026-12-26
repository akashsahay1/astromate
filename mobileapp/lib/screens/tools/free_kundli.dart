import 'dart:math' as math;

import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../../common/design/am_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/design/brand.dart';
import '../../services/astro/vedic_api.dart';
import '../../widgets/home/tool_kit.dart';

/// Birth details form; "Make my kundli" asks our server and opens the result (chart, planets, dasha).
class FreeKundliScreen extends StatefulWidget {
  const FreeKundliScreen({super.key});

  @override
  State<FreeKundliScreen> createState() => _FreeKundliScreenState();
}

class _FreeKundliScreenState extends State<FreeKundliScreen> {
  final _d = BirthDetails.fromCurrentUser();
  bool _showErrors = false, _loading = false;

  @override
  void dispose() {
    _d.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_d.isValid) return setState(() => _showErrors = true);
    setState(() {
      _showErrors = false;
      _loading = true;
    });
    try {
      final at = _d.location;
      final k = await VedicApi.kundli(_d.dobStr, _d.tobStr, at);
      if (!mounted) return;
      final when = [DateFormat('d MMM yyyy').format(_d.dob!), if (_d.tob != null) _d.tob!.format(context)].join(' · ');
      final place = _d.place.text.trim().split(',').first;
      final r = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => KundliResultScreen(
            name: _d.name.text.trim(),
            subtitle: [when, if (at != null && place.isNotEmpty) place].join(' · '),
            data: k,
            notes: [
              if (_d.tob == null) 'Birth time not given, so 12:00 noon was used. The lagna and houses depend on the exact time.',
              if (at == null) 'Place not picked from the suggestions, so New Delhi was used for the lagna.',
            ],
          ),
        ),
      );
      if (r == 'consult' && mounted) Navigator.pop(context, 'consult');
    } catch (e) {
      if (mounted) showAmToast(context, e.toString().replaceFirst('Exception: ', ''), tone: AmTone.danger);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => ToolScaffold(
        title: 'Free kundli',
        dock: [AmButton('Make my kundli', loading: _loading, onPressed: _loading ? null : _submit)],
        children: [
          ToolCard(children: [
            Row(children: [
              const DesignImage('kundli-chart', width: 56, height: 56),
              const SizedBox(width: 12),
              const Expanded(child: Text('Your complete birth chart with planets, houses and dasha, free.', style: TextStyle(fontSize: 13.5, color: B.ink2))),
            ]),
          ]),
          BirthFields(d: _d, showErrors: _showErrors, onChanged: () => setState(() {})),
          if (_showErrors) const AmNote('Please fill in all fields marked *.', tone: AmTone.danger, icon: Icons.error_outline),
        ],
      );
}

class KundliResultScreen extends StatefulWidget {
  final String name, subtitle;
  final Map<String, dynamic> data;
  final List<String> notes;
  const KundliResultScreen({super.key, required this.name, required this.subtitle, required this.data, this.notes = const []});

  @override
  State<KundliResultScreen> createState() => _KundliResultScreenState();
}

class _KundliResultScreenState extends State<KundliResultScreen> {
  String _tab = 'Chart';

  List<Map<String, dynamic>> get _planets => (widget.data['planets'] as List).cast<Map<String, dynamic>>();
  Map<String, dynamic> _p(String n) => _planets.firstWhere((p) => p['name'] == n);

  static String _dms(num deg) {
    final d = deg.floor(), m = ((deg - d) * 60).floor();
    return '$d°${m.toString().padLeft(2, '0')}′';
  }

  Widget _chart() => Column(children: [
        AspectRatio(
          aspectRatio: 360 / 480,
          child: Semantics(
            label: 'North Indian birth chart',
            child: CustomPaint(painter: _NorthIndianChart(widget.data['lagnaSign'] as int, _planets)),
          ),
        ),
        const SizedBox(height: 6),
        Text.rich(
          const TextSpan(children: [
            TextSpan(text: '- ', style: TextStyle(color: Color(0xFFE00000), fontWeight: FontWeight.w700)),
            TextSpan(text: 'retrograde planet. Numbers are the signs; beside each planet: degree, nakshatra and pada.'),
          ]),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11.5, color: B.mute),
        ),
      ]);

  Widget _planetsTable() => ToolCard(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        children: [
          const _TRow(['Planet', 'Sign', 'Nakshatra', 'H'], header: true),
          for (final p in _planets)
            _TRow([p['name'] as String, '${p['rashi']}\n${_dms(p['deg'] as num)}', '${p['nakshatra']} ${p['pada']}', '${p['house']}']),
        ],
      );

  Widget _dasha() {
    final rows = (widget.data['dasha'] as List).cast<Map<String, dynamic>>();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final now = rows.where((r) => (r['from'] as String).compareTo(today) <= 0 && (r['to'] as String).compareTo(today) > 0).firstOrNull;
    String d(String s) => DateFormat('d MMM yyyy').format(DateTime.parse(s));
    final i = now == null ? -1 : rows.indexOf(now);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (now != null)
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: B.yellow, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Running now', style: TextStyle(fontSize: 12, color: B.ink.withValues(alpha: 0.75))),
            Text('${now['lord']} mahadasha', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink)),
            Text('${d(now['from'])} – ${d(now['to'])}${i + 1 < rows.length ? ' · next: ${rows[i + 1]['lord']}' : ''}',
                style: const TextStyle(fontSize: 13, color: B.ink)),
          ]),
        ),
      const SizedBox(height: 12),
      ToolCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Expanded(
                child: Text(r['lord'] as String,
                    style: TextStyle(fontSize: 14, fontWeight: r == now ? FontWeight.w700 : FontWeight.w500, color: r == now ? B.red : B.ink)),
              ),
              Text('${(r['from'] as String).substring(0, 4)} – ${(r['to'] as String).substring(0, 4)}',
                  style: TextStyle(fontSize: 13, fontWeight: r == now ? FontWeight.w700 : FontWeight.w400, color: r == now ? B.red : B.mute)),
            ]),
          ),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final lagna = _p('Lagna'), moon = _p('Moon');
    final mangal = widget.data['mangalDosha'] as Map<String, dynamic>;
    final initials = widget.name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    return ToolScaffold(
      title: 'Free kundli',
      dock: [
        AmButton('Talk to an astrologer', kind: AmButtonKind.cta, icon: const Icon(Icons.chat_bubble_outline), onPressed: () => Navigator.pop(context, 'consult')),
      ],
      children: [
        Row(children: [
          CircleAvatar(radius: 20, backgroundColor: B.yellow100, child: Text(initials, style: const TextStyle(fontWeight: FontWeight.w700, color: B.warnInk))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: B.ink)),
              Text(widget.subtitle, style: const TextStyle(fontSize: 12.5, color: B.mute)),
            ]),
          ),
        ]),
        AmSegmented<String>(options: const [('Chart', 'Chart'), ('Planets', 'Planets'), ('Dasha', 'Dasha')], value: _tab, onChanged: (t) => setState(() => _tab = t)),
        if (_tab == 'Chart') ...[
          _chart(),
          Wrap(spacing: 6, runSpacing: 6, children: [
            AmBadge('Lagna: ${lagna['rashi']}', tone: AmTone.warn),
            AmBadge('Moon: ${moon['rashi']}', tone: AmTone.warn),
            AmBadge('${moon['nakshatra']} ${moon['pada']}', tone: AmTone.warn),
          ]),
        ] else if (_tab == 'Planets') ...[
          _planetsTable(),
          ToolCard(children: [
            Row(children: [
              AmBadge(mangal['present'] == true ? 'Yes' : 'No', tone: mangal['present'] == true ? AmTone.danger : AmTone.success),
              const SizedBox(width: 10),
              Expanded(child: Text('Mangal dosha · Mars in house ${mangal['marsHouse']}', style: const TextStyle(fontSize: 13.5, color: B.ink))),
            ]),
          ]),
        ] else
          _dasha(),
        for (final n in widget.notes) AmNote(n, tone: AmTone.neutral, icon: Icons.info_outline),
      ],
    );
  }
}

class _TRow extends StatelessWidget {
  final List<String> cells;
  final bool header;
  const _TRow(this.cells, {this.header = false});

  @override
  Widget build(BuildContext context) {
    final style = header
        ? const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: B.mute)
        : const TextStyle(fontSize: 12.5, color: B.ink, height: 1.25);
    Widget c(int i, {int flex = 0, TextAlign align = TextAlign.left}) {
      final t = Text(cells[i], textAlign: align, style: i == 0 && !header ? style.copyWith(fontWeight: FontWeight.w700) : style);
      return flex == 0 ? SizedBox(width: i == 3 ? 24 : 70, child: t) : Expanded(flex: flex, child: t);
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: header ? null : const BoxDecoration(border: Border(top: BorderSide(color: B.line))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [c(0), c(1, flex: 5), c(2, flex: 6), c(3, align: TextAlign.right)]),
    );
  }
}

/// लग्न कुंडली the way pandits draw it (Arvind ji's sample, 2026-12-19, same as the website's LagnaChart.tsx phone layout):
/// Hindi planet name in its colour, degree, nakshatra and pada; a red minus marks a retrograde planet.
/// Houses are fixed (1 = top diamond, counting anticlockwise); the red numbers are the signs.
class _NorthIndianChart extends CustomPainter {
  final int lagnaSign;
  final List<Map<String, dynamic>> planets;
  _NorthIndianChart(this.lagnaSign, this.planets);

  static const _w = 360.0, _h = 480.0, _entryW = 50.0, _entryH = 37.0;
  // name -> (Hindi, colour)
  static const _names = {
    'Lagna': ('लग्न', Color(0xFFB3131B)), 'Sun': ('सूर्य', Color(0xFFC77700)), 'Moon': ('चंद्र', Color(0xFF1769C2)),
    'Mars': ('मंगल', Color(0xFFB3131B)), 'Mercury': ('बुध', Color(0xFF2E7D32)), 'Jupiter': ('गुरु', Color(0xFF9A7400)),
    'Venus': ('शुक्र', Color(0xFFC2187A)), 'Saturn': ('शनि', Color(0xFF1F2A8C)), 'Rahu': ('राहु', Color(0xFF6A1B9A)), 'Ketu': ('केतु', Color(0xFF7B4A1E)),
  };
  // In the server's order (admin/src/lib/vedic.ts NAKSHATRA)
  static const _starEn = ['Ashwini', 'Bharani', 'Krittika', 'Rohini', 'Mrigashira', 'Ardra', 'Punarvasu', 'Pushya', 'Ashlesha', 'Magha',
    'Purva Phalguni', 'Uttara Phalguni', 'Hasta', 'Chitra', 'Swati', 'Vishakha', 'Anuradha', 'Jyeshtha', 'Mula', 'Purva Ashadha',
    'Uttara Ashadha', 'Shravana', 'Dhanishta', 'Shatabhisha', 'Purva Bhadrapada', 'Uttara Bhadrapada', 'Revati'];
  static const _starHi = ['अश्विनी', 'भरणी', 'कृत्तिका', 'रोहिणी', 'मृगशिरा', 'आर्द्रा', 'पुनर्वसु', 'पुष्य', 'आश्लेषा', 'मघा', 'पू०फा०', 'उ०फा०', 'हस्त', 'चित्रा',
    'स्वाति', 'विशाखा', 'अनुराधा', 'ज्येष्ठा', 'मूल', 'पू०षा०', 'उ०षा०', 'श्रवण', 'धनिष्ठा', 'शतभिषा', 'पू०भा०', 'उ०भा०', 'रेवती'];
  // Shape, then centre (diamonds) or the middle of the outer edge (triangles), in halves of the box
  static const _houses = [('diamond', 1.0, 0.5), ('top', 0.5, 0.0), ('left', 0.0, 0.5), ('diamond', 0.5, 1.0), ('left', 0.0, 1.5), ('bottom', 0.5, 2.0),
    ('diamond', 1.0, 1.5), ('bottom', 1.5, 2.0), ('right', 2.0, 1.5), ('diamond', 1.5, 1.0), ('right', 2.0, 0.5), ('top', 1.5, 0.0)];
  // Where each sign number goes: the corner of the house that points to the middle of the chart
  static const _num = [(1.0, 0.87), (0.5, 0.36), (0.385, 0.5), (0.87, 1.0), (0.385, 1.5), (0.5, 1.66), (1.0, 1.14), (1.5, 1.66), (1.615, 1.5), (1.13, 1.0), (1.615, 0.5), (1.5, 0.36)];

  static String _dms(num deg) => '${deg.floor().toString().padLeft(2, '0')}:${((deg % 1) * 60).floor().toString().padLeft(2, '0')}';

  /// Spots for n entries of w×h inside a house, shrinking until they fit (port of place() in website/src/lib/lagna.ts).
  static (double, List<Offset>) _place(String shape, int n, double hw, double hh) {
    for (var s = 1.0;; s -= 0.05) {
      final w = _entryW * s, h = _entryH * s, spots = <Offset>[];
      void row(double y, double width) {
        final c = math.max(0, math.min(n - spots.length, (width / w).floor()));
        for (var i = 0; i < c; i++) {
          spots.add(Offset((i - (c - 1) / 2) * w, y));
        }
      }
      if (shape == 'diamond') {
        for (var rows = 1; rows * h < hh * 0.72 && spots.length < n; rows++) {
          spots.clear();
          // a little away from the middle of the chart, where the sign number sits
          for (var r = 0; r < rows; r++) {
            final y = (r - (rows - 1) / 2) * h;
            row(y, hw * (1 - (y.abs() + h / 2) / (hh / 2)));
          }
        }
      } else if (shape == 'top' || shape == 'bottom') {
        for (var y = 4.0; y + h < hh * 0.31; y += h) {
          row((y + h / 2) * (shape == 'top' ? 1 : -1), hw * (1 - (y + h) / (hh / 2)));
        }
      } else {
        final deep = (hw / 2) * 0.66, rows = math.min(n, ((hh * (1 - (w + 5) / (hw / 2))) / h).floor());
        if (w + 5 < deep) {
          for (var r = 0; r < rows; r++) {
            spots.add(Offset((w / 2 + 5) * (shape == 'left' ? 1 : -1), (r - (rows - 1) / 2) * h));
          }
        }
      }
      if (spots.length >= n || s < 0.3) return (s, spots);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / _w, hw = _w / 2, hh = _h / 2;
    final rect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(10 * k));
    canvas.drawRRect(rect, Paint()..color = B.yellow50);
    final line = Paint()
      ..color = B.yellow600
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(rect.deflate(0.75), line..strokeWidth = 2);
    final sw = size.width, sh = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(sw, sh)
        ..moveTo(sw, 0)
        ..lineTo(0, sh)
        ..moveTo(sw / 2, 0)
        ..lineTo(sw, sh / 2)
        ..lineTo(sw / 2, sh)
        ..lineTo(0, sh / 2)
        ..close(),
      line..strokeWidth = 1.5,
    );

    // Text centred on x with its baseline at y (chart units), like SVG text-anchor="middle". Poppins like the rest of the app;
    // Hindi falls back to the phone's Devanagari font.
    void text(InlineSpan span, double x, double y) {
      final tp = TextPainter(text: TextSpan(style: const TextStyle(fontFamily: 'Poppins'), children: [span]), textDirection: TextDirection.ltr, textAlign: TextAlign.center)..layout();
      final base = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      tp.paint(canvas, Offset(x * k - tp.width / 2, y * k - base));
    }

    for (var i = 0; i < 12; i++) {
      final (shape, cx, cy) = _houses[i];
      final (nx, ny) = _num[i];
      final sign = TextSpan(text: '${(lagnaSign + i - 1) % 12 + 1}', style: TextStyle(fontFamily: 'Poppins', fontSize: 14 * k, color: B.red, fontWeight: FontWeight.w600));
      final tp = TextPainter(text: sign, textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(nx * hw * k - tp.width / 2, ny * hh * k - tp.height / 2));

      final here = planets.where((p) => p['house'] == i + 1).toList();
      final (s, spots) = _place(shape, here.length, hw, hh);
      for (var j = 0; j < here.length && j < spots.length; j++) {
        final p = here[j], x = cx * hw + spots[j].dx, y = cy * hh + spots[j].dy;
        final (hi, colour) = _names[p['name']] ?? ('${p['name']}', B.ink);
        final star = _starEn.indexOf('${p['nakshatra']}');
        text(TextSpan(children: [
          if (p['retro'] == true) const TextSpan(text: '-', style: TextStyle(color: Color(0xFFE00000))),
          TextSpan(text: hi),
        ], style: TextStyle(fontSize: 13 * s * k, fontWeight: FontWeight.w600, color: colour)), x, y - 6.5 * s); // room under the name for Hindi vowel marks
        text(TextSpan(text: _dms(p['deg'] as num), style: TextStyle(fontSize: 8.5 * s * k, color: B.ink)), x, y + 5 * s);
        text(TextSpan(text: '${star < 0 ? p['nakshatra'] : _starHi[star]} ${p['pada']}', style: TextStyle(fontSize: 8.5 * s * k, color: const Color(0xFF1F2A8C))), x, y + 14.5 * s);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NorthIndianChart old) => old.lagnaSign != lagnaSign || old.planets != planets;
}
