import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../../common/utils/photo_crop.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/design/brand.dart';
import '../../common/widgets/google_places_address_field.dart';
import '../../common/utils/error_handler.dart';
import '../../services/auth/auth_service.dart';
import '../auth/phone_code.dart' show changeMobileNumber;
import '../../services/service_locator.dart';
import 'edit_birth_info.dart' show showBirthDateSheet, showBirthTimeSheet;

/// Customer "Edit Profile" in the client design (Lovable profile "edit" sheet): one form for
/// photo, name, gender and birth details. Mobile/email are shown read-only (they are login identities).
class CustomerEditProfileScreen extends StatefulWidget {
  const CustomerEditProfileScreen({super.key});
  @override
  State<CustomerEditProfileScreen> createState() => _CustomerEditProfileScreenState();
}

class _CustomerEditProfileScreenState extends State<CustomerEditProfileScreen> {
  final _auth = getIt<AuthService>();
  final _name = TextEditingController();
  final _place = TextEditingController();
  String? _gender;
  DateTime? _dob;
  TimeOfDay? _tob;
  XFile? _photo;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final u = _auth.currentUser;
    _name.text = u?.name ?? '';
    _place.text = u?.placeOfBirth ?? '';
    _gender = (u?.gender ?? '').isEmpty ? null : u!.gender!.toLowerCase();
    _dob = u?.dateOfBirth;
    _tob = _parseTime(u?.timeOfBirth);
  }

  @override
  void dispose() {
    _name.dispose();
    _place.dispose();
    super.dispose();
  }

  /// Accepts "19:30" (signup) and "07:30 PM" (older edit screen).
  static TimeOfDay? _parseTime(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])?').firstMatch(s.trim());
    if (m == null) return null;
    var h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    final p = m.group(3)?.toUpperCase();
    if (p == 'PM' && h != 12) h += 12;
    if (p == 'AM' && h == 12) h = 0;
    return TimeOfDay(hour: h % 24, minute: min);
  }

  Future<void> _pickPhoto() async {
    final source = await showAmSheet<ImageSource>(
      context,
      title: 'Profile photo',
      child: (c) => AmGroup(children: [
        AmRow(icon: Icons.photo_camera_outlined, title: 'Take photo', onTap: () => Navigator.pop(c, ImageSource.camera)),
        AmRow(icon: Icons.photo_library_outlined, title: 'Choose from gallery', onTap: () => Navigator.pop(c, ImageSource.gallery)),
      ]),
    );
    if (source == null) return;
    try {
      final img = await ImagePicker().pickImage(source: source, maxWidth: 2048, imageQuality: 90);
      final cropped = img == null ? null : await cropProfilePhoto(img.path); // square crop with zoom
      if (cropped != null) setState(() => _photo = XFile(cropped));
    } catch (e) {
      if (mounted) _toast('Could not open the ${source == ImageSource.camera ? 'camera' : 'photo library'}');
    }
  }

  Future<void> _pickDate() async {
    final d = await showBirthDateSheet(context, initial: _dob);
    if (d != null) setState(() => _dob = d);
  }

  Future<void> _pickTime() async {
    final t = await showBirthTimeSheet(context, initial: _tob);
    if (t != null) setState(() => _tob = t);
  }

  void _toast(String m) => showAmToast(context, m);

  Future<void> _save() async {
    if (_name.text.trim().length < 2) return _toast('Please enter your full name');
    setState(() => _saving = true);
    try {
      await _auth.updateUserProfile(
        {
          'full_name': _name.text.trim(),
          if (_gender != null) 'gender': _gender,
          if (_dob != null) 'date_of_birth': _dob!.toIso8601String(),
          if (_tob != null) 'time_of_birth': '${_tob!.hour.toString().padLeft(2, '0')}:${_tob!.minute.toString().padLeft(2, '0')}',
          if (_place.text.trim().isNotEmpty) 'place_of_birth': _place.text.trim(),
        },
        profileImagePath: _photo?.path,
      );
      await _auth.refreshCurrentUser();
      if (!mounted) return;
      _toast('Profile updated');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ErrorHandler.showError(context, ErrorHandler.handleError(e, context: 'profile-update'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePhone() async {
    if (await changeMobileNumber(context) && mounted) {
      setState(() {}); // currentUser was refreshed with the new number
      showAmToast(context, 'Mobile number updated', tone: AmTone.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _auth.currentUser;
    final current = u?.profilePicture;
    final ImageProvider? avatar = _photo != null
        ? FileImage(File(_photo!.path))
        : (current != null && current.isNotEmpty ? NetworkImage(current) : null);
    Widget field(String label, String v, {String? helper, Widget? prefix, Widget? labelAction}) => AmField(
          label: label,
          controller: TextEditingController(text: v.isEmpty ? '—' : v),
          locked: true,
          helper: helper,
          prefix: prefix,
          labelAction: labelAction,
        );
    Widget picker(String label, String? text, VoidCallback onTap, IconData icon) => AmField(
          label: label,
          controller: TextEditingController(text: text ?? ''),
          hint: 'Select',
          readOnly: true,
          onTap: onTap,
          suffix: Icon(icon, size: 18, color: B.faint),
        );
    const gap = SizedBox(height: 14);

    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Edit profile')),
      bottomNavigationBar: AmDock(children: [AmButton('Save changes', loading: _saving, onPressed: _save)]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Center(
          child: Semantics(
            button: true,
            label: 'Change profile photo',
            child: GestureDetector(
              onTap: _pickPhoto,
              child: Stack(clipBehavior: Clip.none, children: [
                CircleAvatar(
                  radius: 44,
                  backgroundColor: B.yellow100,
                  backgroundImage: avatar,
                  child: avatar == null ? ClipOval(child: DesignImage(_gender == 'female' ? 'female' : 'male', width: 88, height: 88)) : null,
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(color: B.ink, shape: BoxShape.circle, border: Border.all(color: B.bg, width: 2)),
                    child: const Icon(Icons.photo_camera_outlined, size: 15, color: Colors.white),
                  ),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 20),
        AmField(label: 'Full name', controller: _name, hint: 'Your name', textCapitalization: TextCapitalization.words),
        gap,
        field('Email', u?.email ?? '', helper: 'Your login email. Contact support to change it.'),
        gap,
        field('Mobile number', (u?.phone ?? '').replaceAll(RegExp(r'^\+?91(?=\d{10}$)'), ''),
            prefix: const AmPrefixText('+91'),
            helper: 'Your login number. Changing it needs a code sent to the new number.',
            labelAction: TextButton(onPressed: _changePhone, child: Text((u?.phone ?? '').isEmpty ? 'Add' : 'Change'))),
        gap,
        AmSegmented<String?>(
          options: const [('male', 'Male'), ('female', 'Female'), ('other', 'Other')],
          value: _gender,
          onChanged: (v) => setState(() => _gender = v),
        ),
        const SizedBox(height: 20),
        picker('Date of birth', _dob == null ? null : DateFormat('d MMM yyyy').format(_dob!), _pickDate, Icons.calendar_today_outlined),
        gap,
        picker('Time of birth', _tob?.format(context), _pickTime, Icons.schedule),
        gap,
        const Padding(
          padding: EdgeInsets.only(left: 2, bottom: 6),
          child: Text('Place of birth', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: B.ink2)),
        ),
        GooglePlacesAddressField(addressController: _place, label: '', hint: 'e.g. Ranchi, Jharkhand', restrictToCountry: false),
      ]),
    );
  }
}
