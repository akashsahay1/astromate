import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/auth/auth_service.dart';
import '../../services/profile/profile_completion_service.dart';
import '../../services/service_locator.dart';
import '../../models/user.dart';
import 'edit_personal_info.dart';
import 'edit_professional_info.dart';
import 'edit_session_rates.dart';
import 'edit_bank_details.dart';
import 'edit_address.dart';
import 'edit_business_info.dart';

/// Step-by-step wizard to guide astrologers through profile completion after signup.
///
/// Steps:
/// 1. Email Verification (via EditPersonalInfoScreen)
/// 2. Professional Info (Bio, Skills, Languages)
/// 3. Session Rates
/// 4. Bank Details
class ProfileCompletionWizard extends StatefulWidget {
  /// If true, shows skip option for non-critical steps
  final bool allowSkip;

  /// Callback when wizard is completed
  final VoidCallback? onComplete;

  const ProfileCompletionWizard({
    super.key,
    this.allowSkip = true,
    this.onComplete,
  });

  @override
  State<ProfileCompletionWizard> createState() => _ProfileCompletionWizardState();
}

class _ProfileCompletionWizardState extends State<ProfileCompletionWizard> {
  late final AuthService _authService;
  late final ProfileCompletionService _profileCompletionService;

  int _currentStep = 0;
  bool _isLoading = true;
  User? _currentUser;

  late final bool _isPandit = getIt<AuthService>().currentUser?.isPandit ?? false;
  late final bool _isMerch = getIt<AuthService>().currentUser?.isMerch ?? false;
  // Pandits: no consultation rates; their address is needed for home pujas instead.
  // Sellers: contact details, business, pickup address, bank + PAN.
  late final List<_WizardStep> _steps = _isMerch
      ? const [
          _WizardStep(id: 'email', title: 'Contact details', description: 'Email verified, phone added', icon: Icons.contact_phone_outlined),
          _WizardStep(id: 'business', title: 'Business details', description: 'Shop name, GST (optional)', icon: Icons.storefront_outlined),
          _WizardStep(id: 'address', title: 'Pickup address', description: 'Where you ship orders from', icon: Icons.location_on_outlined),
          _WizardStep(id: 'bank', title: 'Bank & PAN', description: 'For payouts', icon: Icons.account_balance_outlined),
        ]
      : _allSteps.where((s) => !(_isPandit && s.id == 'rates')).toList(); // address is needed for every expert

  static const List<_WizardStep> _allSteps = [
    _WizardStep(id: 'email', title: 'Contact details', description: 'Email verified, phone added', icon: Icons.email_outlined),
    _WizardStep(id: 'professional', title: 'Professional details', description: 'Bio, skills, languages', icon: Icons.work_outline),
    _WizardStep(id: 'address', title: 'Address', description: 'Where you are based', icon: Icons.location_on_outlined),
    _WizardStep(id: 'rates', title: 'Rates', description: 'Chat, call and video', icon: Icons.currency_rupee),
    _WizardStep(id: 'bank', title: 'Bank & PAN', description: 'For payouts', icon: Icons.account_balance_outlined),
  ];

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _profileCompletionService = getIt<ProfileCompletionService>();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    _currentUser = await _authService.refreshCurrentUser();
    _profileCompletionService.updateUser(_currentUser);

    // Determine starting step based on completion status
    _determineCurrentStep();

