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
import '../auth/auth_kit.dart';
import '../../common/utils/format.dart' show absoluteUrl;
import '../auth/phone_code.dart' show changeContact;
import '../../services/service_locator.dart';

/// Customer "Edit Profile" in the client design (Lovable profile "edit" sheet): one form for
/// photo, name, gender and birth details. Mobile/email are login identities: shown read-only, Add / Change with a code.
class CustomerEditProfileScreen extends StatefulWidget {
  const CustomerEditProfileScreen({super.key});
  @override
  State<CustomerEditProfileScreen> createState() => _CustomerEditProfileScreenState();
}

class _CustomerEditProfileScreenState extends State<CustomerEditProfileScreen> {
  final _auth = getIt<AuthService>();
  final _name = TextEditingController();
  final _place = TextEditingController();
  // Read-only / picker fields: one controller each (made in build they leaked on every setState)
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _dobText = TextEditingController();
  final _tobText = TextEditingController();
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
    _setDob(u?.dateOfBirth);
    _setTob(_parseTime(u?.timeOfBirth));
    _showLogins();
  }

  @override
  void dispose() {
    for (final c in [_name, _place, _email, _phone, _dobText, _tobText]) {
      c.dispose();
    }
    super.dispose();
  }

  void _showLogins() {
    final u = _auth.currentUser;
    _email.text = (u?.email ?? '').isEmpty ? '—' : u!.email!;
    final phone = (u?.phone ?? '').replaceAll(RegExp(r'^\+?91(?=\d{10}$)'), '');
    _phone.text = phone.isEmpty ? '—' : phone;
  }

  void _setDob(DateTime? d) {
    _dob = d;
    _dobText.text = d == null ? '' : DateFormat('d MMM yyyy').format(d);
  }

  void _setTob(TimeOfDay? t) {
    _tob = t;
    _tobText.text = t == null ? '' : DateFormat('h:mm a').format(DateTime(2000, 1, 1, t.hour, t.minute));
  }

  /// Accepts "19:30" (sign-up, this screen) and "07:30 PM" (saved by an older app version).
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
    final source = await pickImageSource(context, 'Profile photo');
    if (source == null) return;
    try {
      final img = await ImagePicker().pickImage(source: source, maxWidth: 2048, imageQuality: 90);
      final cropped = img == null ? null : await cropProfilePhoto(img.path); // square crop with zoom
      if (cropped != null && mounted) setState(() => _photo = XFile(cropped));
    } catch (e) {
      if (mounted) _toast('Could not open the ${source == ImageSource.camera ? 'camera' : 'photo library'}');
    }
  }

  Future<void> _pickDate() async {
    final d = await showBirthDateSheet(context, initial: _dob);
    if (d != null && mounted) setState(() => _setDob(d));
  }

  Future<void> _pickTime() async {
    final t = await showBirthTimeSheet(context, initial: _tob);
    if (t != null && mounted) setState(() => _setTob(t));
  }

  void _toast(String m) => showAmToast(context, m);

  Future<void> _save() async {
    final nameError = nameProblem(_name.text);
    if (nameError != null) return _toast(nameError);
    setState(() => _saving = true);
    try {
      await _auth.updateUserProfile(
        {
          'full_name': _name.text.trim(),
          if (_gender != null) 'gender': _gender,
          if (_dob != null) 'date_of_birth': _dob!.toIso8601String(),
          if (_tob != null) 'time_of_birth': '${_tob!.hour.toString().padLeft(2, '0')}:${_tob!.minute.toString().padLeft(2, '0')}',
          'place_of_birth': _place.text.trim(), // empty clears it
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

  Future<void> _change(String channel) async {
    if (await changeContact(context, channel) && mounted) {
      setState(_showLogins); // currentUser was refreshed with the new number / email
      showAmToast(context, channel == 'email' ? 'Email updated' : 'Mobile number updated', tone: AmTone.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _auth.currentUser;
    final current = u?.profilePicture;
    final ImageProvider? avatar = _photo != null
        ? FileImage(File(_photo!.path))
        : (current != null && current.isNotEmpty ? NetworkImage(absoluteUrl(current)) : null);
    Widget picker(String label, TextEditingController c, VoidCallback onTap, IconData icon) => AmField(
          label: label,
          controller: c,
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
                    child: const Icon(Icons.photo_camera_outlined, size: 15, color: B.surface),
                  ),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 20),
        AmField(label: 'Full name', controller: _name, hint: 'Your name', textCapitalization: TextCapitalization.words),
        gap,
        AmField(
            label: 'Email',
            controller: _email,
            locked: true,
            helper: 'You can log in with this email. Changing it needs a code sent to the new email.',
            labelAction: TextButton(onPressed: () => _change('email'), child: Text((u?.email ?? '').isEmpty ? 'Add' : 'Change'))),
        gap,
        AmField(
            label: 'Mobile number',
            controller: _phone,
            locked: true,
            prefix: const AmPrefixText('+91'),
            helper: 'You can log in with this number. Changing it needs a code sent to the new number.',
            labelAction: TextButton(onPressed: () => _change('phone'), child: Text((u?.phone ?? '').isEmpty ? 'Add' : 'Change'))),
        gap,
        AmSegmented<String?>(
          options: const [('male', 'Male'), ('female', 'Female'), ('other', 'Other')],
          value: _gender,
          onChanged: (v) => setState(() => _gender = v),
        ),
        const SizedBox(height: 20),
        picker('Date of birth', _dobText, _pickDate, Icons.calendar_today_outlined),
        gap,
        picker('Time of birth', _tobText, _pickTime, Icons.schedule),
        gap,
        GooglePlacesAddressField(addressController: _place, label: 'Place of birth', hint: 'e.g. Ranchi, Jharkhand', restrictToCountry: false),
      ]),
    );
  }
}
