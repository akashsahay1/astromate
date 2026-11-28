import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/validation_patterns.dart';
import '../../common/widgets/google_places_address_field.dart';
import '../../config/config.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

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

  bool _isLoading = true;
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

  Future<void> _loadUserData() async {
    try {
      final user = _authService.currentUser;
      if (user != null) {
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
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      final updateData = <String, dynamic>{};

      if (_addressController.text.trim().isNotEmpty) {
        updateData['address'] = _addressController.text.trim();
      }
      if (_cityController.text.trim().isNotEmpty) {
        updateData['city'] = _cityController.text.trim();
      }
      if (_stateController.text.trim().isNotEmpty) {
        updateData['state'] = _stateController.text.trim();
      }
      if (_countryController.text.trim().isNotEmpty) {
        updateData['country'] = _countryController.text.trim();
      }
      if (_zipController.text.trim().isNotEmpty) {
        updateData['zip'] = _zipController.text.trim();
      }

      await _authService.updateUserProfile(updateData);
      await _authService.refreshCurrentUser();

      if (mounted) {
        showAmToast(context, 'Address saved', tone: AmTone.success);
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      String errorMessage = 'Failed to update address';
      final errorString = e.toString();
      final extractedMessage = ValidationPatterns.extractExceptionMessage(errorString);
      if (extractedMessage != null) {
        errorMessage = extractedMessage;
      }

      if (mounted) {
        showAmToast(context, errorMessage, tone: AmTone.danger);
      }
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
    final locked = _expertLocked || _merchLocked;
    const gap = SizedBox(height: 14);
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Your address')),
      bottomNavigationBar: _isLoading
          ? null
          : AmDock(children: [
              locked
                  ? AmButton('Email ${Config.supportEmail}', kind: AmButtonKind.outline, icon: const Icon(Icons.mail_outline), onPressed: _emailSupport)
                  : AmButton('Save address', loading: _isUpdating, onPressed: _updateProfile),
            ]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : Form(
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
                else ...[
                  const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 6),
                    child: Text('Search your area', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: B.ink2)),
                  ),
                  // Places search fills the address and the fields below.
                  GooglePlacesAddressField(
                    addressController: _addressController,
                    cityController: _cityController,
                    stateController: _stateController,
                    countryController: _countryController,
                    zipController: _zipController,
                    label: '',
                    hint: 'Start typing your area',
                    maxLines: 1,
                    validator: (v) => _required(v, 'Address'),
                    restrictToCountry: true,
                    countryCode: 'in',
                  ),
                ],
                gap,
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: AmField(label: 'City', controller: _cityController, locked: locked, textCapitalization: TextCapitalization.words, validator: (v) => _required(v, 'City'))),
                  const SizedBox(width: 12),
                  Expanded(child: AmField(label: 'PIN code', controller: _zipController, locked: locked, keyboardType: TextInputType.number, validator: (v) => _required(v, 'PIN code'))),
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
