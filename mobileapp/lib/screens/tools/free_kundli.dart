import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../services/astro/kundli_milan.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// One person's birth details, shared by Free Kundli and Kundli Milan.
class BirthDetails {
  final name = TextEditingController();
  final place = TextEditingController();
  String gender;
  DateTime? dob;
  TimeOfDay? tob;

  BirthDetails({this.gender = 'Male'});

  /// Prefill from the signed-in user, if any.
  BirthDetails.fromCurrentUser() : gender = 'Male' {
    final u = getIt<AuthService>().currentUser;
    if (u == null) return;
    name.text = u.name;
    place.text = u.placeOfBirth ?? '';
    final g = (u.gender ?? '').toLowerCase();
    if (g == 'female') gender = 'Female';
    if (g == 'other') gender = 'Other';
    dob = u.dateOfBirth;
    final t = normalizeTime(u.timeOfBirth)?.split(':');
    if (t != null) tob = TimeOfDay(hour: int.parse(t[0]), minute: int.parse(t[1]));
  }

  bool get isValid => name.text.trim().isNotEmpty && dob != null && place.text.trim().isNotEmpty;
  String get dobStr => DateFormat('yyyy-MM-dd').format(dob!);
  String? get tobStr => tob == null ? null : '${tob!.hour.toString().padLeft(2, '0')}:${tob!.minute.toString().padLeft(2, '0')}';
  Person toPerson() => Person(name: name.text.trim(), gender: gender, dob: dobStr, tob: tobStr, pob: place.text.trim());

  void dispose() {
    name.dispose();
    place.dispose();
  }
}

/// Name / gender / DOB / time / place fields. [showErrors] turns on inline required-field messages.
class BirthFields extends StatelessWidget {
  final BirthDetails d;
  final bool showErrors;
  final VoidCallback onChanged;
  const BirthFields({super.key, required this.d, required this.showErrors, required this.onChanged});

  Widget _picker(BuildContext context, String text, String hint, String? error, VoidCallback onTap, IconData icon) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: InputDecorator(
          decoration: AC.input(hint: hint, suffix: Icon(icon, size: 18, color: AC.mute)).copyWith(errorText: error),
          isEmpty: text.isEmpty,
          child: Text(text, style: const TextStyle(fontSize: 14, color: AC.ink)),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AccountField(
          label: 'Name*',
          child: TextField(
            controller: d.name,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => onChanged(),
            decoration: AC.input(hint: 'Full name').copyWith(errorText: showErrors && d.name.text.trim().isEmpty ? 'Please enter a name' : null),
          ),
        ),
        const SizedBox(height: 14),
        AccountField(
          label: 'Gender',
          child: AccountSegments(options: const ['Male', 'Female', 'Other'], value: d.gender, onChanged: (g) {
            d.gender = g;
            onChanged();
          }),
        ),
        const SizedBox(height: 14),
        AccountField(
          label: 'Date of birth*',
          child: _picker(
            context,
            d.dob == null ? '' : DateFormat('d MMM yyyy').format(d.dob!),
            'Select date',
            showErrors && d.dob == null ? 'Please select a date of birth' : null,
            () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: d.dob ?? DateTime(now.year - 25),
                firstDate: DateTime(1900),
                lastDate: now,
              );
              if (picked != null) {
                d.dob = picked;
                onChanged();
              }
            },
            Icons.calendar_today_outlined,
          ),
        ),
        const SizedBox(height: 14),
        AccountField(
          label: 'Time of birth',
          hint: 'Optional — if unknown, 12:00 noon (IST) is used.',
          child: _picker(
            context,
            d.tob == null ? '' : d.tob!.format(context),
            'Select time',
            null,
            () async {
              final picked = await showTimePicker(context: context, initialTime: d.tob ?? const TimeOfDay(hour: 12, minute: 0));
              if (picked != null) {
                d.tob = picked;
                onChanged();
              }
            },
            Icons.schedule,
          ),
        ),
        const SizedBox(height: 14),
        AccountField(
          label: 'Birth place*',
          child: TextField(
            controller: d.place,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => onChanged(),
            decoration: AC.input(hint: 'City, State, Country')
                .copyWith(errorText: showErrors && d.place.text.trim().isEmpty ? 'Please enter a birth place' : null),
          ),
        ),
      ]);
}

/// Scrolls [key]'s widget into view after the next frame (result panels sit below the form).
void scrollIntoViewNextFrame(GlobalKey key) => WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
    });

class FreeKundliScreen extends StatefulWidget {
  const FreeKundliScreen({super.key});

  @override
  State<FreeKundliScreen> createState() => _FreeKundliScreenState();
}

class _FreeKundliScreenState extends State<FreeKundliScreen> {
  final _d = BirthDetails.fromCurrentUser();
  final _resultKey = GlobalKey();
  bool _showErrors = false;
  Chart? _chart;
  String _forName = '';

  @override
  void dispose() {
    _d.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!_d.isValid) {
      setState(() {
        _showErrors = true;
        _chart = null;
      });
      return;
    }
    setState(() {
      _showErrors = false;
      _forName = _d.name.text.trim();
      _chart = getChart(_d.dobStr, _d.tobStr);
    });
    scrollIntoViewNextFrame(_resultKey);
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 13, color: AC.mute))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AC.ink))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = _chart;
    return AccountScaffold(title: 'Free Kundli', children: [
      AccountPanel(children: [
        const Center(child: DesignImage('kundli-chart', height: 110)),
        const Text('Enter your birth details', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AC.ink)),
        BirthFields(d: _d, showErrors: _showErrors, onChanged: () => setState(() {})),
        AccountPrimaryButton('Kundli Banayein', onPressed: _submit),
        if (_showErrors) const Text('Please fill in all fields marked *.', style: TextStyle(fontSize: 13, color: Color(0xFFB3261E))),
      ]),
      if (c != null)
        AccountPanel(key: _resultKey, children: [
          Text("$_forName's Moon chart", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AC.ink)),
          Column(children: [
            _row('Moon sign', '${c.rashi} (${c.rashiHi})'),
            _row('Rashi lord', c.rashiLord),
            _row('Nakshatra', '${c.nak.name} · Pada ${c.pada}'),
            _row('Gana / Nadi', '${c.nak.gana} · ${c.nak.nadi}'),
          ]),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AD.muted, borderRadius: BorderRadius.circular(10)),
            child: const Text(
              "This is a basic Moon chart, calculated from the Moon's position at birth (Lahiri ayanamsa, birth time taken as IST). "
              'A full birth chart with Lagna, houses and planetary periods needs an accurate birth time and place — an astrologer can prepare and read it for you.',
              style: TextStyle(fontSize: 12, height: 1.4, color: AC.mute),
            ),
          ),
          AccountPrimaryButton('Talk to an astrologer', onPressed: () => Navigator.pop(context, 'consult')),
        ]),
    ]);
  }
}
