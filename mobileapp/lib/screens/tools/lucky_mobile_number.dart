import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/tool_kit.dart';
import '../../services/astro/mobile_numerology.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// Lucky mobile number: the website's Mobile Numerology report (website NumerologyCalculator.tsx), section for section.
class LuckyMobileNumberScreen extends StatefulWidget {
  const LuckyMobileNumberScreen({super.key});
  @override
  State<LuckyMobileNumberScreen> createState() => _LuckyMobileNumberScreenState();
}

class _LuckyMobileNumberScreenState extends State<LuckyMobileNumberScreen> {
  final _user = getIt<AuthService>().currentUser;
  late final _name = TextEditingController(text: _user == null || _user.name == 'Astromate user' ? '' : _user.name);
  late final _phone = TextEditingController(
    text: () {
      final d = (_user?.phone ?? '').replaceAll(RegExp(r'\D'), '');
      return d.length >= 10 ? d.substring(d.length - 10) : '';
    }(),
  );
  late DateTime? _dob = _user?.dateOfBirth;
  String? _nameError, _phoneError, _dobError;
  MobileReport? _result;
  int _option = 0; // selected suggested ending (website selectedComboIndex)

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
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
      _nameError = _name.text.trim().isEmpty ? 'Please enter your name' : null;
      _phoneError = _phone.text.isEmpty
          ? 'Please enter your mobile number'
          : (_phone.text.length != 10 ? 'Please enter a 10-digit mobile number' : null);
      _dobError = _dob == null ? 'Please enter your date of birth' : null;
      if (_nameError != null || _phoneError != null || _dobError != null) return;
      _result = mobileReport(name: _name.text, dob: _dob!, mobile: _phone.text);
      _option = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return ToolScaffold(
      title: 'Lucky mobile number',
      dock: [AmButton(r == null ? 'Check my number' : 'Check another number', kind: r == null ? AmButtonKind.primary : AmButtonKind.outline, onPressed: _calculate)],
      children: [
        Form(
          autovalidateMode: AutovalidateMode.always,
          child: Column(children: [
            AmField(
              label: 'Name',
              controller: _name,
              hint: 'Your full name',
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => _nameError == null ? null : setState(() => _nameError = null),
              validator: (_) => _nameError,
            ),
            const SizedBox(height: 12),
            AmField(
              label: 'Mobile number',
              controller: _phone,
              hint: '10-digit mobile number',
              prefix: const AmPrefixText('+91'),
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
              onChanged: (_) => _phoneError == null ? null : setState(() => _phoneError = null),
              validator: (_) => _phoneError,
            ),
          ]),
        ),
        AmPickField(
          label: 'Date of birth',
          value: _dob == null ? null : DateFormat('d MMM yyyy').format(_dob!),
          errorText: _dobError,
          onTap: _pick,
        ),
        if (r != null) ...[
          _numbers(r),
          _digitCount(r),
          _positions(r),
          _compatibility(r),
          _specialRules(r),
          if (moolankRules[r.moolank] != null) _moolankRule(r),
          _recommendations(r),
          _personal(),
        ],
      ],
    );
  }

  // ---------------- Sections (website order) ----------------

  /// NumberAnalysis
  Widget _numbers(MobileReport r) => ToolCard(children: [
    _head(Icons.star_outline, 'Complete analysis of your numbers'),
    _grid(2, [
      _stat('Name number', r.namank),
      _stat('Bhagyank (Destiny no.)', r.bhagyank),
      _stat('Moolank (Root no.)', r.moolank),
      _stat('Mobile total', r.mobileYog),
    ]),
    AmNote(
      'Mobile number total: ${r.mobile.split('').join(' + ')} = ${r.mobileYog} (single digit)',
      icon: Icons.edit_outlined,
      tone: AmTone.neutral,
    ),
  ]);

  /// DigitFrequency
  Widget _digitCount(MobileReport r) => ToolCard(children: [
    _head(Icons.pin_outlined, 'Digit count'),
    _grid(5, [
      for (var d = 0; d < 10; d++)
        () {
          final c = r.mobile.split('').where((x) => x == '$d').length;
          return Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: c == 0 ? B.fill : B.red50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c == 0 ? B.fill : B.red100),
            ),
            child: Column(children: [
              Text('$d', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c == 0 ? B.faint : B.red)),
              Text('$c times', style: TextStyle(fontSize: 11, color: c == 0 ? B.faint : B.mute)),
            ]),
          );
        }(),
    ]),
  ]);

  /// PositionAnalysis (digit grid, combination groups, last-4 analysis)
  Widget _positions(MobileReport r) {
    final pairs = comboPairs(r.mobile);
    return ToolCard(children: [
      _head(Icons.smartphone_outlined, 'Mobile number position analysis'),
      Text.rich(TextSpan(children: [
        const TextSpan(text: 'Your number: '),
        TextSpan(text: r.mobile, style: const TextStyle(fontWeight: FontWeight.w700, color: B.ink)),
      ]), style: const TextStyle(fontSize: 13, color: B.mute)),
      Row(children: [
        for (var p = 1; p <= 10; p++) ...[
          if (p > 1) const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: _posBg(p),
                borderRadius: BorderRadius.circular(8),
                border: p <= 6 ? Border.all(color: B.yellow100) : null,
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('$p', style: TextStyle(fontSize: 9, color: _posFg(p).withValues(alpha: 0.75))),
                Text(r.mobile[p - 1], style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _posFg(p))),
              ]),
            ),
          ),
        ],
      ]),
      Wrap(spacing: 14, runSpacing: 6, children: [
        _legend(B.yellow50, 'Regular (1-6)'),
        _legend(B.yellow600, '7th'),
        _legend(B.red, '8th/10th'),
        _legend(B.yellow, '9th'),
      ]),
      for (final (type, title, icon) in const [
        (ComboType.bad, 'Problematic combinations found', Icons.warning_amber_rounded),
        (ComboType.mixed, 'Mixed combinations', Icons.balance_outlined),
        (ComboType.good, 'Auspicious combinations', Icons.check_circle_outline),
      ])
        if (pairs.where((p) => p.info.type == type).toList() case final list when list.isNotEmpty) _comboGroup(type, title, icon, list),
      const SizedBox(height: 4),
      const Text('Detailed analysis of the last 4 digits', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
      for (var p = 7; p <= 10; p++)
        _digitRow(r.digit(p), 'Position $p - ${planetNames[r.digit(p)]}', positionText(p, r.digit(p)), _posBg(p), _posFg(p)),
    ]);
  }

  /// CompatibilityCard
  Widget _compatibility(MobileReport r) => ToolCard(children: [
    _head(Icons.handshake_outlined, 'Compatibility with mobile number'),
    for (final (label, n) in [('Moolank ${r.moolank}', r.moolank), ('Bhagyank ${r.bhagyank}', r.bhagyank), ('Name Number ${r.namank}', r.namank)])
      () {
        final (rel, text) = compatibility(r.mobileYog, n);
        return Row(children: [
          Expanded(child: Text('Mobile number ${r.mobileYog} and $label', style: const TextStyle(fontSize: 13, color: B.ink2))),
          const SizedBox(width: 8),
          AmBadge(text, tone: switch (rel) { Relation.good => AmTone.success, Relation.bad => AmTone.danger, Relation.neutral => AmTone.neutral }),
        ]);
      }(),
  ]);

  /// SpecialRulesCard
  Widget _specialRules(MobileReport r) {
    final rows = specialRules(r);
    final passed = rows.where((x) => x.ok).length;
    return ToolCard(children: [
      _head(Icons.rule_outlined, 'Special rules check'),
      for (final x in rows)
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(x.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.ink)),
              const SizedBox(height: 2),
              Text(x.detail, style: const TextStyle(fontSize: 11.5, color: B.mute)),
            ]),
          ),
          const SizedBox(width: 8),
          AmBadge(x.ok ? 'Pass' : 'Fail', tone: x.ok ? AmTone.success : AmTone.danger),
        ]),
      AmNote(
        '$passed of ${rows.length} rules met',
        icon: passed == rows.length ? Icons.check_circle_outline : Icons.info_outline,
        tone: passed == rows.length ? AmTone.success : (passed == 0 ? AmTone.danger : AmTone.warn),
      ),
    ]);
  }

  /// MoolankRuleCard
  Widget _moolankRule(MobileReport r) {
    final (positions, digits) = moolankRules[r.moolank]!;
    final hits = [for (final p in positions) (pos: p, digit: r.digit(p), ok: digits.contains(r.digit(p)))];
    final matched = hits.where((h) => h.ok).firstOrNull;
    return ToolCard(children: [
      _head(Icons.track_changes_outlined, 'Moolank-based position check'),
      Text(
        'For Moolank ${r.moolank} — at least one of positions ${positions.join(', ')} should hold one of the digits ${digits.join(', ')}.',
        style: const TextStyle(fontSize: 13, color: B.mute, height: 1.4),
      ),
      _grid(hits.length, [
        for (final h in hits)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: h.ok ? B.success50 : B.fill, borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text('${h.digit}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: h.ok ? B.success : B.faint)),
              Text('Position ${h.pos}', style: const TextStyle(fontSize: 11, color: B.mute)),
            ]),
          ),
      ]),
      matched != null
          ? AmNote('Rule met — the required digit is at position ${matched.pos}.', icon: Icons.check_circle_outline, tone: AmTone.success)
          : const AmNote('Rule not met — none of the given positions has a required digit.', icon: Icons.cancel_outlined, tone: AmTone.danger),
    ]);
  }

  /// DetailedRecommendations
  Widget _recommendations(MobileReport r) {
    final friends = commonFriends(r.moolank, r.bhagyank);
    final options = suggestedEndings(friends);
    final best = options.elementAtOrNull(_option) ?? const [1, 1, 1, 1]; // website fallback when there are no options
    final current = [r.d7, r.d8, r.d9, r.d10];
    final change = [for (var i = 0; i < 4; i++) current[i] != best[i]];
    return ToolCard(children: [
      _head(Icons.lightbulb_outline, 'Special suggestions for Moolank ${r.moolank} and Bhagyank ${r.bhagyank}'),
      AmNote(
        '',
        icon: Icons.warning_amber_rounded,
        child: Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Important: ', style: TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: 'As per Moolank ${r.moolank} and Bhagyank ${r.bhagyank}, use only the friendly numbers ${friends.join(', ')}.'),
          ]),
          style: const TextStyle(fontSize: 13, color: B.warnInk, height: 1.4),
        ),
      ),
      if (change.contains(true)) ...[
        const Text('Your number needs changes', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.red)),
        _sub('Current (last 4 digits):'),
        _grid(4, [for (var i = 0; i < 4; i++) _posBox(i + 7, current[i], good: !change[i])]),
        _sub('Suggested (ideal):'),
        _grid(4, [for (var i = 0; i < 4; i++) _posBox(i + 7, best[i], good: true)]),
      ] else
        const AmNote('Your number is perfectly aligned!', icon: Icons.check_circle_outline, tone: AmTone.success),
      if (options.isNotEmpty) ...[
        _sub('Auspicious last-4-digit options for you'),
        _grid(3, [
          for (var i = 0; i < options.length; i++)
            () {
              final selected = i == _option;
              final matching = options[i].join() == current.join();
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _option = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: selected ? B.yellow100 : (matching ? B.yellow50 : B.surface),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: selected ? B.yellow600 : (matching ? B.yellow : B.line), width: selected || matching ? 2 : 1),
                  ),
                  child: Column(children: [
                    Text('Option ${i + 1}', style: const TextStyle(fontSize: 11, color: B.mute)),
                    Text(options[i].join(), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: selected ? B.ink : B.red)),
                  ]),
                ),
              );
            }(),
        ]),
      ],
      _sub('Analysis of each position:'),
      for (var i = 0; i < 4; i++)
        _digitRow(best[i], '${['7th', '8th', '9th', '10th'][i]} Position - ${planetNames[best[i]]}', positionReason(i + 7, best[i]), _posBg(i + 7), _posFg(i + 7)),
      _sub('Common friendly numbers — use only these digits:'),
      _chips(friends, B.red, Colors.white),
      _sub('Auspicious total numbers'),
      _chips(friends, B.success50, B.success),
      _sub('Avoid these numbers'),
      _chips(avoidNumbers(r.moolank, r.bhagyank), B.red50, B.red),
    ]);
  }

  /// PersonalSuggestions (static text on the website too)
  Widget _personal() => ToolCard(children: [
    _head(Icons.tips_and_updates_outlined, 'Personal suggestions'),
    for (final (icon, title, text) in const [
      (
        Icons.work_outline,
        'Career',
        'Your numbers point to success in leadership positions. Fields related to communication and management suit you best. You will perform excellently in public speaking, training, consulting or customer-facing roles.',
      ),
      (
        Icons.payments_outlined,
        'Wealth',
        'A balanced approach will bring financial gains. Think carefully before investing. Long-term plans will succeed. Focus on building multiple income sources.',
      ),
      (
        Icons.star_outline,
        'Fortune',
        'Keep your energy positive. Your efforts will surely succeed. Focus on building good relationships with people — networking is the key to unlocking your fortune.',
      ),
    ])
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: B.red),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.ink)),
            const SizedBox(height: 2),
            Text(text, style: const TextStyle(fontSize: 13, color: B.mute, height: 1.4)),
          ]),
        ),
      ]),
    const AmNote('Remember: numerology is a guide. Your actions and efforts are what truly determine your success.', icon: Icons.lightbulb_outline),
  ]);

  // ---------------- Pieces ----------------

  static Color _posBg(int p) => switch (p) { 7 => B.yellow600, 8 || 10 => B.red, 9 => B.yellow, _ => B.yellow50 };
  static Color _posFg(int p) => p == 8 || p == 10 || p == 7 ? Colors.white : B.ink;

  Widget _head(IconData icon, String title) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(icon, size: 20, color: B.red),
    const SizedBox(width: 8),
    Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink))),
  ]);

  Widget _sub(String text) => Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: B.ink2));

  /// Rows of [cols] equal-width cells.
  Widget _grid(int cols, List<Widget> cells) => Column(children: [
    for (var i = 0; i < cells.length; i += cols) ...[
      if (i > 0) const SizedBox(height: 8),
      Row(children: [
        for (var j = i; j < i + cols; j++) ...[
          if (j > i) const SizedBox(width: 8),
          Expanded(child: j < cells.length ? cells[j] : const SizedBox()),
        ],
      ]),
    ],
  ]);

  Widget _stat(String label, int n) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
    decoration: BoxDecoration(color: B.yellow50, borderRadius: BorderRadius.circular(14)),
    child: Column(children: [
      Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: B.mute)),
      const SizedBox(height: 2),
      Text('$n', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: B.red)),
    ]),
  );

  Widget _legend(Color c, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3), border: Border.all(color: B.yellow100))),
    const SizedBox(width: 4),
    Text(text, style: const TextStyle(fontSize: 11, color: B.mute)),
  ]);

  Widget _comboGroup(ComboType type, String title, IconData icon, List<({String combo, String positions, ComboInfo info})> list) {
    final (bg, accent) = switch (type) {
      ComboType.bad => (B.red50, B.red),
      ComboType.mixed => (B.yellow50, B.warnInk),
      ComboType.good => (B.success50, B.success),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 6),
          Expanded(child: Text('$title (${list.length})', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: accent))),
        ]),
        for (final p in list) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Chip on its own line: one pair label ("10 / 20 / … / 90") is wider than a 360px card allows beside a title.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(6)),
                child: Text(p.info.pair, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
              ),
              const SizedBox(height: 6),
              Text(p.info.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: B.ink)),
              Text('Position ${p.positions} · Combination ${p.combo}', style: const TextStyle(fontSize: 11, color: B.mute)),
              const SizedBox(height: 6),
              _labelled('Benefit: ', p.info.benefit, B.ink2),
              if (type == ComboType.bad) ...[const SizedBox(height: 4), _labelled('Drawback: ', p.info.drawback, B.red700)],
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _labelled(String label, String text, Color c) => Text.rich(
    TextSpan(children: [TextSpan(text: label, style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: text)]),
    style: TextStyle(fontSize: 12, color: c, height: 1.4),
  );

  Widget _digitRow(int digit, String title, String text, Color bg, Color fg) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text('$digit', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: fg)),
    ),
    const SizedBox(width: 10),
    Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: B.ink)),
        const SizedBox(height: 2),
        Text(text, style: const TextStyle(fontSize: 12.5, color: B.mute, height: 1.4)),
      ]),
    ),
  ]);

  Widget _posBox(int pos, int digit, {required bool good}) => Container(
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: BoxDecoration(
      color: good ? B.success50 : B.red50,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: good ? B.success : B.red, width: 1.5),
    ),
    child: Column(children: [
      Text('Pos $pos', style: const TextStyle(fontSize: 11, color: B.mute)),
      Text('$digit', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: good ? B.success : B.red)),
    ]),
  );

  Widget _chips(List<int> nums, Color bg, Color fg) => Wrap(spacing: 8, runSpacing: 8, children: [
    for (final n in nums)
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Text('$n', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: fg)),
      ),
  ]);
}
