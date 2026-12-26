import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/widgets/google_places_address_field.dart';
import '../../services/astro/panchang.dart';
import '../../services/astro/vedic_api.dart';
import '../../widgets/home/tool_kit.dart';

/// Daily Panchang worked out on our server for the real sunrise in the chosen city (New Delhi by default).
class PanchangScreen extends StatefulWidget {
  const PanchangScreen({super.key});
  @override
  State<PanchangScreen> createState() => _PanchangScreenState();
}

class _PanchangScreenState extends State<PanchangScreen> {
  static final _first = DateTime(1950), _last = DateTime(2099, 12, 31);
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  String _city = 'New Delhi';
  ({double lat, double lng}) _at = (lat: 28.6139, lng: 77.2090);
  Future<Map<String, dynamic>>? _future;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final lat = p.getDouble('panchang_lat'), lng = p.getDouble('panchang_lng'), city = p.getString('panchang_city');
      if (lat != null && lng != null && city != null) {
        _city = city;
        _at = (lat: lat, lng: lng);
      }
      if (mounted) _load();
    });
  }

  void _load() => setState(() => _future = VedicApi.panchang(DateFormat('yyyy-MM-dd').format(_date), _at));

  void _shift(int days) {
    final d = DateTime(_date.year, _date.month, _date.day + days);
    if (d.isBefore(_first) || d.isAfter(_last)) return;
    _date = d;
    _load();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: _first, lastDate: _last);
    if (d == null) return;
    _date = d;
    _load();
  }

  Future<void> _pickCity() async {
    final text = TextEditingController();
    ({double lat, double lng})? picked;
    await showAmSheet<void>(
      context,
      title: 'Choose city',
      child: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: GooglePlacesAddressField(
          addressController: text,
          label: '',
          hint: 'Start typing a city',
          citiesOnly: true,
          onLocation: (lat, lng) {
            picked = (lat: lat, lng: lng);
            Navigator.pop(ctx);
          },
        ),
      ),
    );
    final at = picked;
    if (at == null || !mounted) return;
    _city = text.text.split(',').first.trim();
    _at = at;
    final p = await SharedPreferences.getInstance();
    await p.setDouble('panchang_lat', at.lat);
    await p.setDouble('panchang_lng', at.lng);
    await p.setString('panchang_city', _city);
    _load();
  }

  /// Server times are UTC; the panchang is read in IST.
  DateTime _ist(String iso) => DateTime.parse(iso).toUtc().add(const Duration(hours: 5, minutes: 30));
  String _time(String? iso) => iso == null ? '—' : DateFormat('h:mm a').format(_ist(iso)).toLowerCase();
  String _hm(String hm) => DateFormat('h:mm a').format(DateFormat('HH:mm').parse(hm)).toLowerCase();

  /// "till 2:07 pm, then Chaturthi" / "till 6:12 am tomorrow".
  String _till(Map<String, dynamic> limb, String Function(int) name) {
    final end = _ist(limb['ends'] as String);
    final day = DateUtils.dateOnly(end).difference(_date).inDays;
    final when = '${_time(limb['ends'] as String)}${day == 1 ? ' tomorrow' : day > 1 ? ', ${DateFormat('d MMM').format(end)}' : ''}';
    return day >= 1 ? 'till $when' : 'till $when, then ${name(limb['next'] as int)}';
  }

  static String _tithi(int i) => '${pakshaEn[i < 15 ? 0 : 1]} ${tithisEn[i]}';

  @override
  Widget build(BuildContext context) => ToolScaffold(
        title: 'Panchang',
        dock: [
          if (!DateUtils.isSameDay(_date, DateTime.now()))
            AmButton('Back to today', small: true, kind: AmButtonKind.outline, onPressed: () {
              _date = DateUtils.dateOnly(DateTime.now());
              _load();
            }),
        ],
        children: [
          FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snap) {
              final p = snap.data;
              final loading = snap.connectionState != ConnectionState.done;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _header(p),
                const SizedBox(height: 10),
                Row(children: [
                  GestureDetector(
                    onTap: _pickCity,
                    child: AmBadge(_city, tone: AmTone.warn),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    child: GestureDetector(onTap: _pickCity, child: const Text('Change city', style: TextStyle(fontSize: 12.5, color: B.mute, decoration: TextDecoration.underline))),
                  ),
                ]),
                const SizedBox(height: 12),
                if (loading)
                  const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: B.red)))
                else if (p == null)
                  AmNote("Couldn't load the panchang. Check your internet and try again.", tone: AmTone.danger, icon: Icons.error_outline)
                else
                  ..._body(p),
              ]);
            },
          ),
        ],
      );

  Widget _header(Map<String, dynamic>? p) {
    final t = p?['tithi']?['index'] as int?;
    return ToolCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      children: [
        Row(children: [
          IconButton(tooltip: 'Previous day', icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Change date',
              child: GestureDetector(
                onTap: _pickDate,
                child: Column(children: [
                  Text(DateFormat('EEEE, d MMMM').format(_date), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
                  if (p != null && t != null)
                    Text('${masaHi[p['masa'] as int]} ${pakshaHi[p['paksha'] as int].split(' ').first} ${tithisHi[t]} · ${p['samvat']}',
                        style: const TextStyle(fontSize: 12.5, color: B.mute)),
                ]),
              ),
            ),
          ),
          IconButton(tooltip: 'Next day', icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
        ]),
      ],
    );
  }

  List<Widget> _body(Map<String, dynamic> p) {
    Widget tile(String k, String v) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: B.card(),
            child: Column(children: [
              Text(k, style: const TextStyle(fontSize: 11.5, color: B.mute)),
              Text(v, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: B.ink)),
            ]),
          ),
        );
    Widget limb(String k, String v, String sub, {bool first = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: first ? null : const BoxDecoration(border: Border(top: BorderSide(color: B.line))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 92, child: Text(k, style: const TextStyle(fontSize: 13, color: B.mute))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(v, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.ink)),
                Text(sub, style: const TextStyle(fontSize: 12, color: B.mute)),
              ]),
            ),
          ]),
        );
    Widget slot(String k, Map<String, dynamic> s, {Color? color, bool first = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: first ? null : const BoxDecoration(border: Border(top: BorderSide(color: B.line))),
          child: Row(children: [
            Expanded(child: Text(k, style: const TextStyle(fontSize: 13, color: B.ink2))),
            Text('${_hm(s['from'] as String)} – ${_hm(s['to'] as String)}', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: color ?? B.ink)),
          ]),
        );
    final t = p['tithi'] as Map<String, dynamic>, n = p['nakshatra'] as Map<String, dynamic>;
    final y = p['yoga'] as Map<String, dynamic>, k = p['karana'] as Map<String, dynamic>;
    final fests = festivalsFor(_date.month, _date.day, t['index'] as int, p['masa'] as int, p['weekday'] as int);
    return [
      Row(children: [tile('Sunrise', _time(p['sunrise'])), const SizedBox(width: 8), tile('Sunset', _time(p['sunset'])), const SizedBox(width: 8), tile('Moonrise', _time(p['moonrise']))]),
      const SizedBox(height: 12),
      ToolCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2), children: [
        limb('Tithi', _tithi(t['index'] as int), _till(t, _tithi), first: true),
        limb('Nakshatra', nakshatrasEn[n['index'] as int], _till(n, (i) => nakshatrasEn[i])),
        limb('Yoga', yogas[y['index'] as int], _till(y, (i) => yogas[i])),
        limb('Karana', karanas[k['index'] as int], _till(k, (i) => karanas[i])),
      ]),
      const SizedBox(height: 12),
      ToolCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2), children: [
        slot('Rahu kaal', p['rahuKaal'], color: B.red, first: true),
        slot('Yamaganda', p['yamaganda']),
        slot('Gulika', p['gulika']),
        slot('Abhijit muhurat', p['abhijit'], color: B.success),
      ]),
      const SizedBox(height: 12),
      ToolCard(children: [
        const ToolOver('Festivals / special days'),
        if (fests.isEmpty)
          const Text('No special festivals.', style: TextStyle(fontSize: 13, color: B.mute))
        else
          for (final f in fests)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: const BoxDecoration(color: B.yellow50, border: Border(left: BorderSide(color: B.red, width: 3))),
              child: Text(f, style: const TextStyle(fontSize: 13, color: B.ink)),
            ),
      ]),
    ];
  }
}
