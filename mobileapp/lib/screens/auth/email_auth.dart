import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/astro_design.dart';
import '../../models/user.dart' as app_user;
import '../../models/enums.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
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
  late bool _signUp = widget.signUp;
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  String get _roleLabel => switch (widget.userType) { 'astrologer' => ' as Astrologer', 'pandit' => ' as Pandit', 'merch' => ' as Seller', _ => '' };

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  // Same rules the server enforces
  static String? passwordProblem(String p) {
    if (p.length < 8) return 'At least 8 characters';
    if (!RegExp(r'[A-Z]').hasMatch(p)) return 'Add a capital letter';
    if (!RegExp(r'[a-z]').hasMatch(p)) return 'Add a small letter';
    if (!RegExp(r'\d').hasMatch(p)) return 'Add a number';
    if (!RegExp(r'''[!@#$%^&*()_+\-=\[\]{};':"\\|,.<>/?]''').hasMatch(p)) return 'Add a special character, e.g. @';
    return null;
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final email = _email.text.trim().toLowerCase();
    try {
      final app_user.User user = _signUp
          ? await _auth.signUpWithEmail(name: _name.text.trim(), email: email, password: _password.text, userType: widget.userType)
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

  InputDecoration _dec(String hint, {Widget? suffix}) => InputDecoration(
        filled: true,
        fillColor: AD.white,
        hintText: hint,
        hintStyle: const TextStyle(color: AD.mutedFg, fontSize: 14),
        errorStyle: const TextStyle(color: AD.gold),
        suffixIcon: suffix,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    const ink = TextStyle(fontSize: 14, color: AD.ink);
    final dim = AD.white.withValues(alpha: 0.75);
    return Scaffold(
      backgroundColor: AD.astro,
      appBar: AppBar(backgroundColor: AD.astro, foregroundColor: AD.white, elevation: 0),
      body: SafeArea(
        child: AutofillGroup(
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
              Text(_signUp ? 'Sign up$_roleLabel' : 'Log in with email', style: const TextStyle(color: AD.white, fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(_signUp ? 'Create your account with email and a password' : 'Use the email and password of your Astromate account',
                  style: TextStyle(color: dim, fontSize: 14)),
              const SizedBox(height: 24),
              if (_signUp) ...[
                TextFormField(
                  controller: _name,
                  style: ink,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  decoration: _dec('Full name'),
                  validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your name' : null,
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _email,
                style: ink,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                decoration: _dec('Email'),
                validator: (v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                style: ink,
                obscureText: _hidden,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                decoration: _dec('Password',
                    suffix: IconButton(
                      tooltip: _hidden ? 'Show password' : 'Hide password',
                      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: AD.mutedFg),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    )),
                validator: (v) => _signUp ? passwordProblem(v ?? '') : ((v ?? '').isEmpty ? 'Enter your password' : null),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AD.gold, fontSize: 13)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AD.gold,
                    foregroundColor: AD.astro,
                    disabledBackgroundColor: AD.gold.withValues(alpha: 0.5),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: _busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AD.astro))
                      : Text(_signUp ? 'SIGN UP' : 'LOG IN', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 8),
              if (!_signUp)
                TextButton(
                  onPressed: () => launchUrl(Uri.parse('https://astromate.online/forgot-password'), mode: LaunchMode.externalApplication),
                  child: Text('Forgot password?', style: TextStyle(color: dim)),
                ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _signUp = !_signUp;
                          _error = null;
                        }),
                child: Text(_signUp ? 'Already have an account? Log in' : 'New here? Sign up$_roleLabel',
                    style: const TextStyle(color: AD.gold, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
