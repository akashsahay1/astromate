import '../auth/email_auth.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../common/themes/app_colors.dart';
import '../../common/design/astro_design.dart';
import '../../common/themes/text_styles.dart';
import '../../common/utils/error_handler.dart';
import '../../common/utils/terms_and_policies.dart';
import '../../services/auth/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart' show PhoneAuthCredential;
import '../auth/phone_code.dart';
import '../../services/service_locator.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _phoneController = TextEditingController();
  late final AuthService _authService;

  bool _isLoading = false;
  bool _isGoogleLoading = false;
  String _selectedCountryCode = '+91';
  String _selectedCountryFlag = '🇮🇳';
  String? _inlineError;

  final List<Map<String, String>> _countries = [
    {'code': '+91', 'flag': '🇮🇳', 'name': 'India'},
    {'code': '+1', 'flag': '🇺🇸', 'name': 'USA'},
    {'code': '+44', 'flag': '🇬🇧', 'name': 'UK'},
    {'code': '+61', 'flag': '🇦🇺', 'name': 'Australia'},
    {'code': '+971', 'flag': '🇦🇪', 'name': 'UAE'},
    {'code': '+65', 'flag': '🇸🇬', 'name': 'Singapore'},
    {'code': '+60', 'flag': '🇲🇾', 'name': 'Malaysia'},
  ];

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _phoneController.addListener(() {
      // Clear inline error when user starts typing
      if (_inlineError != null) {
        setState(() => _inlineError = null);
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  bool get _isPhoneValid {
    final phone = _phoneController.text.trim();
    return phone.length >= 10;
  }

  void _triggerHaptic() {
    HapticFeedback.lightImpact();
  }

  Future<void> _onContinue() async {
    if (!_isPhoneValid) return;

    _triggerHaptic();
    setState(() {
      _isLoading = true;
      _inlineError = null;
    });

    try {
      // Firebase sends the SMS; the code screen verifies it and logs in through our API
      final phone = '$_selectedCountryCode${_phoneController.text.trim()}';
      int? resendToken;
      final verificationId = await _authService.startFirebasePhone(
        phone,
        onResendToken: (t) => resendToken = t,
        onAutoVerified: _onPhoneAutoVerified,
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PhoneCodeScreen(
            phone: phone,
            verificationId: verificationId,
            resendToken: resendToken,
          ),
        ),
      );
    } catch (e) {
      if (mounted)
        setState(
          () => _inlineError = e.toString().replaceFirst('Exception: ', ''),
        );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Android can read the SMS itself; finish login without the code screen.
  Future<void> _onPhoneAutoVerified(PhoneAuthCredential credential) async {
    try {
      final r = await _authService.confirmFirebasePhone(credential: credential);
      if (mounted) routeAfterLogin(context, r.user, isNew: r.isNew);
    } catch (_) {
      /* the code screen is still there to type the code */
    }
  }

  Future<void> _onAppleSignIn() async {
    setState(() => _isGoogleLoading = true);
    try {
      final r = await _authService.signInWithApple();
      if (mounted) routeAfterLogin(context, r.user, isNew: r.isNew);
    } catch (e) {
      final msg = e.toString();
      if (mounted &&
          !msg.contains('canceled') &&
          !msg.contains('AuthorizationErrorCode.canceled')) {
        setState(() => _inlineError = msg.replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  Future<void> _onGoogleSignIn() async {
    _triggerHaptic();
    setState(() => _isGoogleLoading = true);

    try {
      final user = await _authService.signInWithGoogle();

      if (mounted) {
        if (user.isCustomer) {
          Navigator.pushReplacementNamed(context, '/home');
        } else if (user.isPandit) {
          Navigator.pushReplacementNamed(context, '/pandit/home'); // profile completion lives on the dashboard
        } else if (user.isMerch) {
          Navigator.pushReplacementNamed(context, '/seller/home');
        } else if (user.isAstrologer) {
          if (user.isProfileComplete) {
            if (user.isActive && user.isEmailVerified) {
              Navigator.pushReplacementNamed(context, '/astrologer/dashboard');
            } else {
              Navigator.pushReplacementNamed(context, '/astrologer/dashboard');
            }
          } else {
            Navigator.pushReplacementNamed(
              context,
              '/signup-completion',
              arguments: {
                'identifier': user.email ?? user.phone ?? '',
                'auth_type': 'google',
                'user_type': 'astrologer',
                'existing_user': true,
              },
            );
          }
        } else {
          // Admin or other roles not allowed on mobile app
          debugPrint('🚫 User role ${user.role} not allowed on mobile app');
          await _authService.signOut();
          _showError('This account type cannot access the mobile app');
        }
      }
    } on GoogleSignUpRequiredException catch (googleException) {
      if (mounted) {
        Navigator.pushNamed(
          context,
          '/signup-completion',
          arguments: {
            'identifier': googleException.email,
            'auth_type': 'google',
            'name': googleException.name,
            'google_access_token': googleException.accessToken,
            'google_id_token': googleException.idToken,
          },
        );
      }
    } catch (e) {
      if (mounted) {
        if (e.toString().contains('USER_CANCELLED')) return;

        final appError = ErrorHandler.handleError(e, context: 'google-auth');
        if (appError.userMessage.isNotEmpty) {
          _showError(appError.userMessage);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isGoogleLoading = false);
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  void _showCountryPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Text(
                'Select Country',
                style: AppTextStyles.heading4.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Divider(),
            ..._countries.map(
              (country) => ListTile(
                leading: Text(
                  country['flag']!,
                  style: const TextStyle(fontSize: 24),
                ),
                title: Text(country['name']!),
                trailing: Text(
                  country['code']!,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                onTap: () {
                  setState(() {
                    _selectedCountryCode = country['code']!;
                    _selectedCountryFlag = country['flag']!;
                  });
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _socialButton({
    required String label,
    required Color background,
    required Widget child,
    VoidCallback? onTap,
  }) {
    // Tooltip doubles as the VoiceOver label; Semantics marks it as a button
    return Semantics(
      button: true,
      child: Tooltip(
        message: label,
        child: Material(
          color: background,
          shape: CircleBorder(
            side: BorderSide(color: AD.white.withValues(alpha: 0.35)),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 56, height: 56, child: Center(child: child)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Client design (Lovable routes/login.tsx): planet art + logo pill on top, indigo sheet with phone, yellow SEND OTP, Google
    final busy = _isLoading || _isGoogleLoading;
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: AD.white,
        body: Column(
          children: [
            Expanded(
              child: Stack(
                alignment: Alignment.bottomCenter,
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    bottom: 28,
                    child: Image.asset(
                      'assets/images/design/login-astro.jpg',
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AD.white,
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: AD.shadowCard,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/images/logo_mark.png',
                          width: 40,
                          height: 40,
                        ),
                        const SizedBox(width: 8),
                        Image.asset(
                          'assets/images/logo_wordmark.png',
                          height: 20,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: AD.astro,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                boxShadow: AD.shadowNav,
              ),
              padding: EdgeInsets.fromLTRB(
                24,
                28,
                24,
                16 + MediaQuery.of(context).padding.bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Hi Welcome!',
                    style: TextStyle(
                      color: AD.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Submit your Mobile number',
                    style: TextStyle(
                      color: AD.white.withValues(alpha: 0.8),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Divider(color: AD.white.withValues(alpha: 0.7)),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'Log in or Sign up',
                          style: TextStyle(
                            color: AD.white.withValues(alpha: 0.7),
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Divider(color: AD.white.withValues(alpha: 0.7)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    height: 48,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AD.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: _showCountryPicker,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: const BoxDecoration(
                              border: Border(
                                right: BorderSide(color: AD.border),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '$_selectedCountryFlag $_selectedCountryCode ▾',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AD.ink,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(10),
                            ],
                            style: const TextStyle(fontSize: 14, color: AD.ink),
                            decoration: const InputDecoration(
                              hintText: 'Enter Mobile number',
                              hintStyle: TextStyle(
                                color: AD.mutedFg,
                                fontSize: 14,
                              ),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_inlineError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _inlineError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AD.gold, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isPhoneValid && !busy ? _onContinue : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AD.gold,
                        disabledBackgroundColor: AD.gold.withValues(alpha: 0.6),
                        foregroundColor: AD.astro,
                        disabledForegroundColor: AD.astro.withValues(
                          alpha: 0.7,
                        ),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AD.astro,
                              ),
                            )
                          : const Text(
                              'SEND OTP',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Logo-only social buttons, side by side (same size, per Apple's Sign in with Apple guidelines)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _socialButton(
                        label: 'Continue with Google',
                        background: AD.white,
                        onTap: busy ? null : _onGoogleSignIn,
                        child: _isGoogleLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AD.primary,
                                ),
                              )
                            : Image.asset(
                                'assets/images/google.png',
                                width: 26,
                                height: 26,
                              ),
                      ),
                      const SizedBox(width: 20),
                      _socialButton(
                        label: 'Continue with email',
                        background: AD.white,
                        onTap: busy ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmailAuthScreen())),
                        child: const Icon(Icons.mail_outline, color: AD.astro, size: 26),
                      ),
                      if (Platform.isIOS) ...[
                        const SizedBox(width: 20),
                        _socialButton(
                          label: 'Sign in with Apple',
                          background: Colors.black,
                          onTap: busy ? null : _onAppleSignIn,
                          child: const Icon(
                            Icons.apple,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: TextButton(
                      onPressed: busy
                          ? null
                          : () => Navigator.pushNamed(
                              context,
                              '/astrologer-signup',
                            ),
                      child: const Text(
                        'Are you an astrologer? Join as Astrologer',
                        style: TextStyle(
                          color: AD.gold,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: TextButton(
                      onPressed: busy ? null : () => Navigator.pushNamed(context, '/pandit-signup'),
                      child: const Text(
                        'Are you a pandit? Join as Pandit',
                        style: TextStyle(color: AD.gold, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  Center(
                    child: TextButton(
                      onPressed: busy ? null : () => Navigator.pushNamed(context, '/seller-signup'),
                      child: const Text(
                        'Sell spiritual products? Join as Seller',
                        style: TextStyle(color: AD.gold, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => TermsAndPolicies.showTermsDialog(context),
                    child: Text.rich(
                      TextSpan(
                        style: TextStyle(
                          color: AD.white.withValues(alpha: 0.7),
                          fontSize: 12,
                        ),
                        children: const [
                          TextSpan(text: 'By signing up, you agree to our '),
                          TextSpan(
                            text: 'Terms of Use',
                            style: TextStyle(color: AD.gold),
                          ),
                          TextSpan(text: ' and '),
                          TextSpan(
                            text: 'Privacy Policy',
                            style: TextStyle(color: AD.gold),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
