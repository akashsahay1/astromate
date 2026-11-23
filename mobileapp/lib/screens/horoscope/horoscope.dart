import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../common/design/astro_design.dart';
import '../../config/config.dart';

/// Horoscope in the client design (Lovable routes/horoscope.tsx): indigo screen, 12 zodiac tiles, sign detail.
/// Content is the same per-sign data the website shows (GET /site/horoscopes), not generated text.
class HoroscopeScreen extends StatefulWidget {
  const HoroscopeScreen({super.key});
  @override
  State<HoroscopeScreen> createState() => _HoroscopeScreenState();
}

class _HoroscopeScreenState extends State<HoroscopeScreen> {
  List<Map<String, dynamic>> _signs = [];
  Map<String, dynamic>? _sign;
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
      final r = await http.get(Uri.parse('${await Config.baseUrl}/site/horoscopes')).timeout(const Duration(seconds: 15));
      final body = json.decode(r.body);
      final rows = (body is List ? body : (body['data'] as List? ?? [])).cast<Map<String, dynamic>>()
        ..sort((a, b) => (int.tryParse('${a['sort_order']}') ?? 0).compareTo(int.tryParse('${b['sort_order']}') ?? 0));
      setState(() => _signs = rows.where((s) => s['is_active'] != false).toList());
    } catch (_) {
      setState(() => _error = 'Could not load horoscopes. Pull to retry.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _t(Map<String, dynamic> s, String k) => (s['${k}_en'] ?? s[k] ?? '').toString();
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
        backgroundColor: AD.astro,
        appBar: AppBar(
          backgroundColor: AD.astro,
          foregroundColor: AD.white,
          elevation: 0,
          centerTitle: false,
          leading: IconButton(tooltip: 'Back', 
            icon: const Icon(Icons.arrow_back),
            onPressed: () => sign != null ? setState(() => _sign = null) : Navigator.pop(context),
          ),
          title: Text(sign == null ? 'Horoscope' : _t(sign, 'name'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: AD.gold))
            : RefreshIndicator(
                onRefresh: _load,
                child: sign == null ? _grid() : _detail(sign),
              ),
      ),
    );
  }

  Widget _grid() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        const Text('Namaste,', style: TextStyle(color: AD.white, fontSize: 24, fontWeight: FontWeight.w600)),
        Text('Aap kya jaanna chahte hain?', style: TextStyle(color: AD.white.withValues(alpha: 0.7), fontSize: 18)),
        const SizedBox(height: 24),
        Text('Apni rashi chunein', style: TextStyle(color: AD.white.withValues(alpha: 0.7), fontSize: 14)),
        const SizedBox(height: 12),
        if (_error != null) Text(_error!, style: const TextStyle(color: AD.gold)),
        GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _signs.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 12,
            mainAxisSpacing: 14,
            mainAxisExtent: 178,
          ),
          itemBuilder: (_, i) {
            final s = _signs[i];
            return GestureDetector(
              onTap: () => setState(() => _sign = s),
              child: Column(children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AD.white.withValues(alpha: 0.10),
                      border: Border.all(color: AD.white.withValues(alpha: 0.15)),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text('${s['symbol'] ?? ''}\uFE0E', style: const TextStyle(fontSize: 38, color: AD.gold)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(_t(s, 'name'), style: const TextStyle(color: AD.gold, fontSize: 14, fontWeight: FontWeight.w500)),
                Text('${s['name'] ?? ''}', style: TextStyle(color: AD.white.withValues(alpha: 0.6), fontSize: 11)),
              ]),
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
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AD.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: AD.gold, fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(body, style: TextStyle(color: AD.white.withValues(alpha: 0.85), fontSize: 14, height: 1.5)),
            ]),
          );
    final positives = _list(s, 'positive'), negatives = _list(s, 'negative');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        Center(
          child: Container(
            width: 144,
            height: 144,
            margin: const EdgeInsets.only(top: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AD.white.withValues(alpha: 0.10),
              border: Border.all(color: AD.gold.withValues(alpha: 0.4)),
            ),
            child: Text('${s['symbol'] ?? ''}\uFE0E', style: const TextStyle(fontSize: 72, color: AD.gold)),
          ),
        ),
        const SizedBox(height: 16),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: _t(s, 'name'), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w600)),
            TextSpan(text: '  (${s['name'] ?? ''})', style: TextStyle(fontSize: 20, color: AD.white.withValues(alpha: 0.7))),
          ]),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AD.white),
        ),
        Text(_t(s, 'date_range'), textAlign: TextAlign.center, style: TextStyle(color: AD.white.withValues(alpha: 0.6))),
        const SizedBox(height: 12),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          for (final chip in ['Element: ${_t(s, 'element')}', 'Planet: ${_t(s, 'planet')}'])
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: AD.gold, borderRadius: BorderRadius.circular(8)),
              child: Text(chip, style: const TextStyle(color: AD.astro, fontWeight: FontWeight.w600, fontSize: 13)),
            ),
        ]),
        section('Overview', _t(s, 'summary')),
        section('About', _t(s, 'about')),
        if (positives.isNotEmpty) section('Strengths', positives.map((e) => '• $e').join('\n')),
        if (negatives.isNotEmpty) section('Watch out for', negatives.map((e) => '• $e').join('\n')),
        section('Love & Friends', _t(s, 'love')),
        section('Compatible signs', _t(s, 'compatible')),
        section('Career', _t(s, 'career')),
        section('Health', _t(s, 'health')),
      ],
    );
  }
}
