import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/tool_kit.dart';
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
  late final _otherGender = (_user?.gender ?? '').toLowerCase() == 'other';
  String? _nameError, _dobError;
  LoShuResult? _result;
  int? _plane; // index into loShuPlanes

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final d = await pickDob(context, _dob);
    if (d != null) {
      setState(() {
        _dob = d;
        _dobError = null;
        _result = null; // edited input → calculate again
      });
    }
  }

  void _calculate() {
    FocusScope.of(context).unfocus();
    setState(() {
      _dobError = _dob == null ? 'Please enter your date of birth' : null;
      _nameError = numerologyNameError(_name.text);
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
    final fg = filled ? B.surface : B.faint; // missing numbers shown faint
    return Container(
      decoration: BoxDecoration(
        color: filled ? B.red : B.fill,
        border: Border.all(color: B.yellow, width: 1.5),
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
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: B.surface),
                          ),
                          if (m.contains('^'))
                            WidgetSpan(
                              alignment: PlaceholderAlignment.top,
                              child: Text(
                                m.split('^').last,
                                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: B.yellow),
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
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.red),
          ),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink),
                ),
                if (sub != null)
                  TextSpan(
                    text: '  $sub',
                    style: const TextStyle(fontSize: 12, color: B.mute),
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
    return ToolScaffold(
      title: 'Lo Shu grid',
      dock: [AmButton(r == null ? 'Calculate' : 'Calculate again', onPressed: _calculate)],
      children: [
        Form(
          autovalidateMode: AutovalidateMode.always,
          child: AmField(
            label: 'Name',
            controller: _name,
            hint: 'Enter your name',
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {
              _nameError = null;
              _result = null;
            }),
            validator: (_) => _nameError,
          ),
        ),
        AmPickField(
          label: 'Date of birth',
          value: _dob == null ? null : DateFormat('d MMM yyyy').format(_dob!),
          errorText: _dobError,
          onTap: _pick,
        ),
        AmSegmented<String>(
          options: const [('male', 'Male'), ('female', 'Female')],
          value: _gender,
          onChanged: (g) => setState(() {
            _gender = g;
            _result = null;
          }),
        ),
        // Kua has only a male and a female formula: say so instead of silently using the male one
        if (_otherGender) const AmNote('The Kua number uses the male or the female formula. Choose the one to use.', tone: AmTone.neutral),
        if (r != null) ...[
          ToolCard(
            children: [
              const Center(
                child: Text(
                  'Lo Shu Grid',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: B.ink),
                ),
              ),
              Container(
                decoration: BoxDecoration(border: Border.all(color: B.yellow, width: 3)),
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
                style: TextStyle(fontSize: 12, color: B.mute),
              ),
              const Divider(height: 1, color: B.line),
              _stat('Driver (D)', '${r.driverNumber}'),
              _stat('Conductor (C)', '${r.conductorNumber}', 'sum ${r.conductorSum}'),
              _stat('Kua (K)', '${r.kuaNumber}', r.kuaCalculation),
              _stat('Name (N)', '${r.nameNumber}', 'sum ${r.nameSum}'),
              Text(r.nameBreakdown.join('  '), style: const TextStyle(fontSize: 11, color: B.mute)),
              _stat('Missing numbers', r.missing.isEmpty ? 'None' : r.missing.join(', ')),
            ],
          ),
          ToolCard(
            children: [
              const Text(
                'Plane analysis — tap to see details',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink),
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
          ToolCard(
            children: [
              const Text(
                'Detailed meaning of each Lo Shu number',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink),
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
      border: Border.all(color: B.red, width: 1.5),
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
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.red),
              ),
            ),
            IconButton(
              tooltip: 'Close',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _plane = null),
              icon: const Icon(Icons.close, size: 18, color: B.mute),
            ),
          ],
        ),
        Text(
          'Count: ${r.planeCount(p.numbers)}',
          style: const TextStyle(fontWeight: FontWeight.w700, color: B.ink),
        ),
        const SizedBox(height: 6),
        Text(p.description, style: const TextStyle(fontSize: 13, color: B.ink, height: 1.4)),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            style: const TextStyle(fontSize: 13, color: B.ink, height: 1.4),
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
            style: const TextStyle(fontSize: 13, color: B.ink, height: 1.4),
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
        border: Border(left: BorderSide(color: B.red, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Number $n (${loShuPlanets[n]!.$1} · ${loShuPlanets[n]!.$2})${missing ? '  — missing in your grid' : ''}',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: missing ? B.red : B.red),
          ),
          const SizedBox(height: 4),
          Text(desc, style: const TextStyle(fontSize: 13, color: B.ink, height: 1.4)),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: B.red.withValues(alpha: missing ? 0.1 : 0.04),
              border: const Border(left: BorderSide(color: B.red, width: 2)),
            ),
            child: Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: 12, color: B.red, height: 1.4),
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
