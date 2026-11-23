import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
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
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AC.mute, letterSpacing: 0.5),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AC.accent,
              child: Text(
                '$digit',
                style: const TextStyle(color: AC.card, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AC.accent),
                  ),
                  const SizedBox(height: 4),
                  Text(m.text, style: const TextStyle(fontSize: 13, color: AC.mute, height: 1.4)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AC.sheet, borderRadius: BorderRadius.circular(8)),
                    child: Text(m.benefit, style: const TextStyle(fontSize: 13, color: AC.ink, height: 1.4)),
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
    decoration: BoxDecoration(color: AC.sheet, borderRadius: BorderRadius.circular(20)),
    child: Text(
      t,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AC.accent),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return AccountScaffold(
      title: 'Lucky Number',
      children: [
        AccountPanel(
          children: [
            Center(child: DesignImage('lucky-number-phone', height: 110)),
            const Text(
              'Enter your details',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AC.ink),
            ),
            AccountField(
              label: 'Date of birth',
              child: InkWell(
                onTap: _pick,
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: AC.input(suffix: const Icon(Icons.calendar_today_outlined, size: 18, color: AC.mute)).copyWith(errorText: _error),
                  child: Text(
                    _dob == null ? 'dd/mm/yyyy' : DateFormat('dd/MM/yyyy').format(_dob!),
                    style: TextStyle(fontSize: 14, color: _dob == null ? AC.mute : AC.ink),
                  ),
                ),
              ),
            ),
            AccountPrimaryButton('Calculate', onPressed: _calculate),
          ],
        ),
        if (r != null)
          AccountPanel(
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: AD.offerGradient, borderRadius: BorderRadius.circular(12)),
                child: Column(
                  children: [
                    const Text('Your lucky number', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    Text(
                      '${r.$1}${r.$2}',
                      style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              _digitCard('First digit (${r.$1})', r.$1),
              _digitCard('Second digit (${r.$2})', r.$2),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AD.gold.withValues(alpha: 0.12),
                  border: Border.all(color: AD.gold.withValues(alpha: 0.5)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Overall benefit in life',
                      style: TextStyle(fontWeight: FontWeight.w700, color: AC.ink),
                    ),
                    const SizedBox(height: 6),
                    Text(luckySummary(r.$1, r.$2), style: const TextStyle(fontSize: 13, color: AC.mute, height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}
