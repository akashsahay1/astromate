import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
// Future API integration
// import '../../services/api/user_api_service.dart';
import '../../services/local/local_storage_service.dart';
import '../../services/service_locator.dart';

class ConsultationRate {
  final String type;
  final String displayName;
  final IconData icon;
  double currentRate;
  double? pendingRate;
  bool isEnabled;
  String description;

  ConsultationRate({required this.type, required this.displayName, required this.icon, required this.currentRate, this.pendingRate, required this.isEnabled, required this.description});
}

class AstrologerRateManagementScreen extends StatefulWidget {
  const AstrologerRateManagementScreen({super.key});

  @override
  State<AstrologerRateManagementScreen> createState() => _AstrologerRateManagementScreenState();
}

class _AstrologerRateManagementScreenState extends State<AstrologerRateManagementScreen> {
  // API services for future use
  // late UserApiService _userApiService;
  late LocalStorageService _localStorage;

  List<ConsultationRate> _rates = [];
  bool _isLoading = true;
  bool _isUpdating = false;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
    // _userApiService = getIt<UserApiService>();
    _localStorage = getIt<LocalStorageService>();
    _loadCurrentRates();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadCurrentRates() async {
    setState(() => _isLoading = true);

    try {
      // Load current rates from API (simulated for now)
      await Future.delayed(const Duration(milliseconds: 800));

      _rates = [
        ConsultationRate(type: 'chat', displayName: 'Chat Consultation', icon: Icons.chat_bubble_outline, currentRate: 5.0, isEnabled: true, description: 'Text-based consultation per minute'),
        ConsultationRate(type: 'voice_call', displayName: 'Voice Call', icon: Icons.call, currentRate: 8.0, isEnabled: true, description: 'Voice call consultation per minute'),
        ConsultationRate(type: 'video_call', displayName: 'Video Call', icon: Icons.videocam, currentRate: 12.0, isEnabled: true, description: 'Video call consultation per minute'),
      ];

      // Initialize controllers
      for (final rate in _rates) {
        _controllers[rate.type] = TextEditingController(text: rate.currentRate.toStringAsFixed(2));
      }
    } catch (e) {
      debugPrint('Error loading rates: $e');
      if (mounted) {
        showAmToast(context, 'Could not load your rates', tone: AmTone.danger);
      }
    }

    setState(() => _isLoading = false);
  }

  Future<void> _updateRates() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isUpdating = true);

    try {
      final token = await _localStorage.getAuthToken();
      if (token == null) {
        throw Exception('Authentication required');
      }

      final rateUpdates = <String, double>{};
      for (final rate in _rates) {
        final newRate = double.tryParse(_controllers[rate.type]!.text);
        if (newRate != null && newRate != rate.currentRate) {
          rateUpdates[rate.type] = newRate;
        }
      }

      if (rateUpdates.isEmpty) {
        if (mounted) {
          showAmToast(context, 'No changes to update', tone: AmTone.neutral);
        }
        setState(() => _isUpdating = false);
        return;
      }

      // Simulate API call
      await Future.delayed(const Duration(seconds: 2));

      // Update local state
      setState(() {
        for (final rate in _rates) {
          if (rateUpdates.containsKey(rate.type)) {
            rate.currentRate = rateUpdates[rate.type]!;
          }
        }
      });

      if (mounted) {
        showAmToast(context, 'Rates updated', tone: AmTone.success);
      }
    } catch (e) {
      debugPrint('Error updating rates: $e');
      if (mounted) {
        showAmToast(context, e.toString(), tone: AmTone.danger);
      }
    }

    setState(() => _isUpdating = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: const Text('Rates', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: B.ink)),
        backgroundColor: B.bg,
        foregroundColor: B.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _loadCurrentRates)],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AmGroup(children: [for (final r in _rates) _buildRateCard(r)]),
                  const SizedBox(height: 12),
                  const AmNote('Set your rate per minute for each way of consulting. Allowed: ₹1 to ₹1000 per minute.', icon: Icons.currency_rupee, tone: AmTone.neutral),
                  const SizedBox(height: 8),
                  Center(child: TextButton(onPressed: _isUpdating ? null : _resetRates, style: TextButton.styleFrom(foregroundColor: B.mute), child: const Text('Reset to current values'))),
                ],
              ),
            ),
      bottomNavigationBar: _isLoading ? null : AmDock(children: [AmButton('Save rates', loading: _isUpdating, onPressed: _updateRates)]),
    );
  }

  Widget _buildRateCard(ConsultationRate rate) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 34,
          height: 34,
          margin: const EdgeInsets.only(top: 4),
          decoration: BoxDecoration(color: rate.isEnabled ? B.red50 : B.fill, borderRadius: BorderRadius.circular(10)),
          child: Icon(rate.icon, size: 18, color: rate.isEnabled ? B.red : B.mute),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(rate.displayName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              Text(rate.isEnabled ? 'Now ₹${rate.currentRate.toStringAsFixed(0)} per minute' : 'Off', style: const TextStyle(color: B.mute, fontSize: 12)),
              if (rate.pendingRate != null)
                Text('Pending: ₹${rate.pendingRate!.toStringAsFixed(2)}/min', style: const TextStyle(color: B.warnInk, fontSize: 12)),
            ]),
          ),
        ),
        SizedBox(
          width: 96,
          child: TextFormField(
            controller: _controllers[rate.type],
            enabled: rate.isEnabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            cursorColor: B.red,
            decoration: InputDecoration(
              isDense: true,
              prefixText: '₹ ',
              filled: true,
              fillColor: rate.isEnabled ? B.surface : B.fill,
              errorMaxLines: 2,
              errorStyle: const TextStyle(fontSize: 11, color: B.red),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.line)),
              disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.fill)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.ink, width: 1.5)),
              errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.red, width: 1.5)),
              focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.red, width: 1.5)),
            ),
            validator: (value) {
              if (!rate.isEnabled) return null;
              if (value == null || value.isEmpty) return 'Rate is required';
              final rateValue = double.tryParse(value);
              if (rateValue == null) return 'Invalid rate';
              if (rateValue < 1) return 'Minimum rate is ₹1/min';
              if (rateValue > 1000) return 'Maximum rate is ₹1000/min';
              return null;
            },
          ),
        ),
        const SizedBox(width: 4),
        Switch(
          value: rate.isEnabled,
          onChanged: (value) => setState(() => rate.isEnabled = value),
          activeThumbColor: Colors.white,
          activeTrackColor: B.red,
        ),
      ]),
    );
  }

  void _resetRates() {
    for (final rate in _rates) {
      _controllers[rate.type]?.text = rate.currentRate.toStringAsFixed(2);
    }
    showAmToast(context, 'Values reset to current rates', tone: AmTone.neutral);
  }
}
