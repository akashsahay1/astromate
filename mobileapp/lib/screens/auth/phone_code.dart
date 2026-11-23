import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../common/design/astro_design.dart';
import '../../models/enums.dart';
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

/// 6-digit SMS code from Firebase phone auth (design: indigo sheet like the login screen).
class PhoneCodeScreen extends StatefulWidget {
  final String phone; // E.164
  final String verificationId;
  final int? resendToken;
  final String userType; // 'customer' | 'astrologer' | 'pandit' | 'merch'
  final String? fullName;
  const PhoneCodeScreen({super.key, required this.phone, required this.verificationId, this.resendToken, this.userType = 'customer', this.fullName});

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
      final r = await _auth.confirmFirebasePhone(
          verificationId: _verificationId, code: _code.text, userType: widget.userType, fullName: widget.fullName);
      if (!mounted) return;
      if (const [UserRole.astrologer, UserRole.customer, UserRole.pandit, UserRole.merch].contains(r.user.role)) {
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A new code has been sent')));
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final dim = AD.white.withValues(alpha: 0.75);
    return Scaffold(
      backgroundColor: AD.astro,
      appBar: AppBar(backgroundColor: AD.astro, foregroundColor: AD.white, elevation: 0),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
          const Text('OTP Verification', style: TextStyle(color: AD.white, fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Enter the 6-digit code sent to ${widget.phone}', style: TextStyle(color: dim, fontSize: 14)),
          const SizedBox(height: 28),
          Center(
            child: SizedBox(
              width: 260,
              child: TextField(
                controller: _code,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 28, letterSpacing: 12, fontWeight: FontWeight.w700, color: AD.ink),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AD.white,
                  hintText: '••••••',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
                onChanged: (v) {
                  setState(() {});
                  if (v.length == 6) _verify();
                },
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AD.gold, fontSize: 13)),
          ],
          const SizedBox(height: 22),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _code.text.length == 6 && !_busy ? _verify : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AD.gold,
                foregroundColor: AD.astro,
                disabledBackgroundColor: AD.gold.withValues(alpha: 0.5),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AD.astro))
                  : const Text('VERIFY OTP', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text("Didn't receive a code? ", style: TextStyle(color: dim, fontSize: 14)),
            TextButton(
              onPressed: _wait > 0 ? null : _resend,
              child: Text(_wait > 0 ? 'Resend in ${_wait}s' : 'Resend',
                  style: TextStyle(color: _wait > 0 ? dim : AD.gold, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.smartphone, size: 18),
            label: const Text('Change Mobile Number'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AD.white,
              side: BorderSide(color: AD.white.withValues(alpha: 0.6)),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ]),
      ),
    );
  }
}
