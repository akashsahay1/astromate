import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/service_locator.dart';
import '../../services/auth/auth_service.dart';
import 'auth_kit.dart';

/// Email code check for a logged-in user adding or changing their email (opened by EditPersonalInfoScreen
/// with `identifier` and optional `expiry_seconds`). Pops true once the code is verified; the caller then
/// saves the address with `email_verified: true` (the server accepts that for 30 minutes).
class OTPVerificationScreen extends StatefulWidget {
  const OTPVerificationScreen({super.key});

  @override
  State<OTPVerificationScreen> createState() => _OTPVerificationScreenState();
}

class _OTPVerificationScreenState extends State<OTPVerificationScreen> {
  final _auth = getIt<AuthService>();
  final _code = TextEditingController();
  String? _email;
  int _expiry = 300;
  int _cooldown = 30;
  bool _busy = false;
  bool _resending = false;
  String? _error;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_email != null) return; // runs again when a route opens over this one
    final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    _email = args?['identifier'] as String? ?? '';
    _start(args?['expiry_seconds'] as int? ?? 300);
  }

  void _start(int expiry) {
    _timer?.cancel();
    _expiry = expiry;
    _cooldown = 30;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {
        if (_expiry > 0) _expiry--;
        if (_cooldown > 0) _cooldown--;
      });
      if (_expiry == 0 && _cooldown == 0) t.cancel();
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
    final r = await _auth.verifyUnifiedOTP(identifier: _email!, otp: _code.text, authType: 'email');
    if (!mounted) return;
    if (r['success'] == true) return Navigator.pop(context, true);
    final left = r['remaining_attempts'];
    setState(() {
      _busy = false;
      _error = '${r['error'] ?? 'That code is incorrect'}${left != null ? ' ($left attempts left)' : ''}';
      _code.clear();
    });
  }

  Future<void> _resend() async {
    if (_resending || _cooldown > 0) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    final r = await _auth.sendUnifiedOTP(identifier: _email!, authType: 'email');
    if (!mounted) return;
    setState(() => _resending = false);
    if (r['success'] == true) {
      _code.clear();
      _start(r['expiry_seconds'] as int? ?? 300);
      showAmToast(context, 'A new code has been sent', tone: AmTone.success);
    } else {
      setState(() => _error = r['error']?.toString() ?? 'Could not send the code. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final expired = _expiry <= 0;
    final ready = _code.text.length == OtpBoxes.length;
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: B.bg,
        appBar: authAppBar(),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          AuthHeader(
            'Check your email',
            subtitle: Text.rich(TextSpan(children: [
              const TextSpan(text: 'Enter the ${OtpBoxes.length}-digit code we sent to '),
              TextSpan(text: _email, style: const TextStyle(color: B.ink, fontWeight: FontWeight.w700)),
            ])),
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
          const SizedBox(height: 18),
          Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text("Didn't get it? ", style: TextStyle(fontSize: 13, color: B.mute)),
            if (_resending)
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: B.red))
            else
              GestureDetector(
                onTap: _cooldown > 0 ? null : _resend,
                child: Text(_cooldown > 0 ? 'Resend in ${_cooldown}s' : 'Resend',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _cooldown > 0 ? B.faint : B.red)),
              ),
            Text(expired ? ' · Code expired' : ' · Code expires in ${_expiry ~/ 60}:${(_expiry % 60).toString().padLeft(2, '0')}',
                style: TextStyle(fontSize: 13, color: _expiry < 60 ? B.red : B.mute)),
          ]),
        ]),
        bottomNavigationBar: keyboardDock(context, [
          AmButton('Verify email', loading: _busy, onPressed: ready ? _verify : null),
        ]),
      ),
    );
  }
}
