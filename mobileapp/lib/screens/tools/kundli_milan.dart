import 'package:flutter/material.dart';

import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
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

  static const _h = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AC.ink);
  static const _small = TextStyle(fontSize: 12, height: 1.4, color: AC.mute);

  Widget _chartLine(Person p, Chart c) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AD.muted, borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("${p.name}'s birth details", style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AC.ink)),
          const SizedBox(height: 2),
          Text('Moon sign: ${c.rashi} (${c.rashiHi}) · Nakshatra: ${c.nak.name} (Pada ${c.pada})', style: _small),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final v = r == null ? null : verdictFor(r.total);
    final tone = switch (v?.tone) { VerdictTone.good => AD.success, VerdictTone.avg => AD.gold, _ => AD.offer };
    return AccountScaffold(title: 'Kundli Milan', children: [
      AccountPanel(children: [
        const Center(child: DesignImage('kundli-milan-rings', height: 100)),
        const Text('Enter the birth details of the bride and groom', style: _h),
        const Text('Your details', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AC.accent)),
        BirthFields(d: _you, showErrors: _showErrors, onChanged: () => setState(() {})),
        const Divider(color: AC.line, height: 8),
        const Text("Partner's details", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AC.accent)),
        BirthFields(d: _partner, showErrors: _showErrors, onChanged: () => setState(() {})),
        AccountPrimaryButton('Match Kundli', onPressed: _match),
        if (_showErrors) const Text('Please fill in all fields marked *.', style: TextStyle(fontSize: 13, color: Color(0xFFB3261E))),
      ]),
      if (r != null && v != null)
        AccountPanel(key: _resultKey, children: [
          Row(children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(color: AC.accent, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_fmt(r.total), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: AC.card, height: 1)),
                const Text('/ 36', style: TextStyle(fontSize: 12, color: AC.card)),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_pYou!.name} (${_pYou!.gender}) & ${_pPartner!.name} (${_pPartner!.gender})',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AC.ink)),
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
            border: const TableBorder(horizontalInside: BorderSide(color: AC.line)),
            children: [
              const TableRow(children: [
                Padding(padding: EdgeInsets.fromLTRB(0, 6, 10, 6), child: Text('KOOTA', style: TextStyle(fontSize: 11, color: AC.mute, letterSpacing: 0.5))),
                Text('WHAT IT SHOWS', style: TextStyle(fontSize: 11, color: AC.mute, letterSpacing: 0.5)),
                Padding(padding: EdgeInsets.only(left: 10), child: Text('POINTS', style: TextStyle(fontSize: 11, color: AC.mute, letterSpacing: 0.5))),
              ]),
              for (final k in r.rows)
                TableRow(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 8, 10, 8),
                    child: Text(k.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AC.ink)),
                  ),
                  Text(k.descEn, style: _small),
                  Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Text('${_fmt(k.pts)} / ${k.max}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AC.ink)),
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
          AccountPrimaryButton('Talk to an astrologer', onPressed: () => Navigator.pop(context, 'consult')),
        ]),
    ]);
  }
}
