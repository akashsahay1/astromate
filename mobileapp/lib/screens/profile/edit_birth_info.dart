import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/validation_patterns.dart';
import '../../config/config.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// Bottom-sheet date wheel (same picker as sign-up). Returns null when dismissed.
Future<DateTime?> showBirthDateSheet(BuildContext context, {DateTime? initial, String title = 'Date of birth'}) {
  final last = DateTime.now();
  var picked = initial ?? DateTime(2000, 1, 1);
  if (picked.isAfter(last)) picked = last;
  return showAmSheet<DateTime>(
    context,
    title: title,
    child: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 200,
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.date,
          initialDateTime: picked,
          minimumDate: DateTime(1900),
          maximumDate: last,
          onDateTimeChanged: (d) => picked = d,
        ),
      ),
      const SizedBox(height: 12),
      AmButton('Done', kind: AmButtonKind.dark, onPressed: () => Navigator.pop(ctx, picked)),
    ]),
  );
}

/// Bottom-sheet time wheel (12-hour, AM/PM). Returns null when dismissed.
Future<TimeOfDay?> showBirthTimeSheet(BuildContext context, {TimeOfDay? initial, String title = 'Time of birth'}) {
  final i = initial ?? const TimeOfDay(hour: 6, minute: 0);
  var picked = DateTime(2000, 1, 1, i.hour, i.minute);
  return showAmSheet<TimeOfDay>(
    context,
    title: title,
    child: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 200,
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.time,
          use24hFormat: false,
          initialDateTime: picked,
          onDateTimeChanged: (d) => picked = d,
        ),
      ),
      const SizedBox(height: 12),
      AmButton('Done', kind: AmButtonKind.dark, onPressed: () => Navigator.pop(ctx, TimeOfDay(hour: picked.hour, minute: picked.minute))),
    ]),
  );
}

class EditBirthInfoScreen extends StatefulWidget {
  const EditBirthInfoScreen({super.key});

  @override
  State<EditBirthInfoScreen> createState() => _EditBirthInfoScreenState();
}

class _EditBirthInfoScreenState extends State<EditBirthInfoScreen> {
  late final AuthService _authService;
  final _formKey = GlobalKey<FormState>();

  final _birthPlaceController = TextEditingController();
  final _birthTimeController = TextEditingController();
  final _birthDateController = TextEditingController();

  DateTime? _selectedBirthDate;
  bool _isLoading = true;
  bool _isUpdating = false;
  bool _isAstrologer = false;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _loadUserData();
  }

  @override
  void dispose() {
    _birthPlaceController.dispose();
    _birthTimeController.dispose();
    _birthDateController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    try {
      final user = _authService.currentUser;
      if (user != null) {
        // ponytail: no fake defaults any more (was 1 Jan 2000 / 07:30 PM / New Delhi); empty fields show hints.
        _setDate(user.dateOfBirth);
        _birthTimeController.text = user.timeOfBirth ?? '';
        _birthPlaceController.text = user.placeOfBirth ?? '';
        _isAstrologer = user.isAstrologer == true;
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _setDate(DateTime? d) {
    _selectedBirthDate = d;
    _birthDateController.text = d == null ? '' : DateFormat('d MMM yyyy').format(d);
  }

  Future<void> _selectDate() async {
    final picked = await showBirthDateSheet(context, initial: _selectedBirthDate);
    if (picked != null) setState(() => _setDate(picked));
  }

  /// Parses "07:30 PM" (this screen) and "19:30" (sign-up).
  TimeOfDay? _currentTime() {
    final m = RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])?').firstMatch(_birthTimeController.text.trim());
    if (m == null) return null;
    var h = int.parse(m.group(1)!);
    final p = m.group(3)?.toUpperCase();
    if (p == 'PM' && h != 12) h += 12;
    if (p == 'AM' && h == 12) h = 0;
    return TimeOfDay(hour: h % 24, minute: int.parse(m.group(2)!));
  }

  Future<void> _selectTime() async {
    final picked = await showBirthTimeSheet(context, initial: _currentTime());
    if (picked != null) {
      setState(() {
        final hour = picked.hourOfPeriod == 0 ? 12 : picked.hourOfPeriod;
        final period = picked.period == DayPeriod.am ? 'AM' : 'PM';
        _birthTimeController.text = '${hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')} $period';
      });
    }
  }

  void _snack(String m, {bool error = false}) => showAmToast(context, m, tone: error ? AmTone.danger : AmTone.success);

  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isUpdating = true);
    try {
      final updateData = <String, dynamic>{};
      if (_selectedBirthDate != null) updateData['date_of_birth'] = _selectedBirthDate!.toIso8601String();
      if (_birthTimeController.text.trim().isNotEmpty) updateData['time_of_birth'] = _birthTimeController.text.trim();
      if (_birthPlaceController.text.trim().isNotEmpty) updateData['place_of_birth'] = _birthPlaceController.text.trim();

      await _authService.updateUserProfile(updateData);
      await _authService.refreshCurrentUser();

      if (mounted) {
        _snack('Birth details updated');
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      final msg = ValidationPatterns.extractExceptionMessage(e.toString()) ?? 'Failed to update profile';
      if (mounted) _snack(msg, error: true);
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Future<void> _emailSupport() async {
    final uri = Uri(scheme: 'mailto', path: Config.supportEmail, query: 'subject=Account Update Request');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) showAmToast(context, 'Email: ${Config.supportEmail}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = _isAstrologer;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Birth details')),
      bottomNavigationBar: _isLoading
          ? null
          : AmDock(children: [
              locked
                  ? AmButton('Email ${Config.supportEmail}', kind: AmButtonKind.outline, icon: const Icon(Icons.mail_outline), onPressed: _emailSupport)
                  : AmButton('Save', loading: _isUpdating, onPressed: _updateProfile),
            ]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : Form(
              key: _formKey,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                AmField(
                  label: 'Date of birth',
                  controller: _birthDateController,
                  hint: 'Select date',
                  readOnly: true,
                  locked: locked,
                  onTap: _selectDate,
                  suffix: const Icon(Icons.calendar_today_outlined, size: 18, color: B.faint),
                ),
                const SizedBox(height: 14),
                AmField(
                  label: 'Time of birth',
                  controller: _birthTimeController,
                  hint: 'Select time',
                  readOnly: true,
                  locked: locked,
                  onTap: _selectTime,
                  suffix: const Icon(Icons.schedule, size: 18, color: B.faint),
                ),
                const SizedBox(height: 14),
                AmField(
                  label: 'Place of birth',
                  controller: _birthPlaceController,
                  hint: 'e.g. Ranchi, Jharkhand',
                  locked: locked,
                  textCapitalization: TextCapitalization.words,
                  prefix: const Icon(Icons.location_on_outlined, size: 18, color: B.faint),
                ),
                if (locked) ...[
                  const SizedBox(height: 16),
                  const AmNote('These details are locked for expert accounts. Contact support to change them.', icon: Icons.lock_outline, tone: AmTone.neutral),
                ],
              ]),
            ),
    );
  }
}
