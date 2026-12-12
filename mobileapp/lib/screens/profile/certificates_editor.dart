import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/error_handler.dart';
import '../../common/utils/format.dart' show absoluteUrl;
import '../../services/api/user_api_service.dart';
import '../../services/service_locator.dart';
import '../auth/auth_kit.dart';
import '../consultation/chat.dart' show ChatPhoto;

/// The expert's certificates (name + photo), shown to customers on their profile.
/// Saved straight away (not with the screen's Save); the server locks them like the rest of the profile.
class CertificatesEditor extends StatefulWidget {
  const CertificatesEditor({super.key});

  @override
  State<CertificatesEditor> createState() => _CertificatesEditorState();
}

class _CertificatesEditorState extends State<CertificatesEditor> {
  final _api = getIt<UserApiService>();
  List<Map<String, dynamic>> _items = const [];
  bool _locked = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await _api.getCertificates();
      if (mounted) {
        setState(() {
          _items = r.items;
          _locked = r.locked;
          _loading = false;
        });
      }
    } on ApiException {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    final added = await showAmSheet<bool>(context, title: 'Add certificate', child: (_) => const _AddCertificateSheet());
    if (added == true) await _load();
  }

  Future<void> _remove(Map<String, dynamic> c) async {
    if (!await amConfirm(context, title: 'Remove certificate?', message: c['name']?.toString(), confirm: 'Remove', destructive: true)) return;
    try {
      await _api.deleteCertificate(c['id'].toString());
      await _load();
    } on ApiException catch (e) {
      if (mounted) showAmToast(context, e.message, tone: AmTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      overline('Certificates · optional'),
      if (_loading)
        const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator(color: B.red, strokeWidth: 2)))
      else ...[
        for (final c in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              GestureDetector(
                onTap: () => ChatPhoto.openFull(context, absoluteUrl(c['url'].toString())),
                child: ClipRRect(borderRadius: BorderRadius.circular(8), child: netImage(absoluteUrl(c['url'].toString()), width: 56, height: 44, fit: BoxFit.cover)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(c['name'].toString(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: B.ink))),
              if (!_locked) IconButton(tooltip: 'Remove ${c['name']}', onPressed: () => _remove(c), icon: const Icon(Icons.close, color: B.mute, size: 20)),
            ]),
          ),
        if (_items.isEmpty && _locked) const Text('None added', style: TextStyle(fontSize: 13, color: B.mute)),
        if (!_locked)
          AmButton('Add certificate', kind: AmButtonKind.outline, icon: const Icon(Icons.add, size: 18), onPressed: _add),
      ],
    ]);
  }
}

class _AddCertificateSheet extends StatefulWidget {
  const _AddCertificateSheet();

  @override
  State<_AddCertificateSheet> createState() => _AddCertificateSheetState();
}

class _AddCertificateSheetState extends State<_AddCertificateSheet> {
  final _name = TextEditingController();
  String? _path;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final source = await pickImageSource(context, 'Certificate photo');
    if (source == null) return;
    final img = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
    if (img != null && mounted) setState(() => _path = img.path);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2 || _path == null) {
      showAmToast(context, 'Add the certificate name and a photo', tone: AmTone.danger);
      return;
    }
    setState(() => _saving = true);
    try {
      await getIt<UserApiService>().addCertificate(name, _path!);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAmToast(context, e.message, tone: AmTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AmField(label: 'Certificate name', controller: _name, hint: 'e.g. Jyotish Visharad, Bharatiya Vidya Bhavan', textCapitalization: TextCapitalization.words),
        const SizedBox(height: 12),
        if (_path != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(_path!), height: 160, fit: BoxFit.cover)),
          ),
        AmButton(_path == null ? 'Add photo' : 'Change photo', kind: AmButtonKind.outline, icon: const Icon(Icons.photo_camera_outlined, size: 18), onPressed: _saving ? null : _pick),
        const SizedBox(height: 10),
        AmButton('Save certificate', loading: _saving, onPressed: _saving ? null : _save),
      ]),
    );
  }
}
