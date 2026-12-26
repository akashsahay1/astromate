import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/enums.dart';
import 'auth_kit.dart';
import '../../models/user.dart' as app_user;
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// Roles that may use the mobile app (staff accounts are refused).
const appRoles = [UserRole.astrologer, UserRole.customer, UserRole.pandit, UserRole.merch];
/// Where to go after any app login (phone, Apple, …). Staff accounts never reach here (API refuses them).
void routeAfterLogin(BuildContext context, app_user.User user, {required bool isNew}) {
  if (user.isMerch) {
    // sellers see the complete-profile / under-review state on their dashboard too
    Navigator.pushNamedAndRemoveUntil(context, '/seller/home', (r) => false);
  } else if (user.isPandit) {
    // new or pending pandits see the complete-profile / under-review state on their dashboard
    Navigator.pushNamedAndRemoveUntil(context, '/pandit/home', (r) => false);
  } else if (user.isAstrologer) {
    Navigator.pushNamedAndRemoveUntil(context, '/home', (r) => false);
  } else if (isNew || (user.dateOfBirth == null && (user.placeOfBirth ?? '').isEmpty)) {
    // New customers add their name and birth details first (screen updates the logged-in profile)
    Navigator.pushNamedAndRemoveUntil(context, '/signup-completion', (r) => false,
        arguments: {if (user.name.isNotEmpty && user.name != 'Astromate user') 'name': user.name});
  } else {
    Navigator.pushNamedAndRemoveUntil(context, '/home', (r) => false);
  }
}

/// Phone / Email code login: [value] is an E.164 phone or an email. Opens after the code was sent;
/// [fixedCode] shows the "Testing: 000000" line (phones, until real SMS exists).
class LoginCodeScreen extends StatefulWidget {
  final String channel; // 'phone' | 'email'
  final String value;
  final bool fixedCode;
  final String userType; // 'customer' | 'astrologer' | 'pandit' | 'merch'
  final String? fullName;
  final String? username; // expert sign-up: public username to save on the new account
  const LoginCodeScreen({super.key, required this.channel, required this.value, this.fixedCode = false, this.userType = 'customer', this.fullName, this.username});

  @override
  State<LoginCodeScreen> createState() => _LoginCodeScreenState();
}

class _LoginCodeScreenState extends State<LoginCodeScreen> {
  final _auth = getIt<AuthService>();
  final _code = TextEditingController();
  late bool _fixed = widget.fixedCode;
  bool _busy = false;
  bool _resending = false;
  String? _error;
  int _wait = 30;
  Timer? _timer;

  bool get _email => widget.channel == 'email';

  @override
  void initState() {
    super.initState();
    _tick();
  }

  void _tick() {
    _timer?.cancel();
    setState(() => _wait = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_busy || _code.text.length != OtpBoxes.length) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await _auth.verifyLoginCode(widget.channel, widget.value, _code.text, userType: widget.userType, fullName: widget.fullName);
      if (!appRoles.contains(r.user.role)) {
        await _auth.signOut();
        throw Exception('This account type cannot use the mobile app.');
      }
      if (r.isNew && (widget.username ?? '').isNotEmpty) {
        try {
          await _auth.updateUserProfile({'username': widget.username});
        } catch (_) {/* keeps the automatic username; editable later in the profile */}
      }
      if (mounted) routeAfterLogin(context, r.user, isNew: r.isNew);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e));
      _code.clear();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_resending) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      _fixed = await _auth.sendLoginCode(widget.channel, widget.value);
      if (!mounted) return;
      _tick();
      showAmToast(context, 'A new code has been sent');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  String get _pretty {
    final p = widget.value;
    if (p.startsWith('+91') && p.length == 13) return '+91 ${p.substring(3, 8)} ${p.substring(8)}';
    return p;
  }

  @override
  Widget build(BuildContext context) {
    final n = _code.text.length;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: authAppBar(),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        AuthHeader(
          'Enter the code',
          subtitle: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('We sent a ${OtpBoxes.length}-digit code to '),
            Text(_pretty, style: const TextStyle(fontWeight: FontWeight.w700, color: B.ink)),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: const Text('Change', style: TextStyle(fontWeight: FontWeight.w600, color: B.red)),
            ),
          ]),
        ),
        const SizedBox(height: 24),
        OtpBoxes(
          controller: _code,
          enabled: !_busy,
          onChanged: (v) {
            setState(() {});
            if (v.length == OtpBoxes.length) _verify();
          },
        ),
        AuthError(_error),
        const SizedBox(height: 16),
        Center(
          child: _wait > 0
              ? Text('Resend code in 0:${_wait.toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 13, color: B.mute))
              : TextButton(
                  onPressed: _resending ? null : _resend,
                  child: const Text('Resend code', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.red)),
                ),
        ),
        if (_fixed || _email) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: B.yellow50, borderRadius: BorderRadius.circular(10), border: Border.all(color: B.yellow100)),
            child: Text(_fixed ? 'Testing: phone codes are 000000 for now.' : 'Check your inbox (and spam) for the code.',
                style: const TextStyle(fontSize: 12.5, color: B.warnInk)),
          ),
        ],
      ]),
      bottomNavigationBar: keyboardDock(context, [
        AmButton('Verify', loading: _busy, onPressed: n == OtpBoxes.length ? _verify : null),
      ]),
    );
  }
}

