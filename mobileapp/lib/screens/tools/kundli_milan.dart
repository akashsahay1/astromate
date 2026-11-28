import 'package:material_ui/material_ui.dart';

import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/tool_kit.dart';
import '../../services/astro/kundli_milan.dart';
import 'free_kundli.dart';

class KundliMilanScreen extends StatefulWidget {
  const KundliMilanScreen({super.key});

  @override
  State<KundliMilanScreen> createState() => _KundliMilanScreenState();
}

class _KundliMilanScreenState extends State<KundliMilanScreen> {
  final _you = BirthDetails.fromCurrentUser();
  late final _partner = BirthDetails(gender: _you.gender == 'Female' ? 'Male' : 'Female');
  final _resultKey = GlobalKey();
  bool _showErrors = false;
  MatchResult? _result;
  Person? _pYou, _pPartner;

  @override
  void dispose() {
    _you.dispose();
    _partner.dispose();
    super.dispose();
  }

  void _match() {
    FocusScope.of(context).unfocus();
    if (!_you.isValid || !_partner.isValid) {
      setState(() {
        _showErrors = true;
        _result = null;
      });
      return;
    }
    setState(() {
      _showErrors = false;
      _pYou = _you.toPerson();
      _pPartner = _partner.toPerson();
      _result = computeMatch(_pYou!, _pPartner!);
    });
    scrollIntoViewNextFrame(_resultKey);
  }

  static String _fmt(double n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

  static const _small = TextStyle(fontSize: 12, height: 1.4, color: B.mute);

  Widget _chartLine(Person p, Chart c) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("${p.name}'s birth details", style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink)),
          const SizedBox(height: 2),
          Text('Moon sign: ${c.rashi} (${c.rashiHi}) · Nakshatra: ${c.nak.name} (Pada ${c.pada})', style: _small),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final v = r == null ? null : verdictFor(r.total);
    final tone = switch (v?.tone) { VerdictTone.good => B.success, VerdictTone.avg => B.warnInk, _ => B.red };
    return ToolScaffold(title: 'Kundli milan', dock: [
      if (r == null)
        AmButton('Match kundli', onPressed: _match)
      else
        AmButton('Talk to an astrologer', kind: AmButtonKind.cta, icon: const Icon(Icons.chat_bubble_outline), onPressed: () => Navigator.pop(context, 'consult')),
    ], children: [
      ToolCard(children: [
        const Text('Your details', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.ink)),
        BirthFields(d: _you, showErrors: _showErrors, onChanged: () => setState(() => _result = null)),
      ]),
      ToolCard(children: [
        const Text("Partner's details", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.ink)),
        BirthFields(d: _partner, showErrors: _showErrors, onChanged: () => setState(() => _result = null)),
      ]),
      if (_showErrors) const AmNote('Please fill in all fields marked *.', tone: AmTone.danger, icon: Icons.error_outline),
      if (r != null && v != null)
        ToolCard(key: _resultKey, children: [
          Row(children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(color: B.red, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_fmt(r.total), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, height: 1)),
                const Text('/ 36', style: TextStyle(fontSize: 12, color: Colors.white)),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_pYou!.name} (${_pYou!.gender}) & ${_pPartner!.name} (${_pPartner!.gender})',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink)),
                const SizedBox(height: 2),
                Text('${v.labelEn} · ${(r.total / 36 * 100).round()}%', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: tone)),
                const SizedBox(height: 2),
                Text(v.subEn, style: _small),
              ]),
            ),
          ]),
          _chartLine(_pYou!, r.chartYou),
          _chartLine(_pPartner!, r.chartPartner),
          Table(
            columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth(), 2: IntrinsicColumnWidth()},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: const TableBorder(horizontalInside: BorderSide(color: B.line)),
            children: [
              const TableRow(children: [
                Padding(padding: EdgeInsets.fromLTRB(0, 6, 10, 6), child: Text('KOOTA', style: TextStyle(fontSize: 11, color: B.mute, letterSpacing: 0.5))),
                Text('WHAT IT SHOWS', style: TextStyle(fontSize: 11, color: B.mute, letterSpacing: 0.5)),
                Padding(padding: EdgeInsets.only(left: 10), child: Text('POINTS', style: TextStyle(fontSize: 11, color: B.mute, letterSpacing: 0.5))),
              ]),
              for (final k in r.rows)
                TableRow(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 8, 10, 8),
                    child: Text(k.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.ink)),
                  ),
                  Text(k.descEn, style: _small),
                  Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Text('${_fmt(k.pts)} / ${k.max}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.ink)),
                  ),
                ]),
            ],
          ),
          const Text(
            "This is calculated from the Moon's actual position (Nakshatra and Rashi) at birth, using classical Ashtakoot Guna Milan rules and the Lahiri ayanamsa. "
            'Birth time is taken as IST (UTC+5:30); if no time is given, 12:00 noon is used. Manglik Dosha is not included here. '
            'Always consult a qualified astrologer before making marriage decisions.',
            style: _small,
          ),
        ]),
    ]);
  }
}
