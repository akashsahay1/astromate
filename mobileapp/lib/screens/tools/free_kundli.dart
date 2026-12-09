import 'package:material_ui/material_ui.dart';

import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/tool_kit.dart';
import '../../common/design/astro_design.dart';
import '../../services/astro/kundli_milan.dart';

class FreeKundliScreen extends StatefulWidget {
  const FreeKundliScreen({super.key});

  @override
  State<FreeKundliScreen> createState() => _FreeKundliScreenState();
}

class _FreeKundliScreenState extends State<FreeKundliScreen> {
  final _d = BirthDetails.fromCurrentUser();
  final _resultKey = GlobalKey();
  bool _showErrors = false;
  Chart? _chart;
  String _forName = '';

  @override
  void dispose() {
    _d.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!_d.isValid) {
      setState(() {
        _showErrors = true;
        _chart = null;
      });
      return;
    }
    setState(() {
      _showErrors = false;
      _forName = _d.name.text.trim();
      _chart = getChart(_d.dobStr, _d.tobStr);
    });
    scrollIntoViewNextFrame(_resultKey);
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 13, color: B.mute))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = _chart;
    return ToolScaffold(
      title: 'Free kundli',
      dock: [
        if (c == null)
          AmButton('Make my kundli', onPressed: _submit)
        else
          AmButton('Talk to an astrologer', kind: AmButtonKind.cta, icon: const Icon(Icons.chat_bubble_outline), onPressed: () => Navigator.pop(context, 'consult')),
      ],
      children: [
        ToolCard(children: [
          Row(children: [
            const DesignImage('kundli-chart', width: 56, height: 56),
            const SizedBox(width: 12),
            const Expanded(child: Text('Your Moon chart from your birth details, free.', style: TextStyle(fontSize: 13.5, color: B.ink2))),
          ]),
        ]),
        BirthFields(d: _d, showErrors: _showErrors, onChanged: () => setState(() {
          _chart = null; // edited details → Make my kundli again
        })),
        if (_showErrors) const AmNote('Please fill in all fields marked *.', tone: AmTone.danger, icon: Icons.error_outline),
        if (c != null)
          ToolCard(key: _resultKey, children: [
            Text("$_forName's Moon chart", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: B.ink)),
            Column(children: [
              _row('Moon sign', '${c.rashi} (${c.rashiHi})'),
              _row('Rashi lord', c.rashiLord),
              _row('Nakshatra', '${c.nak.name} · Pada ${c.pada}'),
              _row('Gana / Nadi', '${c.nak.gana} · ${c.nak.nadi}'),
            ]),
            const AmNote(
              "This is a basic Moon chart, calculated from the Moon's position at birth (Lahiri ayanamsa, birth time taken as IST). "
              'A full birth chart with Lagna, houses and planetary periods needs an accurate birth time and place — an astrologer can prepare and read it for you.',
              tone: AmTone.neutral,
            ),
          ]),
      ],
    );
  }
}
