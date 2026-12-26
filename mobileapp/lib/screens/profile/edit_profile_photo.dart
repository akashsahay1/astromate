import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/format.dart' show absoluteUrl;
import '../../common/utils/photo_crop.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../auth/auth_kit.dart';

/// Profile-setup step for astrologers: the photo customers see. Same picker and square crop as the Profile tab.
class EditProfilePhotoScreen extends StatefulWidget {
  const EditProfilePhotoScreen({super.key});

  @override
  State<EditProfilePhotoScreen> createState() => _EditProfilePhotoScreenState();
}

class _EditProfilePhotoScreenState extends State<EditProfilePhotoScreen> {
  final _auth = getIt<AuthService>();
  File? _picked;
  bool _saving = false;

  static const double _size = 160;

  Future<void> _pick() async {
    final source = await pickImageSource(context, 'Profile photo');
    if (source == null) return;
    try {
      final image = await ImagePicker().pickImage(source: source, maxWidth: 2048, maxHeight: 2048, imageQuality: 90);
      final cropped = image == null ? null : await cropProfilePhoto(image.path);
      if (cropped != null && mounted) setState(() => _picked = File(cropped));
    } catch (_) {
      if (mounted) showAmToast(context, 'Could not open the ${source == ImageSource.camera ? 'camera' : 'photo library'}', tone: AmTone.danger);
    }
  }

  Future<void> _save() async {
    final file = _picked;
    if (file == null) return _pick();
    setState(() => _saving = true);
    try {
      await _auth.updateUserProfile({}, profileImagePath: file.path);
      await _auth.refreshCurrentUser();
      if (!mounted) return;
      showAmToast(context, 'Profile photo saved', tone: AmTone.success);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showAmToast(context, errorText(e, 'Failed to save the photo'), tone: AmTone.danger);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _auth.currentUser?.profilePicture ?? '';
    final Widget image = _picked != null
        ? Image.file(_picked!, width: _size, height: _size, fit: BoxFit.cover)
        : current.isNotEmpty
            ? netImage(absoluteUrl(current), width: _size, height: _size, fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const _Empty())
            : const _Empty();
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Profile photo')),
      bottomNavigationBar: AmDock(children: [
        AmButton(_picked != null ? 'Save' : current.isNotEmpty ? 'Change photo' : 'Choose photo', loading: _saving, onPressed: _save),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        children: [
          Center(
            child: Semantics(
              button: true,
              label: 'Choose profile photo',
              child: GestureDetector(
                onTap: _saving ? null : _pick,
                child: ClipOval(child: SizedBox(width: _size, height: _size, child: image)),
              ),
            ),
          ),
          if (_picked != null) ...[
            const SizedBox(height: 8),
            Center(child: TextButton(onPressed: _saving ? null : _pick, child: const Text('Choose another'))),
          ],
          const SizedBox(height: 20),
          const AmNote('Use a clear, recent photo of your face. Customers see it on your profile before they consult you.',
              icon: Icons.photo_camera_outlined, tone: AmTone.neutral),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) => Container(
        color: B.surface,
        alignment: Alignment.center,
        child: const Icon(Icons.add_a_photo_outlined, size: 44, color: B.mute),
      );
}