/// "Add" / "Change" next to the profile's mobile number or email ([channel] 'phone' | 'email'): asks for the
/// new one, sends it the same 6-digit code as login and saves it once the code is right. A number or email of
/// another account is refused by the API with a clear message. Returns true when the account was updated.
Future<bool> changeContact(BuildContext context, String channel) async {
  final changed = await showAmSheet<bool>(context,
      title: channel == 'email' ? 'Change email' : 'Change mobile number', child: (_) => _ContactForm(channel: channel));
  return changed == true;
}

class _ContactForm extends StatefulWidget {
  final String channel;
  const _ContactForm({required this.channel});
  @override
  State<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<_ContactForm> {
  final _auth = getIt<AuthService>();
  final _value = TextEditingController();
  final _code = TextEditingController();
  String? _sentTo; // set once the code is sent (second step)
  bool _fixed = false;
  bool _busy = false;
  String? _error;

  bool get _email => widget.channel == 'email';

  @override
  void dispose() {
    _value.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() fn) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final v = _value.text.trim();
    final problem = _email ? (RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v) ? null : 'Please enter a valid email address') : phoneProblem(v);
    if (problem != null) return setState(() => _error = problem);
    final target = _email ? v.toLowerCase() : '+91$v';
    await _run(() async {
      _fixed = await _auth.sendContactCode(widget.channel, target);
      setState(() => _sentTo = target);
    });
  }

  Future<void> _verify() => _run(() async {
        await _auth.verifyContactCode(widget.channel, _sentTo!, _code.text);
        if (mounted) Navigator.pop(context, true);
      });

  @override
  Widget build(BuildContext context) {
    final sent = _sentTo != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text(
          sent
              ? 'Enter the ${OtpBoxes.length}-digit code sent to $_sentTo.'
              : _email
                  ? 'We will send a ${OtpBoxes.length}-digit code to the new email. Your account moves to it once the code is verified.'
                  : 'We will send a ${OtpBoxes.length}-digit code to the new number. Your account moves to it once the code is verified; '
                      'the old number will no longer log in.',
          style: const TextStyle(fontSize: 13, color: B.mute, height: 1.4)),
      const SizedBox(height: 16),
      if (!sent)
        AmField(
          label: _email ? 'New email' : 'New mobile number',
          controller: _value,
          keyboardType: _email ? TextInputType.emailAddress : TextInputType.phone,
          prefix: _email ? null : const AmPrefixText('+91'),
          hint: _email ? 'you@example.com' : '10-digit number',
          inputFormatters: _email ? null : [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
          onSubmitted: (_) => _send(),
        )
      else ...[
        OtpBoxes(
          controller: _code,
          enabled: !_busy,
          onChanged: (v) {
            setState(() {});
            if (v.length == OtpBoxes.length) _verify();
          },
        ),
        const SizedBox(height: 10),
        Text(_fixed ? 'Testing: phone codes are 000000 for now.' : 'Check your inbox (and spam) for the code.',
            style: const TextStyle(fontSize: 12.5, color: B.warnInk)),
      ],
      AuthError(_error),
      const SizedBox(height: 16),
      sent
          ? AmButton('Verify', loading: _busy, onPressed: _code.text.length == OtpBoxes.length ? _verify : null)
          : AmButton('Send code', loading: _busy, onPressed: _send),
    ]);
  }
}
