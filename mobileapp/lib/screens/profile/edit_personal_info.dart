import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/validation_patterns.dart';
import '../../config/config.dart';
import '../../services/auth/auth_service.dart';
import '../auth/auth_kit.dart';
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
  final _usernameKey = GlobalKey<UsernameFieldState>();
  String _originalUsername = '';
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();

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

  /// Last 10 digits only (strips +91 / 91); stripping a leading "91" turned 9123456789 into 23456789
  static String _local(String? phone) {
    final d = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _loadUserData() {
    final user = _authService.currentUser;
    if (user != null) {
      _nameController.text = user.name;
      _originalUsername = user.username ?? '';
      _usernameController.text = _originalUsername;
      _emailController.text = user.email ?? '';
      _originalEmail = user.email ?? '';  // Store original for comparison
      // Strip +91 prefix for display (field expects 10 digits only)
      _phoneController.text = _local(user.phone);
      _isAstrologer = user.isAstrologer || user.isPandit; // pandits share the expert profile rules
      _isMerch = user.isMerch;
      _isAdminVerified = user.isAdminVerified;  // Admin has approved
      _isEmailVerified = user.isEmailOtpVerified;
      _isPhoneVerified = user.isPhoneOtpVerified;
    }
  }

  /// Approved experts and sellers: name and email go through support (editable while pending approval)
  bool get _isProfileLocked => (_isAstrologer || _isMerch) && _isAdminVerified;

  String? _verifiedEmail; // verified this visit: a failed save can be retried without a new code

  Future<void> _updateProfile() async {
    final usernameChanged = _isAstrologer && _usernameController.text.trim() != _originalUsername;
    final okUser = !usernameChanged || (_usernameKey.currentState?.validate() ?? true);
    if (!_formKey.currentState!.validate() || !okUser) return;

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

      if (needsVerification && currentEmail != _verifiedEmail) {
        // Email was added, changed or never verified - verify via OTP
        final result = await _authService.sendUnifiedOTP(
          identifier: currentEmail,
          authType: 'email',
        );

        if (!mounted) return;
        if (!result['success']) {
          _toast(result['error'] ?? 'Failed to send OTP', isError: true);
          return;
        }

        _toast('OTP sent to $currentEmail', isError: false);

        // Navigate to OTP verification screen
        final verified = await Navigator.pushNamed(
          context,
          '/otp-verification',
          arguments: {'identifier': currentEmail, 'expiry_seconds': result['expiry_seconds']},
        );

        // If verification failed or cancelled, don't proceed
        if (verified != true) {
          if (mounted) {
            _toast('Email verification cancelled', isError: true);
          }
          return;
        }
        _verifiedEmail = currentEmail;
      }

      // Approved experts: name, email and phone are locked; only send what they can still change.
      // A new email is saved only with the server-checked proof of the code just verified.
      final updateData = <String, dynamic>{
        if (!_isProfileLocked) 'full_name': _nameController.text.trim(),
        if (needsVerification) ...{'email_address': currentEmail, 'email_verified': true},
      };

      // Only when changed: re-sending it on every save replaced the verified +91 number with this short form
      if (!_isProfileLocked && _phoneController.text.trim().isNotEmpty &&
          _phoneController.text.trim() != _local(_authService.currentUser?.phone)) {
        updateData['phone_number'] = _phoneController.text.trim();
      }
      if (usernameChanged) updateData['username'] = _usernameController.text.trim();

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
      if (mounted) _toast(errorText(e, 'Failed to update profile'), isError: true);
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

  static const _gap = SizedBox(height: 16);

  Future<void> _changePhone() async {
    if (await changeMobileNumber(context) && mounted) {
      final u = getIt<AuthService>().currentUser;
      setState(() {
        _phoneController.text = _local(u?.phone);
        _isPhoneVerified = true;
      });
      showAmToast(context, 'Mobile number updated', tone: AmTone.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = _isProfileLocked;
    final phoneLocked = locked || _isPhoneVerified; // a verified login number changes only with a code
    final emailVerified = _isEmailVerified &&
        _originalEmail.isNotEmpty &&
        _emailController.text.trim().toLowerCase() == _originalEmail.toLowerCase();
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Personal details')),
      bottomNavigationBar: AmDock(children: [AmButton('Save', loading: _isUpdating, onPressed: _updateProfile)]),
      body: SingleChildScrollView(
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
                validator: locked ? null : nameProblem,
              ),
              _gap,

              // Username: the short public name customers see; editable even after approval
              if (_isAstrologer) ...[
                UsernameField(key: _usernameKey, controller: _usernameController),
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
                        if (!ValidationPatterns.isValidEmail(value.trim())) return 'Please enter a valid email address';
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
                validator: phoneLocked ? null : (v) => phoneProblem(v, required: _isMerch || _isAstrologer),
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
                      onTap: () => emailSupport(context),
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
