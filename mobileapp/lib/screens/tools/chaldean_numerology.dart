import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/tool_kit.dart';
import '../../services/astro/numerology.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// Chaldean name check from Arvind ji's "Chaldean Numerology Calculator.html" (WhatsApp 2026-12-26), opened from the
/// ABC tile on the home screen. Name number vs Bhagyank: friend, enemy or neutral, with his wording.
class ChaldeanNumerologyScreen extends StatefulWidget {
  const ChaldeanNumerologyScreen({super.key});
  @override
  State<ChaldeanNumerologyScreen> createState() => _ChaldeanNumerologyScreenState();
}

class _ChaldeanNumerologyScreenState extends State<ChaldeanNumerologyScreen> {
  late final _name = TextEditingController(text: getIt<AuthService>().currentUser?.name ?? '');
  DateTime? _dob = getIt<AuthService>().currentUser?.dateOfBirth;
  String? _nameError, _dobError;
  ChaldeanResult? _result;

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

  void _calculate() => setState(() {
    _nameError = numerologyNameError(_name.text);
    _dobError = _dob == null ? 'Please enter your date of birth' : null;
    _result = _nameError == null && _dobError == null ? chaldeanCheck(_name.text, _dob!) : null;
  });

  Widget _stat(String label, int n, Color bg, Color ink) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink)),
        const SizedBox(height: 2),
        Text('$n', style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: ink, height: 1.1)),
      ]),
    ),
  );

  Widget _box(String text) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: B.red50, borderRadius: BorderRadius.circular(10)),
    child: Text(text, style: const TextStyle(fontSize: 13, color: B.ink2, height: 1.45)),
  );

  Widget _verdict(ChaldeanResult r) {
    final (title, body, bg, ink) = switch (r.match) {
      NameMatch.friend => (
        '✅ Aapka naam Bhagyank ke anukool hai',
        'Mitra (Friend) ank hai. Numerology ke anusaar ye shubh sanyog hai, isliye naam mein koi badlaav karne ki zaroorat nahi.',
        B.success50, B.success,
      ),
      NameMatch.enemy => (
        '⚠️ Naam mein sudhaar ki zaroorat hai',
        'Shatru (Enemy) ank hai. Numerology ke anusaar ye sanyog aapke Bhagyank ki shakti ko kam karta hai, isliye naam ko sudhaarna behtar rahega.',
        B.red50, B.red600,
      ),
      NameMatch.neutral => (
        'ℹ️ Naam se poora fayda nahi mil raha',
        'Sam (Neutral) ank hai, yaani ye na madad karta hai na rukawat. Is naam total se aapko koi khaas fayda nahi mil raha, isliye ise change karein.',
        B.yellow50, B.warnInk,
      ),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: ink.withValues(alpha: 0.5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ink)),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Name Number '),
            TextSpan(text: '${r.nameNumber}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const TextSpan(text: ', Bhagyank '),
            TextSpan(text: '${r.bhagyank}', style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: ' ka $body'),
          ]),
          style: const TextStyle(fontSize: 13.5, color: B.ink, height: 1.45),
        ),
        if (r.match != NameMatch.friend) ...[
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: '🔧 Kya karein: ', style: TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(text: 'Naam ki spelling mein thoda badlaav karein (jaise ek letter jodna ya spelling badalna), taaki naam ka total single digit mein '),
              TextSpan(text: r.friends.join(', '), style: const TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(text: ' mein se koi ek aaye.'),
            ]),
            style: const TextStyle(fontSize: 13.5, color: B.ink, height: 1.45),
          ),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return ToolScaffold(
      title: 'Chaldean numerology',
      dock: [AmButton(r == null ? 'Calculate' : 'Calculate again', onPressed: _calculate)],
      children: [
        const Text('Name aur date of birth daalein', style: TextStyle(fontSize: 13.5, color: B.mute)),
        Form(
          autovalidateMode: AutovalidateMode.always,
          child: AmField(
            label: 'Full name',
            controller: _name,
            hint: 'As you write it in English',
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
        if (r != null) ...[
          ToolCard(children: [
            const ToolOver('⭐ Complete analysis of your numbers'),
            IntrinsicHeight( // both tiles as tall as the two-line label
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _stat('Name Number', r.nameNumber, B.yellow50, B.warnInk),
                const SizedBox(width: 10),
                _stat('Bhagyank (Destiny No.)', r.bhagyank, B.red50, B.red),
              ]),
            ),
            _box('✏️ Name total: ${r.letters.map((l) => '${l.$1} (${l.$2})').join(' + ')} = ${r.nameTotal} (single digit: ${r.nameNumber})'),
            _box('📅 Date of birth total: ${r.dobDigits.join(' + ')} = ${r.dobTotal} (single digit: ${r.bhagyank})'),
          ]),
          ToolCard(children: [
            ToolOver('💡 Suggestions for Bhagyank ${r.bhagyank}'),
            _verdict(r),
            if (r.match != NameMatch.friend) ...[
              Text('Bhagyank ${r.bhagyank} ke Mitra (friendly) ank:', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.ink2)),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final n in r.friends)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: B.red, borderRadius: BorderRadius.circular(20)),
                    child: Text('$n', style: const TextStyle(color: B.surface, fontWeight: FontWeight.w700)),
                  ),
              ]),
            ],
            _box('Bhagyank ${r.bhagyank}: ${bhagyankMeanings[r.bhagyank]}'),
          ]),
        ],
      ],
    );
  }
}
