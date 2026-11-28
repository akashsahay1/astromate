import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/tool_kit.dart';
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

  @override
  Widget build(BuildContext context) => Form(
        // always: validators only return a message once showErrors is on
        autovalidateMode: AutovalidateMode.always,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AmField(
            label: 'Name*',
            controller: d.name,
            hint: 'Full name',
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => onChanged(),
            validator: (v) => showErrors && (v ?? '').trim().isEmpty ? 'Please enter a name' : null,
          ),
          const SizedBox(height: 12),
          AmSegmented<String>(
            options: const [('Male', 'Male'), ('Female', 'Female'), ('Other', 'Other')],
            value: d.gender,
            onChanged: (g) {
              d.gender = g;
              onChanged();
            },
          ),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: AmPickField(
                label: 'Date*',
                value: d.dob == null ? null : DateFormat('d MMM yyyy').format(d.dob!),
                errorText: showErrors && d.dob == null ? 'Select a date' : null,
                onTap: () async {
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
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AmPickField(
                label: 'Time',
                value: d.tob?.format(context),
                icon: Icons.schedule,
                onTap: () async {
                  final picked = await showTimePicker(context: context, initialTime: d.tob ?? const TimeOfDay(hour: 12, minute: 0));
                  if (picked != null) {
                    d.tob = picked;
                    onChanged();
                  }
                },
              ),
            ),
          ]),
          const Padding(
            padding: EdgeInsets.only(left: 2, top: 6),
            child: Text('Time is optional; if unknown, 12:00 noon (IST) is used.', style: TextStyle(fontSize: 12, color: B.mute)),
          ),
          const SizedBox(height: 12),
          AmField(
            label: 'Place of birth*',
            controller: d.place,
            hint: 'City, State, Country',
            prefix: const Icon(Icons.place_outlined, size: 18, color: B.faint),
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => onChanged(),
            validator: (v) => showErrors && (v ?? '').trim().isEmpty ? 'Please enter a birth place' : null,
          ),
        ]),
      );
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
          SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 13, color: B.mute))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = _chart;
    return ToolScaffold(
      title: 'Free kundli',
      dock: [
        if (c == null)
          AmButton('Make my kundli', onPressed: _submit)
        else
          AmButton('Talk to an astrologer', kind: AmButtonKind.cta, icon: const Icon(Icons.chat_bubble_outline), onPressed: () => Navigator.pop(context, 'consult')),
      ],
      children: [
        ToolCard(children: [
          Row(children: [
            const DesignImage('kundli-chart', width: 56, height: 56),
            const SizedBox(width: 12),
            const Expanded(child: Text('Your Moon chart from your birth details, free.', style: TextStyle(fontSize: 13.5, color: B.ink2))),
          ]),
        ]),
        BirthFields(d: _d, showErrors: _showErrors, onChanged: () => setState(() {
          _chart = null; // edited details → Make my kundli again
        })),
        if (_showErrors) const AmNote('Please fill in all fields marked *.', tone: AmTone.danger, icon: Icons.error_outline),
        if (c != null)
          ToolCard(key: _resultKey, children: [
            Text("$_forName's Moon chart", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: B.ink)),
            Column(children: [
              _row('Moon sign', '${c.rashi} (${c.rashiHi})'),
              _row('Rashi lord', c.rashiLord),
              _row('Nakshatra', '${c.nak.name} · Pada ${c.pada}'),
              _row('Gana / Nadi', '${c.nak.gana} · ${c.nak.nadi}'),
            ]),
            const AmNote(
              "This is a basic Moon chart, calculated from the Moon's position at birth (Lahiri ayanamsa, birth time taken as IST). "
              'A full birth chart with Lagna, houses and planetary periods needs an accurate birth time and place — an astrologer can prepare and read it for you.',
              tone: AmTone.neutral,
            ),
          ]),
      ],
    );
  }
}
