import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/tool_kit.dart';
import '../../services/astro/numerology.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// Lucky number calculator (website /lucky-number): computed from the date of birth only.
class LuckyNumberScreen extends StatefulWidget {
  const LuckyNumberScreen({super.key});
  @override
  State<LuckyNumberScreen> createState() => _LuckyNumberScreenState();
}

class _LuckyNumberScreenState extends State<LuckyNumberScreen> {
  DateTime? _dob = getIt<AuthService>().currentUser?.dateOfBirth;
  String? _error;
  (int, int)? _result;

  Future<void> _pick() async {
    final d = await showDatePicker(context: context, initialDate: _dob ?? DateTime(2000, 1, 1), firstDate: DateTime(1900), lastDate: DateTime.now());
    if (d != null) {
      setState(() {
        _dob = d;
        _error = null;
      });
    }
  }

  void _calculate() => setState(() {
    if (_dob == null) {
      _error = 'Please enter a valid date of birth.';
      _result = null;
    } else {
      _error = null;
      _result = luckyNumber(_dob!);
    }
  });

  Widget _digitCard(String label, int digit) {
    final m = luckyMeanings[digit];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: B.mute, letterSpacing: 0.5),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: B.red,
              child: Text(
                '$digit',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.red),
                  ),
                  const SizedBox(height: 4),
                  Text(m.text, style: const TextStyle(fontSize: 13, color: B.mute, height: 1.4)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(8)),
                    child: Text(m.benefit, style: const TextStyle(fontSize: 13, color: B.ink, height: 1.4)),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 6, children: [_chip(m.colour), _chip(m.day)]),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _chip(String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(20)),
    child: Text(
      t,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: B.red),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return ToolScaffold(
      title: 'Lucky number',
      dock: [AmButton(r == null ? 'Calculate' : 'Calculate again', onPressed: _calculate)],
      children: [
        AmPickField(
          label: 'Date of birth',
          value: _dob == null ? null : DateFormat('d MMM yyyy').format(_dob!),
          errorText: _error,
          onTap: _pick,
        ),
        if (r != null) ...[
          ToolCard(
            padding: const EdgeInsets.all(24),
            children: [
              const ToolOver('Your lucky number', align: TextAlign.center),
              Text('${r.$1}${r.$2}',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w800, color: B.red, height: 1)),
              Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                for (final t in {luckyMeanings[r.$1].colour, luckyMeanings[r.$1].day}) AmBadge(t),
              ]),
            ],
          ),
          ToolCard(children: [_digitCard('First digit (${r.$1})', r.$1)]),
          ToolCard(children: [_digitCard('Second digit (${r.$2})', r.$2)]),
          AmNote(luckySummary(r.$1, r.$2), icon: Icons.auto_awesome),
        ],
      ],
    );
  }
}
