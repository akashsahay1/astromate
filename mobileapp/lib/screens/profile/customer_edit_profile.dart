import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../common/widgets/google_places_address_field.dart';
import '../../common/utils/error_handler.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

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
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Wrap(children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take photo'), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    try {
      final img = await ImagePicker().pickImage(source: source, maxWidth: 1024, imageQuality: 85);
      if (img != null) setState(() => _photo = img);
    } catch (e) {
      if (mounted) _toast('Could not open the ${source == ImageSource.camera ? 'camera' : 'photo library'}');
    }
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(2000, 1, 1),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _dob = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _tob ?? const TimeOfDay(hour: 6, minute: 0));
    if (t != null) setState(() => _tob = t);
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));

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

  @override
  Widget build(BuildContext context) {
    final u = _auth.currentUser;
    final current = u?.profilePicture;
    final ImageProvider? avatar = _photo != null
        ? FileImage(File(_photo!.path))
        : (current != null && current.isNotEmpty ? NetworkImage(current) : null);
    Widget readOnly(String v) => TextField(
          controller: TextEditingController(text: v.isEmpty ? '—' : v),
          enabled: false,
          style: const TextStyle(color: AC.mute, fontSize: 14),
          decoration: AC.input().copyWith(fillColor: AC.sheet),
        );
    Widget picker(String text, bool empty, VoidCallback onTap, IconData icon) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: InputDecorator(
            decoration: AC.input(suffix: Icon(icon, size: 18, color: AC.mute)),
            child: Text(text, style: TextStyle(fontSize: 14, color: empty ? AC.mute : AC.ink)),
          ),
        );

    return AccountScaffold(title: 'Profile', children: [
      AccountPanel(children: [
        Row(children: [
          CircleAvatar(
            radius: 34,
            backgroundColor: AD.muted,
            backgroundImage: avatar,
            child: avatar == null ? DesignImage(_gender == 'female' ? 'female' : 'male', width: 68, height: 68) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Profile photo', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AC.accent)),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: _pickPhoto,
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: Text(_photo == null ? 'Change photo' : 'Photo selected'),
                style: OutlinedButton.styleFrom(foregroundColor: AC.accent, side: const BorderSide(color: AC.line)),
              ),
            ]),
          ),
        ]),
        AccountField(
          label: 'Full name',
          child: TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: AC.input(hint: 'Your name')),
        ),
        AccountField(
          label: 'Mobile number',
          hint: 'To change your mobile number, please contact support.',
          child: readOnly(u?.phone ?? ''),
        ),
        AccountField(
          label: 'Gender',
          child: AccountSegments(
            options: const ['male', 'female', 'other'],
            labels: const ['Male', 'Female', 'Other'],
            value: _gender,
            onChanged: (v) => setState(() => _gender = v),
          ),
        ),
        AccountField(
          label: 'Date of birth',
          child: picker(_dob == null ? 'DD/MM/YYYY' : DateFormat('dd/MM/yyyy').format(_dob!), _dob == null, _pickDate, Icons.calendar_today_outlined),
        ),
        AccountField(
          label: 'Birth time',
          child: picker(_tob == null ? '--:--' : _tob!.format(context), _tob == null, _pickTime, Icons.schedule),
        ),
        AccountField(
          label: 'Birth place',
          child: GooglePlacesAddressField(addressController: _place, label: '', hint: 'e.g. Ranchi, Jharkhand', restrictToCountry: false),
        ),
        AccountField(label: 'Email / Login ID', child: readOnly(u?.email ?? '')),
        AccountPrimaryButton('Update Profile', onPressed: _save, busy: _saving),
      ]),
    ]);
  }
}
