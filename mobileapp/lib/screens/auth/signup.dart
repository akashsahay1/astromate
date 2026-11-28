import 'email_auth.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'phone_code.dart';
import 'package:flutter/services.dart';
import '../../common/themes/app_colors.dart';
import '../../common/themes/text_styles.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../../common/utils/error_handler.dart';
import '../../models/enums.dart';
import '../../models/user.dart' as app_user;

/// Simplified expert signup screen with just Name + Phone (or Google / Apple).
/// Used for "Join as Astrologer", "Join as Pandit" and "Join as Seller" ([role] 'astrologer' | 'pandit' | 'merch').
class AstrologerSignupScreen extends StatefulWidget {
  final String role;
  const AstrologerSignupScreen({super.key, this.role = 'astrologer'});

  @override
  State<AstrologerSignupScreen> createState() =>
      _AstrologerSignupScreenState();
}

class _AstrologerSignupScreenState
    extends State<AstrologerSignupScreen> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();

  late final AuthService _authService;

  // Animation controllers
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  // State
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _initializeAnimations();
  }

  void _initializeAnimations() {
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    ));
    _fadeController.forward();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  bool get _isPandit => widget.role == 'pandit';
  bool get _isMerch => widget.role == 'merch';
  String get _home => _isMerch ? '/seller/home' : _isPandit ? '/pandit/home' : '/astrologer/dashboard';
  bool _isRole(app_user.User u) => _isMerch ? u.isMerch : _isPandit ? u.isPandit : u.isAstrologer;

  void _triggerHaptic() {
    HapticFeedback.lightImpact();
  }

  Future<void> _continueWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final user = await _authService.signUpAstrologerWithGoogle(role: UserRoleExtension.fromString(widget.role));
      if (!mounted) return;
      if (_isRole(user)) {
        Navigator.pushNamedAndRemoveUntil(context, _home, (route) => false);
      } else {
        await _authService.signOut();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('This Google account is already registered with another account type. Use a different Google account.'),
        ));
      }
    } catch (e) {
      if (!mounted || e.toString().contains('USER_CANCELLED')) return;
      ErrorHandler.showError(context, ErrorHandler.handleError(e, context: 'astrologer-google-signup'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendOTP() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    _triggerHaptic();
    setState(() => _isLoading = true);

    try {
      final phone = '+91${_phoneController.text.replaceAll(RegExp(r'\D'), '')}';
      int? resendToken;
      final verificationId = await _authService.startFirebasePhone(phone, onResendToken: (t) => resendToken = t);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(
        builder: (_) => PhoneCodeScreen(
          phone: phone,
          verificationId: verificationId,
          resendToken: resendToken,
          userType: widget.role,
          fullName: _nameController.text.trim(),
        ),
      ));
    } catch (e) {
      _showSnackBar(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _continueWithApple() async {
    setState(() => _isLoading = true);
    try {
      final r = await _authService.signInWithApple(userType: widget.role);
      if (!mounted) return;
      if (_isRole(r.user)) {
        Navigator.pushNamedAndRemoveUntil(context, _home, (route) => false);
      } else {
        await _authService.signOut();
        _showSnackBar('This Apple ID is already registered with another account type. Use a different account.', isError: true);
      }
    } catch (e) {
      if (mounted && !e.toString().contains('canceled')) _showSnackBar(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.grey50,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(tooltip: 'Back', 
          onPressed: () {
            _triggerHaptic();
            Navigator.pop(context);
          },
          icon: const Icon(
            Icons.arrow_back_ios,
            color: AppColors.textPrimary,
            size: 22,
          ),
        ),
      ),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),

                  // Header
                  Text(
                    _isMerch ? 'Sell on Astromate' : _isPandit ? 'Join as Pandit' : 'Join as Astrologer',
                    style: AppTextStyles.heading2.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isMerch
                        ? 'Sell rudraksha, gemstones, yantras and other spiritual products to Astromate customers. Enter your name and phone number to get started.'
                        : _isPandit
                        ? 'Perform pujas and mantra jaap booked by Astromate customers. Enter your name and phone number to get started.'
                        : 'Enter your name and phone number to get started',
                    style: AppTextStyles.bodyLarge.copyWith(
                      color: AppColors.textSecondary,
                      letterSpacing: 0,
                    ),
                  ),

                  const SizedBox(height: 40),

                  // Name field
                  TextFormField(
                    controller: _nameController,
                    enabled: !_isLoading,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Full Name',
                      hintText: 'Enter your full name',
                      prefixIcon: const Icon(Icons.person_outline, color: AppColors.primary),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.grey300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.grey300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.primary, width: 2),
                      ),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.error, width: 2),
                      ),
                      filled: true,
                      fillColor: AppColors.white,
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter your name';
                      }
                      if (value.trim().length < 2) {
                        return 'Name must be at least 2 characters';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 20),

                  // Phone field
                  TextFormField(
                    controller: _phoneController,
                    enabled: !_isLoading,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Phone Number',
                      hintText: 'Enter 10-digit phone number',
                      prefixIcon: const Icon(Icons.phone_outlined, color: AppColors.primary),
                      prefixText: '+91 ',
                      prefixStyle: AppTextStyles.bodyLarge.copyWith(
                        color: AppColors.textPrimary,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.grey300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.grey300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.primary, width: 2),
                      ),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.error, width: 2),
                      ),
                      filled: true,
                      fillColor: AppColors.white,
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter your phone number';
                      }
                      final digitsOnly = value.replaceAll(RegExp(r'\D'), '');
                      if (digitsOnly.length != 10) {
                        return 'Phone number must be 10 digits';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 32),

                  // Send OTP Button
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _sendOTP,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 2,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(AppColors.white),
                              ),
                            )
                          : Text(
                              'Send OTP',
                              style: AppTextStyles.buttonLarge.copyWith(
                                color: AppColors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 20),
                  Row(children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('or', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary)),
                    ),
                    const Expanded(child: Divider()),
                  ]),
                  const SizedBox(height: 20),

                  if (Platform.isIOS) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton.icon(
                        onPressed: _isLoading ? null : _continueWithApple,
                        icon: const Icon(Icons.apple, size: 24),
                        label: const Text('Continue with Apple', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Google signup
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: OutlinedButton.icon(
                      onPressed: _isLoading ? null : _continueWithGoogle,
                      icon: const Icon(Icons.g_mobiledata, size: 32, color: AppColors.primary),
                      label: Text(
                        'Continue with Google',
                        style: AppTextStyles.buttonLarge.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.grey300),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: OutlinedButton.icon(
                      onPressed: _isLoading
                          ? null
                          : () => Navigator.push(context, MaterialPageRoute(builder: (_) => EmailAuthScreen(userType: widget.role, signUp: true))),
                      icon: const Icon(Icons.mail_outline, color: AppColors.primary),
                      label: Text(
                        'Continue with Email',
                        style: AppTextStyles.buttonLarge.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.grey300),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
