import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../common/design/account_widgets.dart';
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
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AC.accent),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  en,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AC.ink),
                ),
                if (hi != null) Text(hi, style: const TextStyle(fontSize: 13, color: AC.mute)),
              ],
            ),
          ),
        ],
      ),
    );

    return AccountScaffold(
      title: 'Panchang',
      children: [
        AccountPanel(
          children: [
            Center(child: DesignImage('panchang-kalash', height: 90)),
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous day',
                  onPressed: _date.isAfter(_first) ? () => _shift(-1) : null,
                  icon: const Icon(Icons.chevron_left, color: AC.accent),
                ),
                Expanded(
                  child: InkWell(
                    onTap: _pick,
                    borderRadius: BorderRadius.circular(10),
                    child: InputDecorator(
                      decoration: AC.input(suffix: const Icon(Icons.calendar_today_outlined, size: 18, color: AC.mute)),
                      child: Text(DateFormat('EEE, d MMM yyyy').format(_date), style: const TextStyle(fontSize: 14, color: AC.ink)),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next day',
                  onPressed: _date.isBefore(_last) ? () => _shift(1) : null,
                  icon: const Icon(Icons.chevron_right, color: AC.accent),
                ),
              ],
            ),
            if (!isToday)
              Center(
                child: AccountOption('Today', selected: false, pill: true, onTap: () => setState(() => _date = _clamp(DateUtils.dateOnly(DateTime.now())))),
              ),
          ],
        ),
        AccountPanel(
          children: [
            Row(
              children: [
                Text(p.moonPhase, style: const TextStyle(fontSize: 34)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p.masa} · ${p.paksha} Paksha ${p.tithi}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AD.astro),
                      ),
                      Text('${p.masaHiName} · ${p.pakshaHiName} ${p.tithiHi}', style: const TextStyle(fontSize: 13, color: AC.mute)),
                      Text('Vikram Samvat ${p.samvat} · New Delhi, India', style: const TextStyle(fontSize: 12, color: AC.mute)),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 1, color: AC.line),
            Column(
              children: [
                row('Day (Vaar)', p.vaar, p.vaarHi),
                row('Tithi', '${p.paksha} Paksha ${p.tithi}', '${p.pakshaHiName} ${p.tithiHi}'),
                row('Paksha', '${p.paksha} Paksha', p.pakshaHiName),
                row('Nakshatra', p.nakshatra, p.nakshatraHi),
                row('Yoga', p.yoga),
                row('Karana', p.karana),
                row('Hindu Month', p.masa, p.masaHiName),
                row('Moon Sign', '${p.rashi} ${p.rashiDeg}°'),
                row('Moon Age', '${p.lunarAge} days'),
                row('Rahu Kaal', p.rahuKaal),
                row('Abhijit Muhurat', p.abhijit),
              ],
            ),
          ],
        ),
        AccountPanel(
          children: [
            const Text(
              'Festivals / Special Days',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AD.astro),
            ),
            if (p.fests.isEmpty)
              const Text(
                'No special festivals.',
                style: TextStyle(fontSize: 13, color: AC.mute, fontStyle: FontStyle.italic),
              )
            else
              for (final f in p.fests)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: const BoxDecoration(
                    color: AC.sheet,
                    border: Border(left: BorderSide(color: AD.primary, width: 3)),
                  ),
                  child: Text(f, style: const TextStyle(fontSize: 13, color: AC.ink)),
                ),
          ],
        ),
      ],
    );
  }
}
