import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/widgets/google_places_address_field.dart';
import '../../config/config.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../auth/auth_kit.dart';

class EditAddressScreen extends StatefulWidget {
  const EditAddressScreen({super.key});

  @override
  State<EditAddressScreen> createState() => _EditAddressScreenState();
}

class _EditAddressScreenState extends State<EditAddressScreen> {
  late final AuthService _authService;
  final _formKey = GlobalKey<FormState>();

  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();
  final _countryController = TextEditingController();
  final _zipController = TextEditingController();

  bool _isUpdating = false;
  bool _isAstrologer = false;
  bool _isMerch = false; // sellers: required, editable until approved
  bool _expertLocked = false;
  bool _merchLocked = false;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _loadUserData();
  }

  @override
  void dispose() {
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _countryController.dispose();
    _zipController.dispose();
    super.dispose();
  }

  void _loadUserData() {
    final user = _authService.currentUser;
    if (user == null) return;
    _addressController.text = user.address ?? '';
    _cityController.text = user.city ?? '';
    _stateController.text = user.state ?? '';
    _countryController.text = user.country ?? '';
    _zipController.text = user.zip ?? '';
    _isAstrologer = user.isAstrologer || user.isPandit; // pandits share the expert profile rules
    _isMerch = user.isMerch;
    _merchLocked = user.isMerch && user.isAdminVerified;
    _expertLocked = _isAstrologer && user.isAdminVerified; // editable until approved, like sellers
  }

  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      // Every field, empty too, so a cleared field is saved as cleared
      final updateData = <String, dynamic>{
        'address': _addressController.text.trim(),
        'city': _cityController.text.trim(),
        'state': _stateController.text.trim(),
        'country': _countryController.text.trim(),
        'zip': _zipController.text.trim(),
      };

      await _authService.updateUserProfile(updateData);
      await _authService.refreshCurrentUser();

      if (mounted) {
        showAmToast(context, 'Address saved', tone: AmTone.success);
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) showAmToast(context, errorText(e, 'Failed to update address'), tone: AmTone.danger);
    } finally {
      if (mounted) {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  String? _required(String? v, String what) =>
      (_isAstrologer || _isMerch) && (v?.trim().isEmpty ?? true) ? '$what is required' : null;

  @override
  Widget build(BuildContext context) {
    final locked = _expertLocked || _merchLocked;
    const gap = SizedBox(height: 14);
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Your address')),
      bottomNavigationBar: AmDock(children: [
        locked
            ? AmButton('Email ${Config.supportEmail}', kind: AmButtonKind.outline, icon: const Icon(Icons.mail_outline), onPressed: () => emailSupport(context))
            : AmButton('Save address', loading: _isUpdating, onPressed: _updateProfile),
      ]),
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
          locked
              ? const AmNote('Your address is locked after approval. Contact support to change it.', icon: Icons.lock_outline, tone: AmTone.neutral)
              : AmNote(
                  _isAstrologer || _isMerch
                      ? 'Only our team sees your full address. Customers see your city.'
                      : 'Used for deliveries and bookings.',
                  tone: AmTone.neutral),
          const SizedBox(height: 16),
          if (locked)
            AmField(label: 'Address', controller: _addressController, locked: true)
          else
            // Places search fills the address and the fields below.
            GooglePlacesAddressField(
              addressController: _addressController,
              cityController: _cityController,
              stateController: _stateController,
              countryController: _countryController,
              zipController: _zipController,
              label: 'Search your area',
              hint: 'Start typing your area',
              maxLines: 1,
              validator: (v) => _required(v, 'Address'),
              restrictToCountry: true,
              countryCode: 'in',
            ),
          gap,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: AmField(label: 'City', controller: _cityController, locked: locked, textCapitalization: TextCapitalization.words, validator: (v) => _required(v, 'City'))),
            const SizedBox(width: 12),
            Expanded(
              child: AmField(
                label: 'PIN code',
                controller: _zipController,
                locked: locked,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                validator: (v) => _required(v, 'PIN code') ?? ((v ?? '').isEmpty || v!.length == 6 ? null : 'PIN code must be 6 digits'),
              ),
            ),
          ]),
          gap,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: AmField(label: 'State', controller: _stateController, locked: locked, textCapitalization: TextCapitalization.words, validator: (v) => _required(v, 'State'))),
            const SizedBox(width: 12),
            Expanded(child: AmField(label: 'Country', controller: _countryController, locked: locked, textCapitalization: TextCapitalization.words, validator: (v) => _required(v, 'Country'))),
          ]),
        ]),
      ),
    );
  }
}
