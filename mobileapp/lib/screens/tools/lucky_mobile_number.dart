import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../services/astro/numerology.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// Lucky mobile number check (numerology): the number's digit root vs. the birth and destiny numbers.
class LuckyMobileNumberScreen extends StatefulWidget {
  const LuckyMobileNumberScreen({super.key});
  @override
  State<LuckyMobileNumberScreen> createState() =>
      _LuckyMobileNumberScreenState();
}

class _LuckyMobileNumberScreenState extends State<LuckyMobileNumberScreen> {
  final _user = getIt<AuthService>().currentUser;
  late final _phone = TextEditingController(
    text: () {
      final d = (_user?.phone ?? '').replaceAll(RegExp(r'\D'), '');
      return d.length >= 10 ? d.substring(d.length - 10) : '';
    }(),
  );
  late DateTime? _dob = _user?.dateOfBirth;
  String? _phoneError, _dobError;
  ({int total, int root, int birth, int destiny})? _result;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(2000, 1, 1),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (d != null) {
      setState(() {
        _dob = d;
        _dobError = null;
      });
    }
  }

  void _calculate() => setState(() {
    final r = _dob == null ? null : luckyMobile(_phone.text, _dob!);
    _phoneError = _dob != null && r == null
        ? 'Enter a 10-digit mobile number.'
        : null;
    _dobError = _dob == null ? 'Please enter a valid date of birth.' : null;
    _result = r;
  });

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final match = r == null ? null : (r.root == r.birth || r.root == r.destiny);
    return AccountScaffold(
      title: 'Lucky Mobile Number',
      children: [
        AccountPanel(
          children: [
            Center(child: DesignImage('lucky-number-phone', height: 110)),
            const Text(
              'Enter your details',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AC.ink,
              ),
            ),
            AccountField(
              label: 'Mobile number',
              child: TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: AC
                    .input(hint: '10-digit mobile number', prefix: '+91 ')
                    .copyWith(errorText: _phoneError),
              ),
            ),
            AccountField(
              label: 'Date of birth',
              child: InkWell(
                onTap: _pick,
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: AC
                      .input(
                        suffix: const Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                          color: AC.mute,
                        ),
                      )
                      .copyWith(errorText: _dobError),
                  child: Text(
                    _dob == null
                        ? 'dd/mm/yyyy'
                        : DateFormat('dd/MM/yyyy').format(_dob!),
                    style: TextStyle(
                      fontSize: 14,
                      color: _dob == null ? AC.mute : AC.ink,
                    ),
                  ),
                ),
              ),
            ),
            AccountPrimaryButton('Check my number', onPressed: _calculate),
          ],
        ),
        if (r != null)
          AccountPanel(
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: AD.offerGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Your mobile number total',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    Text(
                      '${r.total} → ${r.root}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(child: _number('Mobile number', r.root)),
                  Expanded(child: _number('Birth number', r.birth)),
                  Expanded(child: _number('Destiny number', r.destiny)),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: (match! ? AD.success : AD.gold).withValues(
                    alpha: 0.12,
                  ),
                  border: Border.all(
                    color: (match ? AD.success : AD.gold).withValues(
                      alpha: 0.5,
                    ),
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  match
                      ? 'Your mobile number reduces to ${r.root}, the same as your ${r.root == r.birth ? 'birth' : 'destiny'} number. '
                            'In numerology this is considered a lucky, supportive number for you.'
                      : 'Your mobile number reduces to ${r.root}, which matches neither your birth number (${r.birth}) nor your destiny number (${r.destiny}). '
                            'A number whose digits add up to ${r.birth == r.destiny ? r.birth : '${r.birth} or ${r.destiny}'} is considered luckier for you.',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AC.ink,
                    height: 1.4,
                  ),
                ),
              ),
              Text(
                luckyMeanings[r.root].title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AC.accent,
                ),
              ),
              Text(
                luckyMeanings[r.root].text,
                style: const TextStyle(
                  fontSize: 13,
                  color: AC.mute,
                  height: 1.4,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _number(String label, int n) => Column(
    children: [
      CircleAvatar(
        radius: 20,
        backgroundColor: AC.accent,
        child: Text(
          '$n',
          style: const TextStyle(color: AC.card, fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(height: 6),
      Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: AC.mute),
      ),
    ],
  );
}
