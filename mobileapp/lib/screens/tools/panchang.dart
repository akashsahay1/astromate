import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/tool_kit.dart';
import '../../common/design/astro_design.dart';
import '../../services/astro/panchang.dart';

/// Daily Panchang (website /panchang detail panel), today by default.
class PanchangScreen extends StatefulWidget {
  const PanchangScreen({super.key});
  @override
  State<PanchangScreen> createState() => _PanchangScreenState();
}

class _PanchangScreenState extends State<PanchangScreen> {
  // Website supports 2020–2099 only.
  static final _first = DateTime(2020, 1, 1), _last = DateTime(2099, 12, 31);
  late DateTime _date = _clamp(DateUtils.dateOnly(DateTime.now()));

  static DateTime _clamp(DateTime d) => d.isBefore(_first) ? _first : (d.isAfter(_last) ? _last : d);

  void _shift(int days) => setState(() => _date = _clamp(DateTime(_date.year, _date.month, _date.day + days)));

  Future<void> _pick() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: _first, lastDate: _last);
    if (d != null) setState(() => _date = d);
  }

  @override
  Widget build(BuildContext context) {
    final p = getPanchang(_date.year, _date.month, _date.day);
    final isToday = DateUtils.isSameDay(_date, DateTime.now());
    Widget row(String label, String en, [String? hi]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(label, style: const TextStyle(fontSize: 13, color: B.mute))),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(en, textAlign: TextAlign.right, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink)),
                if (hi != null) Text(hi, textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: B.mute)),
              ],
            ),
          ),
        ],
      ),
    );

    return ToolScaffold(
      title: 'Panchang',
      dock: [
        Row(children: [
          Expanded(
            child: AmButton('Previous', small: true, kind: AmButtonKind.outline, icon: const Icon(Icons.chevron_left),
                onPressed: _date.isAfter(_first) ? () => _shift(-1) : null),
          ),
          const SizedBox(width: 8),
          if (!isToday) ...[
            Expanded(
              child: AmButton('Today', small: true, kind: AmButtonKind.outline,
                  onPressed: () => setState(() => _date = _clamp(DateUtils.dateOnly(DateTime.now())))),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: AmButton('Next day', small: true, kind: AmButtonKind.outline, onPressed: _date.isBefore(_last) ? () => _shift(1) : null),
          ),
        ]),
      ],
      children: [
        Semantics(
          button: true,
          label: 'Change date',
          child: GestureDetector(
            onTap: _pick,
            child: ToolCard(children: [
              Row(
                children: [
                  const DesignImage('panchang-kalash', width: 52, height: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(DateFormat('EEEE, d MMMM yyyy').format(_date), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
                        Text('${p.masaHiName} ${p.pakshaHiName} ${p.tithiHi}', style: const TextStyle(fontSize: 13, color: B.mute)),
                        Text('${p.moonPhase}  Vikram Samvat ${p.samvat} · New Delhi', style: const TextStyle(fontSize: 12, color: B.mute)),
                      ],
                    ),
                  ),
                  const Icon(Icons.calendar_today_outlined, size: 18, color: B.faint),
                ],
              ),
            ]),
          ),
        ),
        ToolCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          children: [
            Column(
              children: [
                row('Day (Vaar)', p.vaar, p.vaarHi),
                row('Tithi', '${p.paksha} Paksha ${p.tithi}', '${p.pakshaHiName} ${p.tithiHi}'),
                row('Paksha', '${p.paksha} Paksha', p.pakshaHiName),
                row('Nakshatra', p.nakshatra, p.nakshatraHi),
                row('Yoga', p.yoga),
                row('Karana', p.karana),
                row('Hindu month', p.masa, p.masaHiName),
                row('Moon sign', '${p.rashi} ${p.rashiDeg}°'),
                row('Moon age', '${p.lunarAge} days'),
                row('Rahu kaal', p.rahuKaal),
                row('Abhijit muhurat', p.abhijit),
              ],
            ),
          ],
        ),
        ToolCard(
          children: [
            const ToolOver('Festivals / special days'),
            if (p.fests.isEmpty)
              const Text('No special festivals.', style: TextStyle(fontSize: 13, color: B.mute))
            else
              for (final f in p.fests)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: const BoxDecoration(
                    color: B.yellow50,
                    border: Border(left: BorderSide(color: B.red, width: 3)),
                  ),
                  child: Text(f, style: const TextStyle(fontSize: 13, color: B.ink)),
                ),
          ],
        ),
      ],
    );
  }
}
