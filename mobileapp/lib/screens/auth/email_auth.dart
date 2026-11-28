import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/user.dart' as app_user;
import '../../models/enums.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import 'auth_kit.dart';
import 'phone_code.dart' show routeAfterLogin;

/// Email + password log in / sign up, for every app role (same accounts as the website).
class EmailAuthScreen extends StatefulWidget {
  final String userType; // 'customer' | 'astrologer' | 'pandit' | 'merch'
  final bool signUp;
  const EmailAuthScreen({super.key, this.userType = 'customer', this.signUp = false});

  @override
  State<EmailAuthScreen> createState() => _EmailAuthScreenState();
}

class _EmailAuthScreenState extends State<EmailAuthScreen> {
  final _auth = getIt<AuthService>();
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _username = TextEditingController();
  final _usernameKey = GlobalKey<UsernameFieldState>();
  late bool _signUp = widget.signUp;
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  String get _roleLabel => switch (widget.userType) { 'astrologer' => ' as an astrologer', 'pandit' => ' as a pandit', 'merch' => ' as a seller', _ => '' };

  /// Astrologers and pandits choose their public username when they sign up.
  bool get _wantsUsername => _signUp && (widget.userType == 'astrologer' || widget.userType == 'pandit');

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _username.dispose();
    super.dispose();
  }

  static final _special = RegExp(r'''[!@#$%^&*()_+\-=\[\]{};':"\\|,.<>/?]''');

  // Same rules the server enforces
  static String? passwordProblem(String p) {
    if (p.length < 8) return 'At least 8 characters';
    if (!RegExp(r'[A-Z]').hasMatch(p)) return 'Add a capital letter';
    if (!RegExp(r'[a-z]').hasMatch(p)) return 'Add a small letter';
    if (!RegExp(r'\d').hasMatch(p)) return 'Add a number';
    if (!_special.hasMatch(p)) return 'Add a special character, e.g. @';
    return null;
  }

  Future<void> _submit() async {
    final okUser = !_wantsUsername || (_usernameKey.currentState?.validate() ?? true);
    if (_busy || !_form.currentState!.validate() || !okUser) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final email = _email.text.trim().toLowerCase();
    try {
      final app_user.User user = _signUp
          ? await _auth.signUpWithEmail(name: _name.text.trim(), email: email, password: _password.text, userType: widget.userType, username: _wantsUsername ? _username.text.trim() : null)
          : await _auth.signInWithEmailPassword(email: email, password: _password.text);
      if (!mounted) return;
      if (const [UserRole.astrologer, UserRole.customer, UserRole.pandit, UserRole.merch].contains(user.role)) {
        routeAfterLogin(context, user, isNew: _signUp);
      } else {
        await _auth.signOut();
        if (mounted) setState(() => _error = 'This account type cannot use the mobile app.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _rule(String text, bool ok) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Icon(ok ? Icons.check : Icons.close, size: 16, color: ok ? B.success : B.faint),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontSize: 13, color: ok ? B.success : B.faint)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = _password.text;
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: B.bg,
        appBar: authAppBar(),
        body: AutofillGroup(
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
              AuthHeader(
                _signUp ? 'Create your account' : 'Log in with email',
                subtitle: Text(_signUp
                    ? (_roleLabel.isEmpty ? 'Sign up with your email and a password' : 'Sign up$_roleLabel')
                    : 'Use the email and password of your Astromate account.'),
              ),
              const SizedBox(height: 20),
              if (_signUp) ...[
                AmField(
                  label: 'Full name',
                  controller: _name,
                  hint: 'Your full name',
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your name' : null,
                ),
                const SizedBox(height: 12),
              ],
              if (_wantsUsername) ...[
                UsernameField(key: _usernameKey, controller: _username, nameController: _name, enabled: !_busy),
                const SizedBox(height: 12),
              ],
              AmField(
                label: 'Email',
                controller: _email,
                hint: 'you@example.com',
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: (v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
              ),
              const SizedBox(height: 12),
              AmField(
                label: 'Password',
                controller: _password,
                hint: _signUp ? 'Create a password' : 'Your password',
                obscure: _hidden,
                autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
                onChanged: _signUp ? (_) => setState(() {}) : null,
                onSubmitted: (_) => _submit(),
                suffix: IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: B.faint, size: 20),
                  onPressed: () => setState(() => _hidden = !_hidden),
                ),
                validator: (v) => _signUp ? passwordProblem(v ?? '') : ((v ?? '').isEmpty ? 'Enter your password' : null),
              ),
              if (_signUp) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _rule('At least 8 characters', p.length >= 8),
                    _rule('Capital and small letters', RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[a-z]').hasMatch(p)),
                    _rule('A number and a symbol like @', RegExp(r'\d').hasMatch(p) && _special.hasMatch(p)),
                  ]),
                ),
              ] else
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => launchUrl(Uri.parse('https://astromate.online/forgot-password'), mode: LaunchMode.externalApplication),
                    child: const Text('Forgot password?', style: TextStyle(color: B.red, fontWeight: FontWeight.w600)),
                  ),
                ),
              AuthError(_error),
            ]),
          ),
        ),
        bottomNavigationBar: keyboardDock(context, [
          AmButton(_signUp ? 'Create account' : 'Log in', loading: _busy, onPressed: _submit),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                      _signUp = !_signUp;
                      _error = null;
                    }),
            child: Text.rich(
              TextSpan(style: const TextStyle(fontSize: 13, color: B.mute), children: [
                TextSpan(text: _signUp ? 'Already have an account? ' : 'New here? '),
                TextSpan(text: _signUp ? 'Log in' : 'Create an account', style: const TextStyle(color: B.red, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
