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

/// Where to go after any app login (phone, Apple, …). Staff accounts never reach here (API refuses them).
void routeAfterLogin(BuildContext context, app_user.User user, {required bool isNew}) {
  if (user.isMerch) {
    // sellers see the complete-profile / under-review state on their dashboard too
    Navigator.pushNamedAndRemoveUntil(context, '/seller/home', (r) => false);
  } else if (user.isPandit) {
    // new or pending pandits see the complete-profile / under-review state on their dashboard
    Navigator.pushNamedAndRemoveUntil(context, '/pandit/home', (r) => false);
  } else if (user.isAstrologer) {
    Navigator.pushNamedAndRemoveUntil(context, '/astrologer/dashboard', (r) => false);
  } else if (isNew || (user.dateOfBirth == null && (user.placeOfBirth ?? '').isEmpty)) {
    // New customers add their name and birth details first (screen updates the logged-in profile)
    Navigator.pushNamedAndRemoveUntil(context, '/signup-completion', (r) => false,
        arguments: {'identifier': user.phone ?? '', 'auth_type': 'phone', if (user.name.isNotEmpty && user.name != 'Astromate user') 'name': user.name});
  } else {
    Navigator.pushNamedAndRemoveUntil(context, '/customer/home', (r) => false);
  }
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

  Future<void> _verify() async {
    if (_code.text.length != 6 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.changeNumber) {
        await _auth.changePhoneNumber(verificationId: _verificationId, code: _code.text);
        if (mounted) Navigator.pop(context, true);
        return;
      }
      final r = await _auth.confirmFirebasePhone(
          verificationId: _verificationId, code: _code.text, userType: widget.userType, fullName: widget.fullName);
      if (!mounted) return;
      if (const [UserRole.astrologer, UserRole.customer, UserRole.pandit, UserRole.merch].contains(r.user.role)) {
        if (r.isNew && (widget.username ?? '').isNotEmpty) {
          try {
            await _auth.updateUserProfile({'username': widget.username});
          } catch (_) {/* keeps the automatic username; editable later in the profile */}
          if (!mounted) return;
        }
        routeAfterLogin(context, r.user, isNew: r.isNew);
      } else {
        await _auth.signOut();
        setState(() => _error = 'This account type cannot use the mobile app.');
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      _code.clear();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _error = null);
    try {
      _verificationId = await _auth.startFirebasePhone(widget.phone, resendToken: _resendToken, onResendToken: (t) => _resendToken = t);
      _tick();
      if (mounted) showAmToast(context, 'A new code has been sent');
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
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
      appBar: AppBar(backgroundColor: B.bg, foregroundColor: B.ink, elevation: 0, scrolledUnderElevation: 0),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        const Text('Enter the code', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: B.ink)),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Text('We sent a 6-digit code to ', style: TextStyle(fontSize: 14, color: B.mute)),
          Text(_prettyPhone, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.ink)),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Text('Change', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.red)),
          ),
        ]),
        const SizedBox(height: 24),
        // One hidden field drives six boxes, so iOS/Android SMS autofill still fills the whole code
        Stack(alignment: Alignment.center, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 6; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Container(
                width: 46,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i == n ? B.surface : B.fill,
                  borderRadius: BorderRadius.circular(12),
                  border: i == n ? Border.all(color: B.ink, width: 1.5) : null,
                ),
                child: Text(i < n ? _code.text[i] : '', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: B.ink)),
              ),
            ],
          ]),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: _code,
                autofocus: true,
                showCursor: false,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
                onChanged: (v) {
                  setState(() {});
                  if (v.length == 6) _verify();
                },
              ),
            ),
          ),
        ]),
        if (_error != null) Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: B.red, fontSize: 13, fontWeight: FontWeight.w500, height: 2.4)),
        const SizedBox(height: 16),
        Center(
          child: _wait > 0
              ? Text('Resend code in 0:${_wait.toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 13, color: B.mute))
              : TextButton(
                  onPressed: _resend,
                  child: const Text('Resend code', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.red)),
                ),
        ),
      ]),
      bottomNavigationBar: keyboardDock(context, [
        AmButton('Verify', loading: _busy, onPressed: n == 6 ? _verify : null),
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
    final digits = _phone.text.trim();
    if (digits.length != 10) return setState(() => _error = 'Enter your 10-digit mobile number');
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
      final id = await _auth.startFirebasePhone(e164, onResendToken: (t) => resend = t);
      if (!mounted) return;
      final ok = await Navigator.push<bool>(context,
          MaterialPageRoute(builder: (_) => PhoneCodeScreen(phone: e164, verificationId: id, resendToken: resend, changeNumber: true)));
      if (mounted) Navigator.pop(context, ok == true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      const Text('We will send a 6-digit code to the new number. Your account moves to it once the code is verified; '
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
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 8, left: 2), child: Text(_error!, style: const TextStyle(fontSize: 13, color: B.red))),
      const SizedBox(height: 16),
      AmButton('Send code', loading: _busy, onPressed: _send),
    ]);
  }
}
