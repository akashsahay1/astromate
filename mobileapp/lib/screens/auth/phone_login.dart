import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import 'auth_kit.dart';
import '../../services/service_locator.dart';
import '../../services/auth/auth_service.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  late final AuthService _authService;

  String get _completePhoneNumber => '+91${_phoneController.text.trim()}'; // ponytail: India only, like the other phone screens
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _sendOTP() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      final result = await _authService.sendOTPForLogin(_completePhoneNumber);

      if (result['success']) {
        if (mounted) {
          // Navigate to OTP verification screen
          Navigator.pushNamed(
            context,
            '/otp-verification',
            arguments: {
              'phone_number': _completePhoneNumber,
              'is_login': true, // Flag to indicate this is login flow
            },
          );
        }
      } else {
        _toast(result['error'] ?? 'Failed to send OTP', isError: true);
      }
    } catch (e) {
      _toast('Error: ${e.toString()}', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _toast(String message, {bool isError = false}) {
    showAmToast(context, message, tone: isError ? AmTone.danger : AmTone.success);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: B.bg,
        appBar: authAppBar(),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              const AuthHeader('Log in with phone'),
              const SizedBox(height: 16),
              AmField(
                label: 'Mobile number',
                controller: _phoneController,
                hint: '10-digit number',
                autofocus: true,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                prefix: const AmPrefixText('+91'),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                helper: "We'll send you a one-time code by SMS.",
                onSubmitted: (_) => _sendOTP(),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Please enter your phone number';
                  if (v.length < 10) return 'Phone number must be 10 digits';
                  return null;
                },
              ),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: B.mute), children: [
                    TextSpan(text: "Don't have an account? "),
                    TextSpan(text: 'Sign up', style: TextStyle(color: B.red, fontWeight: FontWeight.w700)),
                  ])),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: keyboardDock(context, [
          AmButton('Send code', loading: _isLoading, onPressed: _sendOTP),
        ]),
      ),
    );
  }
}
