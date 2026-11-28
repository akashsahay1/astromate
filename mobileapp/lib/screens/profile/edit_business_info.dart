import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/validation_patterns.dart';
import '../../config/config.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// Seller (merch) business details: business name + optional GST number. Read-only once the admin approves the seller.
class EditBusinessInfoScreen extends StatefulWidget {
  const EditBusinessInfoScreen({super.key});

  @override
  State<EditBusinessInfoScreen> createState() => _EditBusinessInfoScreenState();
}

class _EditBusinessInfoScreenState extends State<EditBusinessInfoScreen> {
  final _auth = getIt<AuthService>();
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: _auth.currentUser?.businessName ?? '');
  late final _gst = TextEditingController(text: _auth.currentUser?.gstNumber ?? '');
  late final bool _locked = _auth.currentUser?.isAdminVerified ?? false;
  bool _busy = false;

  // 15-char GSTIN: 2-digit state, PAN, entity, Z, checksum
  static final _gstPattern = RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');

  @override
  void dispose() {
    _name.dispose();
    _gst.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await _auth.updateUserProfile({'business_name': _name.text.trim(), 'gst_number': _gst.text.trim().toUpperCase()});
      await _auth.refreshCurrentUser();
      if (!mounted) return;
      showAmToast(context, 'Business details saved');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showAmToast(context, ValidationPatterns.extractExceptionMessage(e.toString()) ?? 'Could not save. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Business details')),
      bottomNavigationBar: _locked ? null : AmDock(children: [AmButton('Save', loading: _busy, onPressed: _save)]),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
          AmField(
            label: 'Shop or business name',
            controller: _name,
            locked: _locked,
            hint: 'e.g. Shree Ganesh Handicrafts',
            helper: 'Shown to customers on your products',
            textCapitalization: TextCapitalization.words,
            maxLength: 120,
            validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your business name' : null,
          ),
          const SizedBox(height: 14),
          AmField(
            label: 'GST number (optional)',
            controller: _gst,
            locked: _locked,
            hint: '15-character GSTIN',
            helper: 'Shown on customer invoices. Leave empty if you are not GST registered.',
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [LengthLimitingTextInputFormatter(15)],
            validator: (v) {
              final g = (v ?? '').trim().toUpperCase();
              return g.isEmpty || _gstPattern.hasMatch(g) ? null : 'Enter a valid 15-character GSTIN';
            },
          ),
          const SizedBox(height: 16),
          _locked
              ? AmNote('Your seller account is approved. To change these details, email ${Config.supportEmail}.', icon: Icons.lock_outline, tone: AmTone.neutral)
              : const AmNote('Changes go to our team for review.', icon: Icons.schedule),
        ]),
      ),
    );
  }
}
