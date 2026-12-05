import 'dart:io' show Platform;
import '../auth/email_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../auth/auth_kit.dart';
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
      if (mounted) {
        setState(
          () => _inlineError = e.toString().replaceFirst('Exception: ', ''),
        );
      }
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
    showAmToast(context, message, tone: AmTone.danger);
  }

  void _showCountryPicker() {
    showAmSheet<void>(
      context,
      title: 'Country',
      child: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (final c in _countries)
          ListTile(
            leading: Text(c['flag']!, style: const TextStyle(fontSize: 22)),
            title: Text(c['name']!),
            trailing: Text(c['code']!, style: const TextStyle(color: B.mute, fontWeight: FontWeight.w600)),
            selected: c['code'] == _selectedCountryCode,
            selectedColor: B.ink,
            onTap: () {
              setState(() {
                _selectedCountryCode = c['code']!;
                _selectedCountryFlag = c['flag']!;
              });
              Navigator.pop(ctx);
            },
          ),
      ]),
    );
  }

  /// Round, borderless 48px tap target holding a brand logo.
  Widget _signInIcon(String label, Widget logo, VoidCallback? onTap) => Semantics(
        button: true,
        label: label,
        child: InkResponse(onTap: onTap, radius: 28, child: SizedBox(width: 48, height: 48, child: Center(child: logo))),
      );

  Widget _termsLink(String text, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Text(text, style: const TextStyle(fontSize: 11.5, height: 1.5, fontWeight: FontWeight.w600, color: B.red)),
      );

  @override
  Widget build(BuildContext context) {
    final busy = _isLoading || _isGoogleLoading;
    final sheet = Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: B.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(16, 20, 16, 14 + MediaQuery.of(context).padding.bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Welcome', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: B.ink)),
        const SizedBox(height: 2),
        const Text('Log in or sign up with your mobile number', style: TextStyle(fontSize: 13, color: B.mute)),
        const SizedBox(height: 14),
        AmField(
          label: 'Mobile number',
          controller: _phoneController,
          hint: '98765 43210',
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
          prefix: Semantics(
            button: true,
            label: 'Country code $_selectedCountryCode',
            child: GestureDetector(
              onTap: busy ? null : _showCountryPicker,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (_selectedCountryCode != '+91') ...[Text(_selectedCountryFlag), const SizedBox(width: 4)],
                AmPrefixText(_selectedCountryCode),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: B.faint),
              ]),
            ),
          ),
          onSubmitted: (_) => _onContinue(),
        ),
        AuthError(_inlineError),
        const SizedBox(height: 12),
        AmButton('Send OTP', loading: _isLoading, onPressed: _isPhoneValid && !busy ? _onContinue : null),
        const SizedBox(height: 12),
        const OrDivider(),
        const SizedBox(height: 12),
        // Email, Google and Apple as big round logos (Apple sign-in is iOS only)
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _signInIcon('Continue with email', const Icon(Icons.mail_outline_rounded, size: 38, color: B.red),
              busy ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmailAuthScreen()))),
          const SizedBox(width: 28),
          _signInIcon('Continue with Google', Image.asset('assets/images/google.png', width: 34, height: 34), busy ? null : _onGoogleSignIn),
          if (Platform.isIOS) ...[
            const SizedBox(width: 28),
            _signInIcon('Continue with Apple', const Icon(Icons.apple, size: 40, color: Colors.black), busy ? null : _onAppleSignIn),
          ],
        ]),
        const SizedBox(height: 24),
        AmButton('Join as an astrologer',
            kind: AmButtonKind.cta,
            icon: const Icon(Icons.star_rounded),
            onPressed: busy ? null : () => Navigator.pushNamed(context, '/astrologer-signup')),
        const SizedBox(height: 12),
        const Text('By continuing, you agree to our', textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: B.mute, height: 1.5)),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _termsLink('Terms of Use', () => TermsAndPolicies.showTermsDialog(context)),
          const Text(' and ', style: TextStyle(fontSize: 11.5, color: B.mute, height: 1.5)),
          _termsLink('Privacy Policy', () => TermsAndPolicies.showPrivacyDialog(context)),
        ]),
      ]),
    );

    final top = ClipRect(
      child: Stack(children: [
        // Yellow arc on the red header (the yellow cards' red arc, reversed)
        Positioned(
          right: -36,
          bottom: -18,
          child: Container(
            width: 100,
            height: 110,
            decoration: BoxDecoration(
              border: Border.all(color: B.yellow.withValues(alpha: 0.85), width: 12),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(60)),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(28), boxShadow: B.sh1),
                  child: Image.asset('assets/images/logo_mark.png', width: 70, height: 70),
                ),
                const SizedBox(height: 16),
                // Yellow "Astromate" wordmark under the icon
                Image.asset('assets/images/logo_wordmark.png', height: 32, semanticLabel: 'Astromate'),
              ]),
            ),
          ),
        ),
      ]),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, // white status bar icons on the red header
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: B.red,
          body: LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: IntrinsicHeight(
                  child: Column(children: [Expanded(child: top), sheet]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
