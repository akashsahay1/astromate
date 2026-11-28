import 'package:cupertino_ui/cupertino_ui.dart';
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

  void _triggerHaptic() {
    HapticFeedback.lightImpact();
  }

  void _triggerErrorHaptic() {
    HapticFeedback.heavyImpact();
  }

  String? _validateName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Name is required';
    }
    if (value.trim().length < 2) {
      return 'Name must be at least 2 characters';
    }
    return null;
  }

  String? _validateDateOfBirth() {
    if (_selectedDate == null) {
      return 'Date of birth is required';
    }

    // Must be at least 13 years old
    final now = DateTime.now();
    final age = now.year - _selectedDate!.year;
    if (age < 13) {
      return 'You must be at least 13 years old';
    }

    return null;
  }

  String? _validateTimeOfBirth() {
    if (_selectedTime == null) {
      return 'Time of birth is required';
    }
    return null;
  }

  String? _validatePlaceOfBirth() {
    if (_placeOfBirthController.text.trim().isEmpty) {
      return 'Place of birth is required';
    }
    return null;
  }

  /// Wheel picker in a bottom sheet with a Done button (same on iOS and Android).
  Future<DateTime?> _wheelSheet(String title, CupertinoDatePickerMode mode, DateTime initial) {
    FocusScope.of(context).unfocus();
    var picked = initial;
    return showAmSheet<DateTime>(
      context,
      title: title,
      child: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 210,
          child: CupertinoDatePicker(
            mode: mode,
            initialDateTime: initial,
            minimumDate: mode == CupertinoDatePickerMode.date ? DateTime(1900) : null,
            maximumDate: mode == CupertinoDatePickerMode.date ? DateTime.now() : null,
            onDateTimeChanged: (d) => picked = d,
          ),
        ),
        const SizedBox(height: 12),
        AmButton('Done', onPressed: () => Navigator.pop(ctx, picked)),
      ]),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await _wheelSheet('Date of birth', CupertinoDatePickerMode.date, _selectedDate ?? DateTime(now.year - 25, now.month, now.day));
    if (d == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(d.year, d.month, d.day);
      _dateText.text = DateFormat('d MMMM yyyy').format(_selectedDate!);
    });
  }

  Future<void> _pickTime() async {
    final t = _selectedTime ?? const TimeOfDay(hour: 12, minute: 0);
    final d = await _wheelSheet('Time of birth', CupertinoDatePickerMode.time, DateTime(2000, 1, 1, t.hour, t.minute));
    if (d == null || !mounted) return;
    setState(() {
      _selectedTime = TimeOfDay(hour: d.hour, minute: d.minute);
      _timeText.text = _selectedTime!.format(context);
    });
  }

  Future<void> _completeSignup() async {
    _triggerHaptic();

    // Validate
    if (!_formKey.currentState!.validate()) {
      _triggerErrorHaptic();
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
        await _authService.registerWithEmailPassword(
          name: _nameController.text.trim(),
          email: _args!['identifier'] as String,
          password: '',
          phone: '',
          role: 'customer',
          authType: 'google',
          googleIdToken: googleIdToken,
          googleAccessToken: _args!['google_access_token'] as String? ?? googleIdToken,
          gender: _selectedGender,
          dateOfBirth: _selectedDate,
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
          '/customer/home',
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        _triggerErrorHaptic();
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
                validator: _validateName,
              ),
              const SizedBox(height: 12),
              AmSegmented<String?>(
                options: const [('male', 'Male'), ('female', 'Female'), ('other', 'Other')],
                value: _selectedGender,
                onChanged: (g) {
                  _triggerHaptic();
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
                validator: (_) => _validateTimeOfBirth(),
              ),
              const SizedBox(height: 12),
              const Padding(
                padding: EdgeInsets.only(left: 2, bottom: 6),
                child: Text('Place of birth', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: B.ink2)),
              ),
              GooglePlacesAddressField(
                addressController: _placeOfBirthController,
                label: '',
                hint: 'City, state',
                restrictToCountry: true,
                countryCode: 'in',
                validator: (_) => _validatePlaceOfBirth(),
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
