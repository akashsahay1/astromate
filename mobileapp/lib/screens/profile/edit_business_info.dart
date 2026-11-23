import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../common/design/account_widgets.dart';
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Business details saved')));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ValidationPatterns.extractExceptionMessage(e.toString()) ?? 'Could not save. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: AccountScaffold(title: 'Business info', children: [
        AccountPanel(children: [
          AccountField(
            label: 'Business / shop name',
            hint: 'Shown to customers on your products',
            child: TextFormField(
              controller: _name,
              enabled: !_locked,
              textCapitalization: TextCapitalization.words,
              maxLength: 120,
              decoration: AC.input(hint: 'e.g. Shree Ganesh Handicrafts'),
              validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your business name' : null,
            ),
          ),
          AccountField(
            label: 'GST number (optional)',
            hint: 'Leave empty if your business is not GST registered',
            child: TextFormField(
              controller: _gst,
              enabled: !_locked,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [LengthLimitingTextInputFormatter(15)],
              decoration: AC.input(hint: '15-character GSTIN'),
              validator: (v) {
                final g = (v ?? '').trim().toUpperCase();
                return g.isEmpty || _gstPattern.hasMatch(g) ? null : 'Enter a valid 15-character GSTIN';
              },
            ),
          ),
          if (_locked)
            Text('Your seller account is approved. To change these details, email ${Config.supportEmail}.',
                style: const TextStyle(fontSize: 13, color: AC.mute))
          else
            AccountPrimaryButton('Save', busy: _busy, onPressed: _save),
        ]),
      ]),
    );
  }
}
