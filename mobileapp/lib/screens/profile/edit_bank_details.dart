import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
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

  bool _isLoading = true;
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

  Future<void> _loadUserData() async {
    try {
      final user = _authService.currentUser;
      if (user != null) {
        _accountHolderController.text = user.accountHolderName ?? '';
        _accountNumberController.text = user.accountNumber ?? '';
        _confirmAccountController.text = user.accountNumber ?? ''; // already-saved number needs no re-typing
        _bankNameController.text = user.bankName ?? '';
        _ifscController.text = user.ifscCode ?? '';
        _currentPanCardUrl = user.panCardUrl;
        _isAstrologer = user.isAstrologer || user.isPandit || user.isMerch; // pandits + sellers share the expert payout rules
        _isAdminVerified = user.isAdminVerified;
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _pickPanCardImage() async {
    try {
      final ImagePicker picker = ImagePicker();
      final ImageSource? source = await showAmSheet<ImageSource>(
        context,
        title: 'PAN card photo',
        child: (ctx) => AmGroup(children: [
          AmRow(icon: Icons.photo_camera_outlined, title: 'Take a photo', onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          AmRow(icon: Icons.photo_library_outlined, title: 'Choose from gallery', onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      );

      if (source != null) {
        final XFile? image = await picker.pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
        if (image != null) setState(() => _selectedPanCardImage = File(image.path));
      }
    } catch (e) {
      if (mounted) {
        showAmToast(context, 'Failed to pick PAN card image: ${e.toString()}', tone: AmTone.danger);
      }
    }
  }

  String _buildImageUrl(String imageUrl) {
    if (imageUrl.startsWith('http')) return imageUrl;
    final baseUrl = Config.baseUrlSync.replaceAll('/api', '');
    if (!imageUrl.startsWith('/')) imageUrl = '/$imageUrl';
    return baseUrl + imageUrl;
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
        : Image.network(_buildImageUrl(_currentPanCardUrl!), width: double.infinity, height: 150, fit: BoxFit.cover,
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
                        style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                  Icon(_isProfileLocked ? Icons.lock_outline : Icons.edit_outlined, size: 16, color: Colors.white),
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
      String errorMessage = 'Failed to update bank details';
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

  @override
  Widget build(BuildContext context) {
    final locked = _isProfileLocked;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Bank & PAN')),
      bottomNavigationBar: _isLoading || locked
          ? null
          : AmDock(children: [AmButton('Save bank details', loading: _isUpdating, onPressed: _isUpdating ? null : _updateProfile)]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : Form(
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
                      LengthLimitingTextInputFormatter(11),
                      FilteringTextInputFormatter.allow(ValidationPatterns.alphanumericUpperPattern),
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
                  const SizedBox(height: 20),
                  const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 8),
                    child: Text('PAN CARD PHOTO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
                  ),
                  _panCard(),
                ],
              ),
            ),
    );
  }
}
