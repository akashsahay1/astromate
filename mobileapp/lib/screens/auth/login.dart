import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../../common/utils/error_handler.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phoneController = TextEditingController();
  late final AuthService _authService;

  bool _isLoading = false;
  bool _isGoogleLoading = false;
  String _selectedCountryCode = '+91';
  String _selectedCountryFlag = '🇮🇳';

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
    _phoneController.addListener(() => setState(() {}));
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
    setState(() => _isLoading = true);

    try {
      final phoneNumber = '$_selectedCountryCode${_phoneController.text.trim()}';
      final result = await _authService.sendUnifiedOTP(
        identifier: phoneNumber,
        authType: 'phone',
      );

      if (mounted && result['success']) {
        Navigator.pushNamed(
          context,
          '/otp-verification',
          arguments: {
            'identifier': phoneNumber,
            'auth_type': 'phone',
            'otp_sent_to': result['otp_sent_to'],
            'expiry_seconds': result['expiry_seconds'],
          },
        );
      } else {
        _showError(result['error'] ?? 'Failed to send OTP');
      }
    } catch (e) {
      if (mounted) {
        final appError = ErrorHandler.handleError(e, context: 'auth');
        _showError(appError.userMessage);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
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
        } else if (user.isAstrologer) {
          Navigator.pushReplacementNamed(context, '/home');
        } else {
          Navigator.pushReplacementNamed(context, '/home');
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

  void _onSkip() {
    _triggerHaptic();
    Navigator.pushReplacementNamed(context, '/home');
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

  @override
  Widget build(BuildContext context) {
    final busy = _isLoading || _isGoogleLoading;
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: B.bg,
        appBar: AppBar(
          backgroundColor: B.bg,
          foregroundColor: B.ink,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          title: const Text('Log in', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Container(
              height: 150,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: B.yellow, borderRadius: BorderRadius.circular(26)),
              child: Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(22), boxShadow: B.sh1),
                child: Image.asset('assets/images/logo_mark.png', width: 60, height: 60, semanticLabel: 'Astromate'),
              ),
            ),
            const SizedBox(height: 16),
            AmField(
              label: 'Mobile number',
              controller: _phoneController,
              hint: '10-digit number',
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
              prefix: GestureDetector(
                onTap: busy ? null : _showCountryPicker,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(99)),
                  child: Text('$_selectedCountryFlag $_selectedCountryCode', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.ink)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            AmButton('Send OTP', loading: _isLoading, onPressed: _isPhoneValid && !busy ? _onContinue : null),
            const SizedBox(height: 12),
            AmSocialButtons(busy: busy, onGoogle: _onGoogleSignIn),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: _onSkip,
                child: const Text('Skip for now', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.red)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
