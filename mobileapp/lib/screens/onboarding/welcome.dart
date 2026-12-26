import 'dart:io' show Platform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../auth/auth_kit.dart';
import '../../common/utils/error_handler.dart';
import '../../common/utils/terms_and_policies.dart';
import '../../services/auth/auth_service.dart';
import '../auth/phone_code.dart';
import '../../services/service_locator.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  String _channel = 'phone'; // Mobile / Email switch
  late final AuthService _authService;

  bool _isLoading = false;
  bool _isSocialLoading = false; // Google or Apple sign-in running
  String _selectedCountryCode = '+91';
  String _selectedCountryFlag = '🇮🇳';
  String? _inlineError;

  static const _countries = [
    (code: '+91', flag: '🇮🇳', name: 'India'),
    (code: '+1', flag: '🇺🇸', name: 'USA'),
    (code: '+44', flag: '🇬🇧', name: 'UK'),
    (code: '+61', flag: '🇦🇺', name: 'Australia'),
    (code: '+971', flag: '🇦🇪', name: 'UAE'),
    (code: '+65', flag: '🇸🇬', name: 'Singapore'),
    (code: '+60', flag: '🇲🇾', name: 'Malaysia'),
  ];

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    // Clear the inline error once the user types; rebuild for the button state
    void typed() => setState(() => _inlineError = null);
    _phoneController.addListener(typed);
    _emailController.addListener(typed);
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  // National number length (min, max) per code; a fixed 10 locked out UAE, Australia and Singapore
  static const _phoneLen = {'+61': (9, 9), '+971': (9, 9), '+65': (8, 8), '+60': (9, 10)};
  (int, int) get _len => _phoneLen[_selectedCountryCode] ?? (10, 10);

  bool get _isPhoneValid {
    final n = _phoneController.text.trim().length;
    return n >= _len.$1 && n <= _len.$2;
  }

  static final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  bool get _isValid => _channel == 'email' ? _emailRe.hasMatch(_emailController.text.trim()) : _isPhoneValid;

  Future<void> _onContinue() async {
    if (!_isValid) return;

    HapticFeedback.lightImpact();
    setState(() {
      _isLoading = true;
      _inlineError = null;
    });

    try {
      // Our API sends the code (email, or 000000 for phones for now); the code screen logs in
      final value = _channel == 'email' ? _emailController.text.trim().toLowerCase() : '$_selectedCountryCode${_phoneController.text.trim()}';
      final fixed = await _authService.sendLoginCode(_channel, value);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => LoginCodeScreen(channel: _channel, value: value, fixedCode: fixed)));
    } catch (e) {
      if (mounted) setState(() => _inlineError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onAppleSignIn() async {
    setState(() => _isSocialLoading = true);
    try {
      final r = await _authService.signInWithApple();
      if (mounted) routeAfterLogin(context, r.user, isNew: r.isNew);
    } catch (e) {
      if (mounted && !e.toString().contains('canceled')) {
        setState(() => _inlineError = ErrorHandler.handleError(e, context: 'login').userMessage);
      }
    } finally {
      if (mounted) setState(() => _isSocialLoading = false);
    }
  }

  Future<void> _onGoogleSignIn() async {
    HapticFeedback.lightImpact();
    setState(() => _isSocialLoading = true);

    try {
      final user = await _authService.signInWithGoogle();
      if (!mounted) return;
      if (user.isCustomer || user.isPandit || user.isMerch || user.isAstrologer) {
        // Same routing as phone and Apple (signInWithGoogle throws GoogleSignUpRequiredException for new users)
        routeAfterLogin(context, user, isNew: false);
      } else {
        // Admin or other roles not allowed on mobile app
        await _authService.signOut();
        if (mounted) _showError('This account type cannot access the mobile app');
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
        setState(() => _isSocialLoading = false);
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
            leading: Text(c.flag, style: const TextStyle(fontSize: 22)),
            title: Text(c.name),
            trailing: Text(c.code, style: const TextStyle(color: B.mute, fontWeight: FontWeight.w600)),
            selected: c.code == _selectedCountryCode,
            selectedColor: B.ink,
            onTap: () {
              setState(() {
                _selectedCountryCode = c.code;
                _selectedCountryFlag = c.flag;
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
    final busy = _isLoading || _isSocialLoading;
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
        const Text('Log in or sign up', style: TextStyle(fontSize: 13, color: B.mute)),
        const SizedBox(height: 14),
        AmSegmented<String>(
          options: const [('phone', 'Mobile'), ('email', 'Email')],
          value: _channel,
          onChanged: (v) => setState(() {
            _channel = v;
            _inlineError = null;
          }),
        ),
        const SizedBox(height: 12),
        if (_channel == 'email')
          AmField(
            label: 'Email address',
            controller: _emailController,
            hint: 'you@example.com',
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            onSubmitted: (_) => _onContinue(),
          )
        else
        AmField(
          label: 'Mobile number',
          controller: _phoneController,
          hint: '98765 43210',
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(_len.$2)],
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
        AmButton('Send OTP', loading: _isLoading, onPressed: _isValid && !busy ? _onContinue : null),
        const SizedBox(height: 12),
        const OrDivider(),
        const SizedBox(height: 12),
        // Google and Apple as big round logos (Apple sign-in is iOS only); email has its own tab above
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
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