    setState(() => _isLoading = false);
  }

  void _determineCurrentStep() {
    final i = _steps.indexWhere((st) => !_isStepComplete(st.id));
    _currentStep = i < 0 ? _steps.length : i; // all complete → wizard done
  }

  void _navigateToStep(int stepIndex) {
    if (stepIndex >= _steps.length) {
      // All steps completed
      _onWizardComplete();
      return;
    }

    final step = _steps[stepIndex];
    Widget? screen;

    switch (step.id) {
      case 'email':
        screen = const EditPersonalInfoScreen();
        break;
      case 'professional':
        screen = const EditProfessionalInfoScreen();
        break;
      case 'rates':
        screen = const EditSessionRatesScreen();
        break;
      case 'bank':
        screen = const EditBankDetailsScreen();
        break;
      case 'address':
        screen = const EditAddressScreen();
        break;
      case 'business':
        screen = const EditBusinessInfoScreen();
        break;
    }

    if (screen != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => screen!),
      ).then((_) {
        // Refresh data and check if step is now complete
        _loadData();
      });
    }
  }

  void _skipCurrentStep() {
    if (_currentStep < _steps.length - 1) {
      setState(() {
        _currentStep++;
      });
    } else {
      _onWizardComplete();
    }
  }

  void _onWizardComplete() {
    widget.onComplete?.call();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final done = !_isLoading && _currentStep >= _steps.length;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: const Text('Complete your profile'),
        leading: IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: _showExitConfirmation),
      ),
      bottomNavigationBar: _isLoading
          ? null
          : AmDock(children: [
              if (done)
                AmButton('Go to dashboard', onPressed: _onWizardComplete)
              else ...[
                AmButton('Continue: ${_steps[_currentStep].title}', onPressed: () => _navigateToStep(_currentStep)),
                if (widget.allowSkip && _currentStep < _steps.length - 1)
                  AmButton('Skip for now', kind: AmButtonKind.text, onPressed: _skipCurrentStep),
              ],
            ]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (done) ...[
                  const AmNote('Your profile is complete. Our team will review your information and verify your account shortly.',
                      icon: Icons.check_circle_outline, tone: AmTone.success),
                  const SizedBox(height: 16),
                ],
                AmProgress(
                  done: _doneCount,
                  total: _steps.length,
                  label: '${(_doneCount * 100 / _steps.length).round()}%',
                ),
                const SizedBox(height: 16),
                AmGroup(children: [
                  for (var i = 0; i < _steps.length; i++) _buildStepRow(i),
                ]),
              ],
            ),
    );
  }

  int get _doneCount => _steps.where((s) => _isStepComplete(s.id)).length;

  Widget _buildStepRow(int index) {
    final step = _steps[index];
    final ok = _isStepComplete(step.id);
    final current = index == _currentStep;
    return Semantics(
      button: true,
      label: '${step.title}, ${ok ? 'done' : 'not done'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _navigateToStep(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ok ? B.success : null,
                border: ok ? null : Border.all(color: current ? B.red : B.line, width: 2),
              ),
              child: ok ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(step.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: B.ink)),
                Text(step.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: B.mute, fontSize: 12)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: B.faint, size: 20),
          ]),
        ),
      ),
    );
  }

  bool _isStepComplete(String stepId) {
    switch (stepId) {
      case 'email':
        return _profileCompletionService.isEmailVerified;
      case 'professional':
        return _profileCompletionService.isProfessionalInfoComplete;
      case 'rates':
        return _profileCompletionService.isRatesComplete;
      case 'bank':
        return _profileCompletionService.isBankDetailsComplete;
      case 'address':
        return _profileCompletionService.isAddressComplete;
      case 'business':
        return _profileCompletionService.isBusinessInfoComplete;
      default:
        return false;
    }
  }

  Future<void> _showExitConfirmation() async {
    final r = await showAmDialog(context,
        icon: Icons.logout,
        title: 'Leave profile setup?',
        message: "You can finish it later. Until your profile is complete and verified, you can't ${_isMerch ? 'sell products' : 'accept ${_isPandit ? 'puja bookings' : 'consultations'}'}.",
        primary: 'Continue setup',
        secondary: 'Leave for now');
    if (r == false && mounted) Navigator.of(context).pop();
  }
}

class _WizardStep {
  final String id;
  final String title;
  final String description;
  final IconData icon;

  const _WizardStep({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
  });
}
