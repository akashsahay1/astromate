import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/service_locator.dart';

/// Horoscope (approved design): warm white, red zodiac glyphs, the selected sign on yellow; sign detail.
/// Content is the same per-sign data the website shows (GET /site/horoscopes), not generated text.
class HoroscopeScreen extends StatefulWidget {
  const HoroscopeScreen({super.key});
  @override
  State<HoroscopeScreen> createState() => _HoroscopeScreenState();
}

class _HoroscopeScreenState extends State<HoroscopeScreen> {
  List<Map<String, dynamic>> _signs = [];
  Map<String, dynamic>? _sign;
  Object? _lastId; // last opened sign, shown on yellow
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // shared Dio: base URL and timeouts; a 4xx/5xx throws instead of looking like an empty list
      final body = (await getIt<Dio>().get('/site/horoscopes')).data;
      final rows = (body is List ? body : (body['data'] as List? ?? [])).cast<Map<String, dynamic>>()
        ..sort((a, b) => (int.tryParse('${a['sort_order']}') ?? 0).compareTo(int.tryParse('${b['sort_order']}') ?? 0));
      if (mounted) setState(() => _signs = rows.where((s) => s['is_active'] != false).toList());
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load horoscopes. Pull to retry.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _t(Map<String, dynamic> s, String k) => (s['${k}_en'] ?? s[k] ?? '').toString();

  /// "Aries · मेष": English name, plus the local one only when it differs.
  String _names(Map<String, dynamic> s) {
    final en = _t(s, 'name'), local = '${s['name'] ?? ''}';
    return local.isEmpty || local == en ? en : '$en · $local';
  }
  List<String> _list(Map<String, dynamic> s, String k) => ((s['${k}_en'] ?? s[k]) as List? ?? []).map((e) => '$e').toList();

  @override
  Widget build(BuildContext context) {
    final sign = _sign;
    return PopScope(
      canPop: sign == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _sign = null);
      },
      child: Scaffold(
        backgroundColor: B.bg,
        appBar: toolAppBar(
          Text(sign == null ? 'Horoscope' : _t(sign, 'name')),
          leading: IconButton(tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => sign != null ? setState(() => _sign = null) : Navigator.pop(context),
          ),
        ),
        // full-screen spinner only on the first load; a pull-to-refresh keeps the list
        body: _loading && _signs.isEmpty
            ? const Center(child: CircularProgressIndicator(color: B.red))
            : RefreshIndicator(
                color: B.red,
                onRefresh: _load,
                child: sign == null ? _grid() : _detail(sign),
              ),
        bottomNavigationBar: sign == null
            ? null
            : AmDock(children: [
                // Pops 'consult' → Home opens the Chat tab (same as Free Kundli)
                AmButton('Ask an astrologer', kind: AmButtonKind.cta, icon: const Icon(Icons.chat_bubble_outline), onPressed: () => Navigator.pop(context, 'consult')),
              ]),
      ),
    );
  }

  Widget _grid() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        const Text('Choose your sign', style: TextStyle(color: B.mute, fontSize: 13)),
        const SizedBox(height: 10),
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: AmNote(_error!, tone: AmTone.danger)),
        if (_signs.isEmpty && _error == null)
          AmEmpty(
            icon: Icons.auto_awesome,
            title: 'No horoscopes yet',
            text: 'Please check back later.',
            action: AmButton('Refresh', kind: AmButtonKind.outline, expand: false, onPressed: _load),
          ),
        GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _signs.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 104 * MediaQuery.textScalerOf(context).scale(100) / 100,
          ),
          itemBuilder: (_, i) {
            final s = _signs[i];
            final on = s['id'] != null && s['id'] == _lastId;
            return Semantics(
              button: true,
              selected: on,
              label: _t(s, 'name'),
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => setState(() {
                  _sign = s;
                  _lastId = s['id'];
                }),
                child: Container(
                  decoration: on ? B.card().copyWith(color: B.yellow) : B.card(),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('${s['symbol'] ?? ''}︎', style: const TextStyle(fontSize: 30, color: B.red, height: 1.1)),
                    const SizedBox(height: 4),
                    Text(_t(s, 'name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: B.ink, fontSize: 13, fontWeight: FontWeight.w600)),
                    if ('${s['name'] ?? ''}' != _t(s, 'name'))
                      Text('${s['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: on ? B.ink2 : B.mute, fontSize: 11)),
                  ]),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _detail(Map<String, dynamic> s) {
    Widget section(String title, String body) => body.trim().isEmpty
        ? const SizedBox.shrink()
        : Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(14),
            decoration: B.card(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ToolOver(title),
              const SizedBox(height: 6),
              Text(body, style: const TextStyle(color: B.ink, fontSize: 14, height: 1.5)),
            ]),
          );
    Widget stat(String label, String value, {Color color = B.ink}) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: B.card(),
            child: Column(children: [
              Text(label, style: const TextStyle(fontSize: 11.5, color: B.mute)),
              Text(value.isEmpty ? '–' : value,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
            ]),
          ),
        );
    final positives = _list(s, 'positive'), negatives = _list(s, 'negative');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: B.card(),
          child: Row(children: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: B.yellow, shape: BoxShape.circle),
              child: Text('${s['symbol'] ?? ''}︎', style: const TextStyle(fontSize: 34, color: B.red)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_names(s), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: B.ink)),
                Text(_t(s, 'date_range'), style: const TextStyle(fontSize: 13, color: B.mute)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          stat('Element', _t(s, 'element')),
          const SizedBox(width: 8),
          stat('Planet', _t(s, 'planet'), color: B.red),
        ]),
        section('Overview', _t(s, 'summary')),
        section('About', _t(s, 'about')),
        if (positives.isNotEmpty) section('Strengths', positives.map((e) => '• $e').join('\n')),
        if (negatives.isNotEmpty) section('Watch out for', negatives.map((e) => '• $e').join('\n')),
        section('Love & friends', _t(s, 'love')),
        section('Compatible signs', _t(s, 'compatible')),
        section('Career', _t(s, 'career')),
        section('Health', _t(s, 'health')),
      ],
    );
  }
}
