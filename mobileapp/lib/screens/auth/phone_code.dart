import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart' as fb;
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

/// Firebase phone login with a typed code or an Android auto-read [credential], then on to the user's home.
/// Throws with a message to show when it fails.
Future<void> phoneLogin(BuildContext context,
    {String? verificationId, String? code, fb.PhoneAuthCredential? credential, String userType = 'customer', String? fullName, String? username}) async {
  final auth = getIt<AuthService>();
  final r = await auth.confirmFirebasePhone(
      verificationId: verificationId, code: code, credential: credential, userType: userType, fullName: fullName);
  if (!appRoles.contains(r.user.role)) {
    await auth.signOut();
    throw Exception('This account type cannot use the mobile app.');
  }
  if (r.isNew && (username ?? '').isNotEmpty) {
    try {
      await auth.updateUserProfile({'username': username});
    } catch (_) {/* keeps the automatic username; editable later in the profile */}
  }
  if (context.mounted) routeAfterLogin(context, r.user, isNew: r.isNew);
}

/// 6-digit SMS code from Firebase phone auth.
class PhoneCodeScreen extends StatefulWidget {
  final String phone; // E.164
  final String verificationId;
  final int? resendToken;
  final String userType; // 'customer' | 'astrologer' | 'pandit' | 'merch'
  final String? fullName;
  final String? username; // expert sign-up: public username to save on the new account
  final bool changeNumber; // logged in already: verify this new number and move the account to it (pops true)
  const PhoneCodeScreen({super.key, required this.phone, required this.verificationId, this.resendToken, this.userType = 'customer', this.fullName, this.username, this.changeNumber = false});

  @override
  State<PhoneCodeScreen> createState() => _PhoneCodeScreenState();
}

class _PhoneCodeScreenState extends State<PhoneCodeScreen> {
  final _auth = getIt<AuthService>();
  final _code = TextEditingController();
  late String _verificationId = widget.verificationId;
  late int? _resendToken = widget.resendToken;
  bool _busy = false;
  bool _resending = false;
  String? _error;
  int _wait = 30;
  Timer? _timer;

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

  /// Typed code, or [auto] when Android reads the SMS itself (after a resend).
  Future<void> _verify([fb.PhoneAuthCredential? auto]) async {
    if (_busy || (auto == null && _code.text.length != OtpBoxes.length)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.changeNumber) {
        await _auth.changePhoneNumber(verificationId: _verificationId, code: _code.text, credential: auto);
        if (mounted) Navigator.pop(context, true);
      } else {
        await phoneLogin(context,
            verificationId: _verificationId, code: _code.text, credential: auto,
            userType: widget.userType, fullName: widget.fullName, username: widget.username);
      }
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
      _verificationId = await _auth.startFirebasePhone(widget.phone,
          resendToken: _resendToken, onResendToken: (t) => _resendToken = t, onAutoVerified: _verify);
      if (!mounted) return;
      _tick();
      showAmToast(context, 'A new code has been sent');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  String get _prettyPhone {
    final p = widget.phone;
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
            Text(_prettyPhone, style: const TextStyle(fontWeight: FontWeight.w700, color: B.ink)),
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
      ]),
      bottomNavigationBar: keyboardDock(context, [
        AmButton('Verify', loading: _busy, onPressed: n == OtpBoxes.length ? _verify : null),
      ]),
    );
  }
}

/// "Change" next to the locked mobile number: ask for the new number, send it a Firebase SMS code and
/// verify it on [PhoneCodeScreen]. Returns true when the account now uses the new number.
Future<bool> changeMobileNumber(BuildContext context) async {
  final changed = await showAmSheet<bool>(context, title: 'Change mobile number', child: (_) => const _NewNumberForm());
  return changed == true;
}

class _NewNumberForm extends StatefulWidget {
  const _NewNumberForm();
  @override
  State<_NewNumberForm> createState() => _NewNumberFormState();
}

class _NewNumberFormState extends State<_NewNumberForm> {
  final _auth = getIt<AuthService>();
  final _phone = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final digits = _phone.text.trim();
    final problem = phoneProblem(digits);
    if (problem != null) return setState(() => _error = problem);
    final e164 = '+91$digits';
    if (e164 == _auth.currentUser?.phone || digits == _auth.currentUser?.phone) {
      return setState(() => _error = 'This is already your number');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      int? resend;
      final id = await _auth.startFirebasePhone(e164, onResendToken: (t) => resend = t, onAutoVerified: _onAutoVerified);
      if (!mounted) return;
      final ok = await Navigator.push<bool>(context,
          MaterialPageRoute(builder: (_) => PhoneCodeScreen(phone: e164, verificationId: id, resendToken: resend, changeNumber: true)));
      if (mounted) Navigator.pop(context, ok == true);
    } catch (e) {
      // after an instant verification the send itself times out; that error is not news
      if (mounted && !_autoVerified) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _autoVerified = false;

  /// Android read the SMS itself: move the account to the number without the code screen.
  Future<void> _onAutoVerified(fb.PhoneAuthCredential credential) async {
    _autoVerified = true;
    try {
      await _auth.changePhoneNumber(credential: credential);
      // Pops the code screen if it is open (its push above then closes this sheet), else this sheet
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      const Text('We will send a ${OtpBoxes.length}-digit code to the new number. Your account moves to it once the code is verified; '
          'the old number will no longer log in.', style: TextStyle(fontSize: 13, color: B.mute, height: 1.4)),
      const SizedBox(height: 16),
      AmField(
        label: 'New mobile number',
        controller: _phone,
        keyboardType: TextInputType.phone,
        prefix: const AmPrefixText('+91'),
        hint: '10-digit number',
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
        onSubmitted: (_) => _send(),
      ),
      AuthError(_error),
      const SizedBox(height: 16),
      AmButton('Send code', loading: _busy, onPressed: _send),
    ]);
  }
}
