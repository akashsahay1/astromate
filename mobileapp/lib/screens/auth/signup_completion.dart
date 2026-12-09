import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/widgets/google_places_address_field.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../../common/utils/error_handler.dart';
import 'auth_kit.dart';

class SignupCompletionScreen extends StatefulWidget {
  const SignupCompletionScreen({super.key});

  @override
  State<SignupCompletionScreen> createState() => _SignupCompletionScreenState();
}

class _SignupCompletionScreenState extends State<SignupCompletionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _placeOfBirthController = TextEditingController();
  final _dateText = TextEditingController();
  final _timeText = TextEditingController();
  late final AuthService _authService;

  DateTime? _selectedDate; // no fake defaults: birth details drive the user's chart
  TimeOfDay? _selectedTime;
  String? _selectedGender; // not pre-selected either

  bool _isLoading = false;
  Map<String, dynamic>? _args;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Runs again whenever a sheet opens over this route: prefill only once, or the typed name is lost
    if (_args != null) return;
    final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    _args = args;
    if (args != null) {
      // Pre-fill name if provided (e.g., from Google sign-in)
      if (args['name'] != null) {
        _nameController.text = args['name'];
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _placeOfBirthController.dispose();
    _dateText.dispose();
    _timeText.dispose();
    super.dispose();
  }

  String? _validateDateOfBirth() {
    final d = _selectedDate;
    if (d == null) return 'Date of birth is required';
    if (DateTime(d.year + 13, d.month, d.day).isAfter(DateTime.now())) return 'You must be at least 13 years old';
    return null;
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final d = await showBirthDateSheet(context, initial: _selectedDate);
    if (d == null || !mounted) return;
    setState(() {
      _selectedDate = d;
      _dateText.text = DateFormat('d MMMM yyyy').format(d);
    });
  }

  Future<void> _pickTime() async {
    FocusScope.of(context).unfocus();
    final t = await showBirthTimeSheet(context, initial: _selectedTime);
    if (t == null || !mounted) return;
    setState(() {
      _selectedTime = t;
      _timeText.text = t.format(context);
    });
  }

  Future<void> _completeSignup() async {
    HapticFeedback.lightImpact();

    // Validate
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Build profile data to update
      final profileData = <String, dynamic>{
        'full_name': _nameController.text.trim(),
        if (_selectedGender != null) 'gender': _selectedGender,
        'place_of_birth': _placeOfBirthController.text.trim(),
      };

      if (_selectedDate != null) {
        profileData['date_of_birth'] = _selectedDate!.toIso8601String();
      }

      if (_selectedTime != null) {
        profileData['time_of_birth'] =
            '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}';
      }

      // New Google user: not registered yet, so create the account first (this also logs in)
      final googleIdToken = _args?['google_id_token'] as String?;
      if (googleIdToken != null && !_authService.isLoggedIn) {
        await _authService.signUpWithGoogle(
          name: _nameController.text.trim(),
          email: _args!['identifier'] as String,
          idToken: googleIdToken,
          accessToken: _args!['google_access_token'] as String? ?? googleIdToken,
        );
      }

      // Update user profile (user is logged in after OTP verification or the Google registration above)
      await _authService.updateUserProfile(profileData);

      // Set flag for home screen to show success popup
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('show_profile_complete_popup', true);

      // Navigate to home
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/home',
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        HapticFeedback.heavyImpact();
        final appError = ErrorHandler.handleError(e, context: 'profile-update');
        ErrorHandler.showError(context, appError);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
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
              const AuthHeader('Your birth details', subtitle: Text('Used to prepare your kundli and horoscope.')),
              const SizedBox(height: 20),
              AmField(
                label: 'Full name',
                controller: _nameController,
                hint: 'Your full name',
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                validator: nameProblem,
              ),
              const SizedBox(height: 12),
              AmSegmented<String?>(
                options: const [('male', 'Male'), ('female', 'Female'), ('other', 'Other')],
                value: _selectedGender,
                onChanged: (g) {
                  HapticFeedback.lightImpact();
                  setState(() => _selectedGender = g);
                },
              ),
              const SizedBox(height: 12),
              AmField(
                label: 'Date of birth',
                controller: _dateText,
                hint: 'Select date',
                readOnly: true,
                onTap: _pickDate,
                suffix: const Icon(Icons.calendar_today_outlined, size: 18, color: B.faint),
                validator: (_) => _validateDateOfBirth(),
              ),
              const SizedBox(height: 12),
              AmField(
                label: 'Time of birth',
                controller: _timeText,
                hint: 'Select time',
                readOnly: true,
                onTap: _pickTime,
                helper: "Don't know the exact time? Pick your best guess.",
                suffix: const Icon(Icons.schedule, size: 18, color: B.faint),
                validator: (_) => _selectedTime == null ? 'Time of birth is required' : null,
              ),
              const SizedBox(height: 12),
              GooglePlacesAddressField(
                addressController: _placeOfBirthController,
                label: 'Place of birth',
                hint: 'City, state',
                restrictToCountry: true,
                countryCode: 'in',
                validator: (_) => _placeOfBirthController.text.trim().isEmpty ? 'Place of birth is required' : null,
              ),
            ],
          ),
        ),
        bottomNavigationBar: keyboardDock(context, [
          AmButton('Continue', loading: _isLoading, onPressed: _completeSignup),
        ]),
      ),
    );
  }
}
