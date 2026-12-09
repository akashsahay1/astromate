import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../auth/auth_kit.dart';
import '../../common/utils/format.dart' show absoluteUrl;
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/validation_patterns.dart';
import '../../config/config.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

class EditBankDetailsScreen extends StatefulWidget {
  const EditBankDetailsScreen({super.key});

  @override
  State<EditBankDetailsScreen> createState() => _EditBankDetailsScreenState();
}

class _EditBankDetailsScreenState extends State<EditBankDetailsScreen> {
  late final AuthService _authService;
  final _formKey = GlobalKey<FormState>();

  final _accountHolderController = TextEditingController();
  final _accountNumberController = TextEditingController();
  final _confirmAccountController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _ifscController = TextEditingController();

  File? _selectedPanCardImage;
  String? _currentPanCardUrl;

  bool _isUpdating = false;
  bool _isAstrologer = false;
  bool _isAdminVerified = false; // Admin has approved the profile

  /// Check if profile is locked (astrologer approved by admin)
  bool get _isProfileLocked {
    return _isAstrologer && _isAdminVerified;
  }

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _loadUserData();
  }

  @override
  void dispose() {
    _accountHolderController.dispose();
    _accountNumberController.dispose();
    _confirmAccountController.dispose();
    _bankNameController.dispose();
    _ifscController.dispose();
    super.dispose();
  }

  void _loadUserData() {
    final user = _authService.currentUser;
    if (user == null) return;
    _accountHolderController.text = user.accountHolderName ?? '';
    _accountNumberController.text = user.accountNumber ?? '';
    _confirmAccountController.text = user.accountNumber ?? ''; // already-saved number needs no re-typing
    _bankNameController.text = user.bankName ?? '';
    _ifscController.text = user.ifscCode ?? '';
    _currentPanCardUrl = user.panCardUrl;
    _isAstrologer = user.isAstrologer || user.isPandit || user.isMerch; // pandits + sellers share the expert payout rules
    _isAdminVerified = user.isAdminVerified;
  }

  Future<void> _pickPanCardImage() async {
    final source = await pickImageSource(context, 'PAN card photo');
    if (source == null) return;
    try {
      final image = await ImagePicker().pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
      if (image != null && mounted) setState(() => _selectedPanCardImage = File(image.path));
    } catch (_) {
      if (mounted) showAmToast(context, 'Could not open the ${source == ImageSource.camera ? 'camera' : 'photo library'}', tone: AmTone.danger);
    }
  }

  Widget _buildPanCardPlaceholder() {
    return Container(
      height: 130,
      decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard - 6), border: Border.all(color: B.line, width: 1.5)),
      child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.add_a_photo_outlined, size: 28, color: B.mute),
        SizedBox(height: 8),
        Text('Add PAN card photo', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: B.ink)),
        SizedBox(height: 2),
        Text('A clear photo of the front', style: TextStyle(fontSize: 12, color: B.mute)),
      ]),
    );
  }

  Widget _panCard() {
    final hasImage = _selectedPanCardImage != null || (_currentPanCardUrl?.isNotEmpty == true);
    if (!hasImage) return GestureDetector(onTap: _isProfileLocked ? null : _pickPanCardImage, child: _buildPanCardPlaceholder());
    final img = _selectedPanCardImage != null
        ? Image.file(_selectedPanCardImage!, width: double.infinity, height: 150, fit: BoxFit.cover)
        : Image.network(absoluteUrl(_currentPanCardUrl!), width: double.infinity, height: 150, fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(height: 150, color: B.fill, child: const Icon(Icons.credit_card, color: B.mute, size: 36)));
    return Semantics(
      button: !_isProfileLocked,
      label: 'PAN card photo',
      child: GestureDetector(
        onTap: _isProfileLocked ? null : _pickPanCardImage,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(B.rCard - 6),
          child: Stack(children: [
            img,
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                color: B.ink.withValues(alpha: 0.6),
                child: Row(children: [
                  Expanded(
                    child: Text(_selectedPanCardImage != null ? 'PAN card · new photo' : 'PAN card · uploaded',
                        style: const TextStyle(color: B.surface, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                  Icon(_isProfileLocked ? Icons.lock_outline : Icons.edit_outlined, size: 16, color: B.surface),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      final updateData = <String, dynamic>{
        'account_holder_name': _accountHolderController.text.trim(),
        'account_number': _accountNumberController.text.trim(),
        'bank_name': _bankNameController.text.trim(),
        'ifsc_code': _ifscController.text.trim().toUpperCase(),
      };

      await _authService.updateUserProfile(
        updateData,
        panCardImagePath: _selectedPanCardImage?.path,
      );
      await _authService.refreshCurrentUser();

      if (mounted) {
        showAmToast(context, 'Bank details saved', tone: AmTone.success);
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) showAmToast(context, errorText(e, 'Failed to update bank details'), tone: AmTone.danger);
    } finally {
      if (mounted) {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = _isProfileLocked;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Bank & PAN')),
      bottomNavigationBar: locked
          ? null
          : AmDock(children: [AmButton('Save bank details', loading: _isUpdating, onPressed: _isUpdating ? null : _updateProfile)]),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (locked) ...[
              AmNote('Bank and PAN are locked after approval. Contact support to change them: ${Config.supportEmail}', icon: Icons.lock_outline, tone: AmTone.neutral),
              const SizedBox(height: 16),
            ] else if (_isAstrologer && !_isAdminVerified) ...[
              const AmNote("You can fill in missing details. Submitted details can't be changed while under review."),
              const SizedBox(height: 16),
            ],
            AmField(
              label: 'Account holder name',
              controller: _accountHolderController,
              locked: locked,
              textCapitalization: TextCapitalization.words,
              hint: 'As on your bank account',
              validator: (value) => (value?.trim().isEmpty ?? true) ? 'Account holder name is required' : null,
            ),
            const SizedBox(height: 14),
            AmField(
              label: 'Account number',
              controller: _accountNumberController,
              locked: locked,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              hint: '9 to 18 digits',
              validator: (value) {
                if (value?.trim().isEmpty ?? true) return 'Account number is required';
                if (value!.length < 9 || value.length > 18) return 'Please enter a valid account number';
                return null;
              },
            ),
            if (!locked) ...[
              const SizedBox(height: 14),
              AmField(
                label: 'Confirm account number',
                controller: _confirmAccountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                hint: 'Type it again',
                validator: (value) => value?.trim() != _accountNumberController.text.trim() ? 'Account numbers do not match' : null,
              ),
            ],
            const SizedBox(height: 14),
            AmField(
              label: 'IFSC code',
              controller: _ifscController,
              locked: locked,
              textCapitalization: TextCapitalization.characters,
              hint: 'e.g. SBIN0001234',
              inputFormatters: [
                // Upper-case first: pasted "sbin0001234" was silently dropped by the A-Z filter
                TextInputFormatter.withFunction((_, v) => v.copyWith(text: v.text.toUpperCase())),
                FilteringTextInputFormatter.allow(ValidationPatterns.alphanumericUpperPattern),
                LengthLimitingTextInputFormatter(11),
              ],
              validator: (value) {
                if (value?.trim().isEmpty ?? true) return 'IFSC code is required';
                if (!ValidationPatterns.isValidIfsc(value!)) return 'Please enter a valid IFSC code (e.g., SBIN0001234)';
                return null;
              },
            ),
            const SizedBox(height: 14),
            AmField(
              label: 'Bank name',
              controller: _bankNameController,
              locked: locked,
              textCapitalization: TextCapitalization.words,
              hint: 'e.g. State Bank of India',
              validator: (value) => (value?.trim().isEmpty ?? true) ? 'Bank name is required' : null,
            ),
            overline('PAN card photo'),
            _panCard(),
          ],
        ),
      ),
    );
  }
}
