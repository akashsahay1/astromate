import '../../services/api/bookings_api_service.dart';
import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../auth/auth_kit.dart';
import 'certificates_editor.dart';

class EditProfessionalInfoScreen extends StatefulWidget {
  const EditProfessionalInfoScreen({super.key});

  @override
  State<EditProfessionalInfoScreen> createState() =>
      _EditProfessionalInfoScreenState();
}

class _EditProfessionalInfoScreenState
    extends State<EditProfessionalInfoScreen> {
  late final AuthService _authService;
  final _formKey = GlobalKey<FormState>();

  final _bioController = TextEditingController();
  final _qualificationController = TextEditingController();

  int? _selectedExperience;
  final Set<String> _selectedLanguages = <String>{};
  final Set<String> _selectedSkills = <String>{};
  final List<String> _qualificationsList = [];

  List<String> _availableLanguages = [];
  List<String> _availableSkills = [];

  bool _isLoading = true;
  bool _isUpdating = false;
  bool _isAstrologer = false;
  bool _isAdminVerified = false; // Admin has approved the profile

  /// Check if profile is locked (astrologer approved by admin)
  bool get _isProfileLocked {
    return _isAstrologer && _isAdminVerified;
  }

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _loadData();
  }

  @override
  void dispose() {
    _bioController.dispose();
    _qualificationController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      // The saved profile is loaded even if the option lists fail (one try around both left the form
      // empty, and saving it then wiped the bio and skills)
      try {
        final options = await _authService.getAstrologerOptions();
        _availableLanguages = options['languages'] ?? [];
        _availableSkills = options['skills'] ?? [];
      } catch (_) {/* saved values below still show */}
      if (_authService.currentUser?.isPandit == true) {
        // Pandit "skills" are the pujas / mantra jaaps they perform, from the bookable catalogue
        try {
          final lists = await Future.wait([BookingsApi.services('puja'), BookingsApi.services('mantra')]);
          final names = {for (final l in lists) ...l.map((x) => x.nameEn)}.toList();
          if (names.isNotEmpty) _availableSkills = names;
        } catch (_) {/* keep the generic list */}
      }

      // Load user data
      final user = _authService.currentUser;
      if (user != null) {
        _bioController.text = user.bio ?? '';
        final years = user.experienceYears ?? 0;
        _selectedExperience = years >= 1 && years <= 50 ? years : null; // new accounts have 0, which is not a choice
        _isAstrologer = user.isAstrologer || user.isPandit; // pandits share the expert profile rules
        _isAdminVerified = user.isAdminVerified;

        // Parse languages
        if (user.languages != null && user.languages!.isNotEmpty) {
          _selectedLanguages.addAll(user.languages!);
        }

        // Parse skills
        if (user.skills != null && user.skills!.isNotEmpty) {
          _selectedSkills.addAll(user.skills!);
        }

        // Options failed to load: still show what's saved so it isn't dropped
        for (final l in _selectedLanguages) {
          if (!_availableLanguages.contains(l)) _availableLanguages = [..._availableLanguages, l];
        }
        for (final k in _selectedSkills) {
          if (!_availableSkills.contains(k)) _availableSkills = [..._availableSkills, k];
        }

        // Parse qualifications
        if (user.qualifications != null && user.qualifications!.isNotEmpty) {
          _qualificationsList.addAll(user.qualifications!);
        }
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // Validate selections
    if (_selectedLanguages.isEmpty) {
      showAmToast(context, 'Please select at least one language', tone: AmTone.danger);
      return;
    }

    if (!_isProfileLocked && _selectedSkills.length < 2) {
      showAmToast(context, 'Please select at least 2 skills', tone: AmTone.danger);
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      // After approval the server only accepts the bio, so send just that.
      final updateData = <String, dynamic>{
        'bio': _bioController.text.trim(),
        if (!_isProfileLocked) ...{
          'languages': _selectedLanguages.join(', '),
          'experience_years': _selectedExperience ?? 0,
          'skills': _selectedSkills.join(', '),
          'qualifications': _qualificationsList.isEmpty ? null : _qualificationsList.join(', '),
        },
      };

      await _authService.updateUserProfile(updateData);
      await _authService.refreshCurrentUser();

      if (mounted) {
        showAmToast(context, 'Professional details saved', tone: AmTone.success);
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) showAmToast(context, errorText(e, 'Failed to update profile'), tone: AmTone.danger);
    } finally {
      if (mounted) {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  void _addQualification() {
    if (_qualificationController.text.trim().isNotEmpty) {
      setState(() {
        _qualificationsList.add(_qualificationController.text.trim());
        _qualificationController.clear();
      });
    }
  }

  /// AmChips that can be shown read-only (approved profiles).
  Widget _chips(List<String> available, Set<String> selected, {bool locked = false}) {
    // Keep saved values visible even if they are no longer in the options list.
    final options = [...available, ...selected.where((s) => !available.contains(s))];
    if (options.isEmpty) return const Text('No options available', style: TextStyle(fontSize: 13, color: B.mute));
    final chips = AmChips(
      options: locked ? selected.toList() : options,
      selected: selected,
      onToggle: (o) => setState(() => selected.contains(o) ? selected.remove(o) : selected.add(o)),
    );
    return locked ? IgnorePointer(child: chips) : chips;
  }

  Widget _qualifications(bool locked) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!locked)
        AmField(
          label: 'Qualifications',
          controller: _qualificationController,
          hint: 'e.g. Jyotish Acharya, BHU',
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _addQualification(),
          suffix: IconButton(
            onPressed: _addQualification,
            tooltip: 'Add qualification',
            icon: const Icon(Icons.add_circle, color: B.red),
          ),
        )
      else
        overline('Qualifications'),
      if (_qualificationsList.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < _qualificationsList.length; i++)
            InputChip(
              label: Text(_qualificationsList[i], style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: B.ink)),
              backgroundColor: B.fill,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              onDeleted: locked ? null : () => setState(() => _qualificationsList.removeAt(i)),
              deleteIconColor: B.mute,
            ),
        ]),
      ] else if (locked)
        const Text('None added', style: TextStyle(fontSize: 13, color: B.mute)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final locked = _isProfileLocked;
    final isPandit = _authService.currentUser?.isPandit == true;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Professional details')),
      bottomNavigationBar: _isLoading
          ? null
          : AmDock(children: [AmButton('Save', loading: _isUpdating, onPressed: _isUpdating ? null : _updateProfile)]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (locked) ...[
                    const AmNote('Your profile is approved. You can update your bio; for anything else, contact support to change it.',
                        icon: Icons.lock_outline, tone: AmTone.neutral),
                    const SizedBox(height: 16),
                  ] else if (_isAstrologer && !_isAdminVerified) ...[
                    const AmNote("You can fill in missing details. Submitted details can't be changed while under review."),
                    const SizedBox(height: 16),
                  ],
                  AmField(
                    label: 'About you',
                    controller: _bioController,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    hint: 'Tell clients about yourself and your expertise',
                    onChanged: (_) => setState(() {}),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) return 'Please enter your bio';
                      if (value.trim().length < 50) return 'Bio should be at least 50 characters';
                      return null;
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6, right: 2),
                    child: Text(
                      '${_bioController.text.trim().length} / 50 minimum',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 12, color: _bioController.text.trim().length >= 50 ? B.success : B.mute),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FormField<int>(
                    initialValue: _selectedExperience,
                    validator: (_) => !locked && _selectedExperience == null ? 'Please select your experience' : null,
                    builder: (field) => AmSelect<int>(
                      label: 'Years of experience',
                      value: _selectedExperience,
                      options: List.generate(50, (i) => i + 1),
                      labelOf: (y) => '$y ${y == 1 ? 'year' : 'years'}',
                      hint: 'Select experience',
                      locked: locked,
                      errorText: field.errorText,
                      onChanged: (v) {
                        setState(() => _selectedExperience = v);
                        field.didChange(v);
                      },
                    ),
                  ),
                  overline(isPandit ? 'Puja specialties · pick at least 2' : 'Skills · pick at least 2'),
                  _chips(_availableSkills, _selectedSkills, locked: locked),
                  overline('Languages · pick at least 1'),
                  _chips(_availableLanguages, _selectedLanguages, locked: locked),
                  const SizedBox(height: 20),
                  _qualifications(locked),
                  const SizedBox(height: 20),
                  const CertificatesEditor(),
                ],
              ),
            ),
    );
  }
}
