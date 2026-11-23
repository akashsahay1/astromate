import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../services/astro/numerology.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// Lo Shu Grid calculator (website /lo-shu-grid): name + DOB + gender -> grid, planes, missing numbers.
class LoShuGridScreen extends StatefulWidget {
  const LoShuGridScreen({super.key});
  @override
  State<LoShuGridScreen> createState() => _LoShuGridScreenState();
}

class _LoShuGridScreenState extends State<LoShuGridScreen> {
  final _user = getIt<AuthService>().currentUser;
  late final _name = TextEditingController(text: _user?.name ?? '');
  late DateTime? _dob = _user?.dateOfBirth;
  late String _gender = (_user?.gender ?? '').toLowerCase() == 'female' ? 'female' : 'male';
  String? _nameError, _dobError;
  LoShuResult? _result;
  int? _plane; // index into loShuPlanes

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final d = await showDatePicker(context: context, initialDate: _dob ?? DateTime(2000, 1, 1), firstDate: DateTime(1900), lastDate: DateTime.now());
    if (d != null) {
      setState(() {
        _dob = d;
        _dobError = null;
      });
    }
  }

  void _calculate() {
    FocusScope.of(context).unfocus();
    setState(() {
      _dobError = _dob == null ? 'Please enter your date of birth' : null;
      // Website requires a name (it drives the Name number); it must contain at least one Latin letter to score.
      _nameError = _name.text.trim().isEmpty
          ? 'Please enter your name'
          : (!RegExp('[A-Za-z]').hasMatch(_name.text) ? 'Please enter your name in English letters' : null);
      if (_dobError != null || _nameError != null) return;
      _result = loShu(name: _name.text, dob: _dob!, male: _gender == 'male');
      _plane = null;
    });
  }

  Widget _cell(LoShuResult r, int n) {
    final marks = [
      for (var i = 0; i < r.frequency[n]!; i++) '$n',
      if (n == r.driverNumber) '$n^D',
      if (n == r.conductorNumber) '$n^C',
      if (n == r.kuaNumber) '$n^K',
      if (n == r.nameNumber) '$n^N',
    ];
    final filled = marks.isNotEmpty;
    final fg = filled ? AC.card : AC.accent;
    return Container(
      decoration: BoxDecoration(
        color: filled ? AC.accent : AC.card,
        border: Border.all(color: AD.gold, width: 1.5),
      ),
      padding: const EdgeInsets.all(4),
      // ponytail: scaleDown keeps crowded cells (e.g. 99999 + D) inside the square.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 100),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                loShuPlanets[n]!.$1,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
              ),
              Text(
                '$n',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: fg.withValues(alpha: filled ? 0.6 : 1),
                ),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 4,
                children: [
                  for (final m in marks)
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: m.split('^').first,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AC.card),
                          ),
                          if (m.contains('^'))
                            WidgetSpan(
                              alignment: PlaceholderAlignment.top,
                              child: Text(
                                m.split('^').last,
                                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AD.gold),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value, [String? sub]) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AC.accent),
          ),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AC.ink),
                ),
                if (sub != null)
                  TextSpan(
                    text: '  $sub',
                    style: const TextStyle(fontSize: 12, color: AC.mute),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return AccountScaffold(
      title: 'Lo Shu Grid',
      children: [
        AccountPanel(
          children: [
            Center(child: DesignImage('lo-sho-grid', height: 100)),
            AccountField(
              label: 'Name',
              child: TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => _nameError == null ? null : setState(() => _nameError = null),
                decoration: AC.input(hint: 'Enter your name').copyWith(errorText: _nameError),
              ),
            ),
            AccountField(
              label: 'Date of birth',
              child: InkWell(
                onTap: _pick,
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: AC.input(suffix: const Icon(Icons.calendar_today_outlined, size: 18, color: AC.mute)).copyWith(errorText: _dobError),
                  child: Text(
                    _dob == null ? 'dd/mm/yyyy' : DateFormat('dd/MM/yyyy').format(_dob!),
                    style: TextStyle(fontSize: 14, color: _dob == null ? AC.mute : AC.ink),
                  ),
                ),
              ),
            ),
            AccountField(
              label: 'Gender',
              child: AccountSegments(
                options: const ['male', 'female'],
                labels: const ['Male', 'Female'],
                value: _gender,
                onChanged: (g) => setState(() => _gender = g),
              ),
            ),
            AccountPrimaryButton('Calculate', onPressed: _calculate),
          ],
        ),
        if (r != null) ...[
          AccountPanel(
            children: [
              const Center(
                child: Text(
                  'Lo Shu Grid',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AD.astro),
                ),
              ),
              Container(
                decoration: BoxDecoration(border: Border.all(color: AD.gold, width: 3)),
                child: GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final row in loShuLayout)
                      for (final n in row) _cell(r, n),
                  ],
                ),
              ),
              const Text(
                'Numbers show how often each digit appears in the date of birth.\nD = Driver · C = Conductor · K = Kua · N = Name',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AC.mute),
              ),
              const Divider(height: 1, color: AC.line),
              _stat('Driver (D)', '${r.driverNumber}'),
              _stat('Conductor (C)', '${r.conductorNumber}', 'sum ${r.conductorSum}'),
              _stat('Kua (K)', '${r.kuaNumber}', r.kuaCalculation),
              _stat('Name (N)', '${r.nameNumber}', 'sum ${r.nameSum}'),
              Text(r.nameBreakdown.join('  '), style: const TextStyle(fontSize: 11, color: AC.mute)),
              _stat('Missing numbers', r.missing.isEmpty ? 'None' : r.missing.join(', ')),
            ],
          ),
          AccountPanel(
            children: [
              const Text(
                'Plane analysis — tap to see details',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AD.astro),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < loShuPlanes.length; i++)
                    AccountOption(
                      '${loShuPlanes[i].emoji} ${loShuPlanes[i].title.split(': ').last} (${r.planeCount(loShuPlanes[i].numbers)})',
                      pill: true,
                      selected: _plane == i,
                      onTap: () => setState(() => _plane = _plane == i ? null : i),
                    ),
                ],
              ),
              if (_plane != null) _planeDetail(r, loShuPlanes[_plane!]),
            ],
          ),
          AccountPanel(
            children: [
              const Text(
                'Detailed meaning of each Lo Shu number',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AD.astro),
              ),
              for (var n = 1; n <= 9; n++) _meaning(n, r.frequency[n] == 0),
            ],
          ),
        ],
      ],
    );
  }

  Widget _planeDetail(LoShuResult r, LoShuPlane p) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      border: Border.all(color: AC.accent, width: 1.5),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${p.emoji} ${p.title}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AC.accent),
              ),
            ),
            IconButton(
              tooltip: 'Close',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _plane = null),
              icon: const Icon(Icons.close, size: 18, color: AC.mute),
            ),
          ],
        ),
        Text(
          'Count: ${r.planeCount(p.numbers)}',
          style: const TextStyle(fontWeight: FontWeight.w700, color: AC.ink),
        ),
        const SizedBox(height: 6),
        Text(p.description, style: const TextStyle(fontSize: 13, color: AC.ink, height: 1.4)),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            style: const TextStyle(fontSize: 13, color: AC.ink, height: 1.4),
            children: [
              const TextSpan(
                text: 'Strong: ',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: p.strong),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            style: const TextStyle(fontSize: 13, color: AC.ink, height: 1.4),
            children: [
              const TextSpan(
                text: 'Weak: ',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: p.weak),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _meaning(int n, bool missing) {
    final (desc, miss) = loShuMeanings[n]!;
    return Container(
      padding: const EdgeInsets.only(left: 12),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: AC.accent, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Number $n (${loShuPlanets[n]!.$1} · ${loShuPlanets[n]!.$2})${missing ? '  — missing in your grid' : ''}',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: missing ? AD.offer : AC.accent),
          ),
          const SizedBox(height: 4),
          Text(desc, style: const TextStyle(fontSize: 13, color: AC.ink, height: 1.4)),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AD.offer.withValues(alpha: missing ? 0.1 : 0.04),
              border: const Border(left: BorderSide(color: AD.offer, width: 2)),
            ),
            child: Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: 12, color: AD.offer, height: 1.4),
                children: [
                  TextSpan(
                    text: 'Missing number $n: ',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: miss),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
