import 'package:material_ui/material_ui.dart';
import '../../common/widgets/google_places_address_field.dart';
import 'package:intl/intl.dart';

import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/astro/kundli_milan.dart' show Person, normalizeTime;
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

List<Widget> _spaced12(List<Widget> children) => [
  for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 12), children[i]],
];

/// Shared frame for the free tools (kundli, milan, Lo Shu, lucky numbers, panchang):
/// warm-white page, plain app bar with back + title, cards spaced 12, optional sticky [dock].
class ToolScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final List<Widget>? dock;
  final ScrollController? controller;
  const ToolScaffold({super.key, required this.title, required this.children, this.dock, this.controller});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: B.bg,
    appBar: toolAppBar(Text(title)),
    body: ListView(controller: controller, padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: _spaced12(children)),
    bottomNavigationBar: dock == null ? null : AmDock(children: dock!),
  );
}

/// White card with the brand's soft shadow; children spaced 12. With [onTap] the whole card is a button (ripple).
class ToolCard extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  const ToolCard({super.key, required this.children, this.padding = const EdgeInsets.all(16), this.onTap});

  @override
  Widget build(BuildContext context) {
    final body = Padding(padding: padding, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced12(children)));
    return Container(
      decoration: B.card(),
      clipBehavior: onTap == null ? Clip.none : Clip.antiAlias,
      child: onTap == null ? body : Material(color: Colors.transparent, child: InkWell(onTap: onTap, child: body)),
    );
  }
}

/// One person's birth details, shared by Free Kundli and Kundli Milan.
class BirthDetails {
  final name = TextEditingController();
  final place = TextEditingController();
  String gender;
  DateTime? dob;
  TimeOfDay? tob;
  // Coordinates of the place picked from the suggestions; only valid while the text still matches it
  double? _lat, _lng;
  String? _coordsFor;

  void setLocation(double lat, double lng) {
    _lat = lat;
    _lng = lng;
    _coordsFor = place.text;
  }

  /// Picked place's coordinates, or null if the place was typed without choosing a suggestion.
  ({double lat, double lng})? get location => _lat != null && _coordsFor == place.text ? (lat: _lat!, lng: _lng!) : null;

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

  bool get isValid => name.text.trim().isNotEmpty && dob != null;
  String get dobStr => DateFormat('yyyy-MM-dd').format(dob!);
  String? get tobStr => tob == null ? null : '${tob!.hour.toString().padLeft(2, '0')}:${tob!.minute.toString().padLeft(2, '0')}';
  Person toPerson() => Person(name: name.text.trim(), gender: gender, dob: dobStr, tob: tobStr);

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
                  final picked = await pickDob(context, d.dob);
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
          // ponytail: India-only suggestions, since the maths takes the birth time as IST
          GooglePlacesAddressField(
            addressController: d.place,
            label: 'Place of birth',
            hint: 'Start typing your birth city',
            citiesOnly: true,
            onLocation: (lat, lng) {
              d.setLocation(lat, lng);
              onChanged();
            },
          ),
        ]),
      );
}

/// DOB picker shared by the tools. A profile DOB outside 1900…today would fail showDatePicker's assert, so it is clamped.
Future<DateTime?> pickDob(BuildContext context, DateTime? current) {
  final now = DateTime.now(), first = DateTime(1900);
  var initial = current ?? DateTime(now.year - 25);
  if (initial.isAfter(now)) initial = now;
  if (initial.isBefore(first)) initial = first;
  return showDatePicker(context: context, initialDate: initial, firstDate: first, lastDate: now);
}

/// Scrolls [key]'s widget into view after the next frame (result panels sit below the form).
void scrollIntoViewNextFrame(GlobalKey key) => WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
    });
