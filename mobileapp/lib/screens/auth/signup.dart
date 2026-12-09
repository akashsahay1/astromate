import 'email_auth.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:material_ui/material_ui.dart';
import 'phone_code.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import 'auth_kit.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../../common/utils/error_handler.dart';
import '../../models/enums.dart';
import '../../models/user.dart' as app_user;

/// Simplified expert signup screen with just Name + Phone (or Google / Apple).
/// Used for "Join as Astrologer", "Join as Pandit" and "Join as Seller" ([role] 'astrologer' | 'pandit' | 'merch').
class AstrologerSignupScreen extends StatefulWidget {
  final String role;
  const AstrologerSignupScreen({super.key, this.role = 'astrologer'});

  @override
  State<AstrologerSignupScreen> createState() =>
      _AstrologerSignupScreenState();
}

class _AstrologerSignupScreenState extends State<AstrologerSignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _usernameController = TextEditingController();
  final _usernameKey = GlobalKey<UsernameFieldState>();

  late final AuthService _authService;

  // State
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  bool get _isPandit => widget.role == 'pandit';
  bool get _isMerch => widget.role == 'merch';
  String get _home => _isMerch ? '/seller/home' : _isPandit ? '/pandit/home' : '/home';
  bool _isRole(app_user.User u) => _isMerch ? u.isMerch : _isPandit ? u.isPandit : u.isAstrologer;

  /// Astrologers and pandits pick a public username; sellers don't have one.
  bool get _wantsUsername => !_isMerch;
  String? get _username => _wantsUsername ? _usernameController.text.trim() : null;

  /// Phone sign-up: name, username and number must be valid. (Google/Apple skip this; an invalid username is just not saved.)
  bool _validateForm() {
    final okUser = !_wantsUsername || (_usernameKey.currentState?.validate() ?? true);
    return _formKey.currentState!.validate() && okUser;
  }

  /// New experts from Google/Apple: save the chosen username once (the account gets an automatic one otherwise).
  Future<void> _saveUsername(bool isNew) async {
    final u = _username;
    if (!isNew || u == null || UsernameField.problem(u) != null) return;
    try {
      await _authService.updateUserProfile({'username': u});
    } catch (_) {/* keeps the automatic username; editable later in the profile */}
  }

  Future<void> _continueWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final user = await _authService.signUpAstrologerWithGoogle(role: UserRoleExtension.fromString(widget.role));
      if (!mounted) return;
      if (_isRole(user)) {
        await _saveUsername(!user.isProfileComplete); // ponytail: no isNew from Google sign-up; a fresh expert profile is incomplete
        if (!mounted) return;
        Navigator.pushNamedAndRemoveUntil(context, _home, (route) => false);
      } else {
        await _authService.signOut();
        if (!mounted) return;
        showAmToast(context, 'This Google account is already used for another account type. Use a different one.', tone: AmTone.danger);
      }
    } catch (e) {
      if (!mounted || e.toString().contains('USER_CANCELLED')) return;
      ErrorHandler.showError(context, ErrorHandler.handleError(e, context: 'astrologer-google-signup'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendOTP() async {
    if (!_validateForm()) return;

    HapticFeedback.lightImpact();
    setState(() => _isLoading = true);

    try {
      final phone = '+91${_phoneController.text.trim()}';
      int? resendToken;
      final verificationId =
          await _authService.startFirebasePhone(phone, onResendToken: (t) => resendToken = t, onAutoVerified: _onAutoVerified);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(
        builder: (_) => PhoneCodeScreen(
          phone: phone,
          verificationId: verificationId,
          resendToken: resendToken,
          userType: widget.role,
          fullName: _nameController.text.trim(),
          username: _username,
        ),
      ));
    } catch (e) {
      // after an instant verification the send itself times out; that error is not news
      if (mounted && !_autoVerified) _toast(errorText(e), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool _autoVerified = false;

  /// Android read the SMS itself (often before any code screen): log in straight away.
  Future<void> _onAutoVerified(fb.PhoneAuthCredential credential) async {
    _autoVerified = true;
    try {
      await phoneLogin(context, credential: credential, userType: widget.role, fullName: _nameController.text.trim(), username: _username);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(errorText(e), isError: true);
    }
  }

  Future<void> _continueWithApple() async {
    setState(() => _isLoading = true);
    try {
      final r = await _authService.signInWithApple(userType: widget.role);
      if (!mounted) return;
      if (_isRole(r.user)) {
        await _saveUsername(r.isNew);
        if (!mounted) return;
        Navigator.pushNamedAndRemoveUntil(context, _home, (route) => false);
      } else {
        await _authService.signOut();
        if (mounted) _toast('This Apple ID is already registered with another account type. Use a different account.', isError: true);
      }
    } catch (e) {
      if (mounted && !e.toString().contains('canceled')) _toast(errorText(e, 'Apple sign-in failed. Please try again.'), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _toast(String message, {bool isError = false}) {
    showAmToast(context, message, tone: isError ? AmTone.danger : AmTone.success);
  }

  String get _title => _isMerch ? 'Sell on Astromate' : _isPandit ? 'Join as a pandit' : 'Join as an astrologer';
  String get _blurb => _isMerch
      ? 'Sell rudraksha, gemstones, yantras and other spiritual products to Astromate customers.'
      : _isPandit
          ? 'Perform pujas and mantra jaap booked by Astromate customers. Our team reviews every profile before it goes live.'
          : 'Consult customers by chat, call and video. Our team reviews every profile before it goes live.';

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: B.bg,
        appBar: authAppBar(),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AuthHeader(_title, subtitle: Text(_blurb)),
                  const SizedBox(height: 20),
                  AmField(
                    label: 'Full name',
                    controller: _nameController,
                    enabled: !_isLoading,
                    hint: 'Your full name',
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    validator: nameProblem,
                  ),
                  if (_wantsUsername) ...[
                    const SizedBox(height: 12),
                    UsernameField(key: _usernameKey, controller: _usernameController, nameController: _nameController, enabled: !_isLoading),
                  ],
                  const SizedBox(height: 12),
                  AmField(
                    label: 'Mobile number',
                    controller: _phoneController,
                    enabled: !_isLoading,
                    hint: '10-digit number',
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumberNational],
                    prefix: const AmPrefixText('+91'),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                    validator: phoneProblem,
                  ),
                  const SizedBox(height: 16),
                  AmButton('Send OTP', loading: _isLoading, onPressed: _sendOTP),
                  const SizedBox(height: 14),
                  const OrDivider(),
                  const SizedBox(height: 14),
                  AmSocialButtons(busy: _isLoading, onGoogle: _continueWithGoogle, onApple: _continueWithApple),
                  const SizedBox(height: 10),
                  AmButton(
                    'Continue with email',
                    kind: AmButtonKind.outline,
                    icon: const Icon(Icons.mail_outline),
                    onPressed: _isLoading
                        ? null
                        : () => Navigator.push(context, MaterialPageRoute(builder: (_) => EmailAuthScreen(userType: widget.role, signUp: true))),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
