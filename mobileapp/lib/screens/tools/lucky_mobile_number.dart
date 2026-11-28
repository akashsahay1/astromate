import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/tool_kit.dart';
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
    return ToolScaffold(
      title: 'Lucky mobile number',
      dock: [AmButton(r == null ? 'Check my number' : 'Check another number', kind: r == null ? AmButtonKind.primary : AmButtonKind.outline, onPressed: _calculate)],
      children: [
        Form(
          autovalidateMode: AutovalidateMode.always,
          child: AmField(
            label: 'Mobile number',
            controller: _phone,
            hint: '10-digit mobile number',
            prefix: const AmPrefixText('+91'),
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
            onChanged: (_) => _phoneError == null ? null : setState(() => _phoneError = null),
            validator: (_) => _phoneError,
          ),
        ),
        AmPickField(
          label: 'Date of birth',
          value: _dob == null ? null : DateFormat('d MMM yyyy').format(_dob!),
          errorText: _dobError,
          onTap: _pick,
        ),
        if (r != null) ...[
          ToolCard(children: [
            Row(children: [
              const Expanded(child: Text('Compatibility', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
              AmBadge(match! ? 'Good' : 'Average', tone: match ? AmTone.success : AmTone.warn),
            ]),
            // ponytail: two-level meter (match / no match); the numerology check gives no finer score
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                height: 10,
                child: Stack(fit: StackFit.expand, children: [
                  const ColoredBox(color: B.fill),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: match ? 0.85 : 0.4,
                    child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [B.yellow, B.red]))),
                  ),
                ]),
              ),
            ),
            Text(
              match
                  ? 'Your mobile number reduces to ${r.root}, the same as your ${r.root == r.birth ? 'birth' : 'destiny'} number. '
                        'In numerology this is considered a lucky, supportive number for you.'
                  : 'Your mobile number reduces to ${r.root}, which matches neither your birth number (${r.birth}) nor your destiny number (${r.destiny}). '
                        'A number whose digits add up to ${r.birth == r.destiny ? r.birth : '${r.birth} or ${r.destiny}'} is considered luckier for you.',
              style: const TextStyle(fontSize: 13, color: B.mute, height: 1.4),
            ),
          ]),
          ToolCard(children: [
            Row(children: [
              Expanded(child: _number('Mobile total', r.total)),
              Expanded(child: _number('Mobile number', r.root)),
              Expanded(child: _number('Birth number', r.birth)),
              Expanded(child: _number('Destiny number', r.destiny)),
            ]),
            Text(luckyMeanings[r.root].title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
            Text(luckyMeanings[r.root].text, style: const TextStyle(fontSize: 13, color: B.mute, height: 1.4)),
          ]),
        ],
      ],
    );
  }

  Widget _number(String label, int n) => Column(
    children: [
      CircleAvatar(
        radius: 20,
        backgroundColor: B.yellow50,
        child: Text('$n', style: const TextStyle(color: B.red, fontWeight: FontWeight.w700)),
      ),
      const SizedBox(height: 6),
      Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: B.mute)),
    ],
  );
}
