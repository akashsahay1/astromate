import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/validation_patterns.dart';
import '../../config/config.dart';
import '../../services/auth/auth_service.dart';
import '../auth/phone_code.dart' show changeMobileNumber;
import '../../services/service_locator.dart';

class EditPersonalInfoScreen extends StatefulWidget {
  const EditPersonalInfoScreen({super.key});

  @override
  State<EditPersonalInfoScreen> createState() => _EditPersonalInfoScreenState();
}

class _EditPersonalInfoScreenState extends State<EditPersonalInfoScreen> {
  late final AuthService _authService;
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  String _originalUsername = '';
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _isLoading = true;
  bool _isUpdating = false;
  bool _isAstrologer = false;
  bool _isMerch = false; // sellers must give a phone number
  bool _isAdminVerified = false;  // Admin has approved the profile
  String _originalEmail = '';  // Track original email to detect changes
  bool _isEmailVerified = false;
  bool _isPhoneVerified = false;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _loadUserData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    try {
      final user = _authService.currentUser;
      if (user != null) {
        _nameController.text = user.name;
        _originalUsername = user.username ?? '';
        _usernameController.text = _originalUsername;
        _emailController.text = user.email ?? '';
        _originalEmail = user.email ?? '';  // Store original for comparison
        // Strip +91 prefix for display (field expects 10 digits only)
        _phoneController.text = (user.phone ?? '').replaceAll(RegExp(r'^\+?91'), '');
        _isAstrologer = user.isAstrologer || user.isPandit; // pandits share the expert profile rules
        _isMerch = user.isMerch;
        _isAdminVerified = user.isAdminVerified;  // Admin has approved
        _isEmailVerified = user.isEmailOtpVerified;
        _isPhoneVerified = user.isPhoneOtpVerified;
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  /// Check if profile is locked (astrologer approved by admin)
  /// Profile is editable while pending admin approval
  bool get _isProfileLocked {
    // Only lock profile after admin has approved
    return _isAstrologer && _isAdminVerified;
  }

  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      final navigator = Navigator.of(context);

      // Check if email needs verification (new or changed email)
      final currentEmail = _emailController.text.trim();
      final emailChanged = currentEmail.isNotEmpty &&
          currentEmail.toLowerCase() != _originalEmail.toLowerCase();

      // Experts need a verified email for approval; someone who signed up with email never verified it yet
      final needsVerification = !_isProfileLocked && (emailChanged || (_isAstrologer && !_isEmailVerified && currentEmail.isNotEmpty));

      if (needsVerification) {
        // Email was added, changed or never verified - verify via OTP
        final result = await _authService.sendUnifiedOTP(
          identifier: currentEmail,
          authType: 'email',
        );

        if (!result['success']) {
          _toast(result['error'] ?? 'Failed to send OTP', isError: true);
          return;
        }

        _toast('OTP sent to $currentEmail', isError: false);

        if (!mounted) return;

        // Navigate to OTP verification screen
        final verified = await Navigator.pushNamed(
          context,
          '/otp-verification',
          arguments: {
            'purpose': 'email_verification',
            'identifier': currentEmail,
            'auth_type': 'email',
            'otp_sent_to': currentEmail,
            'full_name': _nameController.text.trim(),
          },
        );

        // If verification failed or cancelled, don't proceed
        if (verified != true) {
          if (mounted) {
            _toast('Email verification cancelled', isError: true);
          }
          return;
        }
      }

      // Now update the profile (email is verified if it was changed)
      // Approved experts: name, email and phone are locked; only send what they can still change.
      final updateData = <String, dynamic>{
        if (!_isProfileLocked) 'full_name': _nameController.text.trim(),
      };

      // Only include email if it hasn't changed (already saved during verification)
      // or if it's the same as before
      if (!_isProfileLocked && !needsVerification && currentEmail.isNotEmpty) {
        updateData['email_address'] = currentEmail;
      }

      if (!_isProfileLocked && _phoneController.text.trim().isNotEmpty) {
        updateData['phone_number'] = _phoneController.text.trim();
      }
      if (_isAstrologer && _usernameController.text.trim() != _originalUsername) {
        updateData['username'] = _usernameController.text.trim();
      }

      if (updateData.isEmpty) {
        navigator.pop(false); // nothing editable changed
        return;
      }
      await _authService.updateUserProfile(updateData);
      await _authService.refreshCurrentUser();

      if (!mounted) return;
      showAmToast(context, needsVerification ? 'Email verified and profile saved' : 'Profile saved', tone: AmTone.success);
      navigator.pop(true); // Return true to indicate success
    } catch (e) {
      String errorMessage = 'Failed to update profile';
      final errorString = e.toString();
      final extractedMessage = ValidationPatterns.extractExceptionMessage(errorString);
      if (extractedMessage != null) {
        errorMessage = extractedMessage;
      }

      if (!mounted) return;
      if (mounted) showAmToast(context, errorMessage, tone: AmTone.danger);
    } finally {
      if (mounted) {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  void _toast(String message, {bool isError = false}) {
    showAmToast(context, message, tone: isError ? AmTone.danger : AmTone.success);
  }

  Future<void> _emailSupport() async {
    final emailUri = Uri(scheme: 'mailto', path: Config.supportEmail, query: 'subject=Account Update Request');
    if (await canLaunchUrl(emailUri)) {
      await launchUrl(emailUri);
    } else {
      if (!mounted) return;
      if (mounted) showAmToast(context, 'Email: ${Config.supportEmail}');
    }
  }

  static const _gap = SizedBox(height: 16);

  Future<void> _changePhone() async {
    if (await changeMobileNumber(context) && mounted) {
      final u = getIt<AuthService>().currentUser;
      setState(() {
        _phoneController.text = (u?.phone ?? '').replaceAll(RegExp(r'^\+?91'), '');
        _isPhoneVerified = true;
      });
      showAmToast(context, 'Mobile number updated', tone: AmTone.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = _isProfileLocked;
    final phoneLocked = locked || (_isAstrologer && _isPhoneVerified); // verified login number
    final emailVerified = _isEmailVerified &&
        _originalEmail.isNotEmpty &&
        _emailController.text.trim().toLowerCase() == _originalEmail.toLowerCase();
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Personal details')),
      bottomNavigationBar: _isLoading
          ? null
          : AmDock(children: [AmButton('Save', loading: _isUpdating, onPressed: _updateProfile)]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AmField(
                      label: 'Full name',
                      controller: _nameController,
                      locked: locked,
                      textCapitalization: TextCapitalization.words,
                      helper: locked ? 'Locked after approval. Contact support to change.' : null,
                      validator: locked
                          ? null
                          : (value) {
                              if (value == null || value.trim().isEmpty) return 'Please enter your name';
                              if (value.trim().length < 2) return 'Name must be at least 2 characters';
                              return null;
                            },
                    ),
                    _gap,

                    // Username: the short public name customers see; editable even after approval
                    if (_isAstrologer) ...[
                      AmField(
                        label: 'Username',
                        controller: _usernameController,
                        prefix: const Text('@', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: B.mute)),
                        hint: 'yourname',
                        helper: 'Shown to customers. Letters, numbers, dot or underscore.',
                        validator: (value) {
                          final v = value?.trim() ?? '';
                          if (!RegExp(r'^[A-Za-z][A-Za-z0-9._]{2,14}$').hasMatch(v) || RegExp(r'[._]{2}|[._]$').hasMatch(v)) {
                            return '3–15 letters, numbers, dot or underscore; start with a letter';
                          }
                          return null;
                        },
                      ),
                      _gap,
                    ],

                    // Email (editable while pending admin approval)
                    AmField(
                      label: 'Email',
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      locked: locked,
                      onChanged: (_) => setState(() {}), // refresh the verified badge
                      suffix: emailVerified ? const AmBadge('✓ Verified', tone: AmTone.success) : null,
                      helper: locked
                          ? '${emailVerified ? 'Verified. ' : ''}Locked after approval. Contact support to change.'
                          : null,
                      validator: locked
                          ? null
                          : (value) {
                              if (value == null || value.trim().isEmpty) return 'Please enter your email';
                              if (!ValidationPatterns.isValidEmailSimple(value.trim())) return 'Please enter a valid email address';
                              return null;
                            },
                    ),
                    _gap,

                    AmField(
                      label: 'Mobile number',
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      locked: phoneLocked,
                      prefix: const AmPrefixText('+91'),
                      hint: '10-digit number',
                      labelAction: phoneLocked ? TextButton(onPressed: _changePhone, child: const Text('Change')) : null,
                      helper: phoneLocked
                          ? 'Your login number. Changing it needs a code sent to the new number.'
                          : (_phoneController.text.trim().isEmpty ? 'Add a number so customers and our team can reach you' : null),
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                      validator: phoneLocked
                          ? null
                          : (value) {
                              if ((_isMerch || _isAstrologer) && (value ?? '').trim().isEmpty) return 'Please enter your phone number';
                              if (value != null && value.trim().isNotEmpty && value.trim().length != 10) return 'Phone number must be 10 digits';
                              return null;
                            },
                    ),
                    const SizedBox(height: 20),

                    if (locked)
                      AmNote(
                        '',
                        icon: Icons.lock_outline,
                        tone: AmTone.neutral,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Your profile is approved. Name and email are locked; contact support to change them. Your mobile number can be changed with a code.',
                              style: TextStyle(fontSize: 13, color: B.ink2, height: 1.4)),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: _emailSupport,
                            child: Text(Config.supportEmail, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.red)),
                          ),
                        ]),
                      )
                    else if (_isAstrologer && !_isAdminVerified)
                      const AmNote("You can fill in missing details. Submitted details can't be changed while under review."),
                  ],
                ),
              ),
            ),
    );
  }
}
