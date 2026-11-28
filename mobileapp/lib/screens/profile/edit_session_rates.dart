import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/validation_patterns.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

class EditSessionRatesScreen extends StatefulWidget {
  const EditSessionRatesScreen({super.key});

  @override
  State<EditSessionRatesScreen> createState() => _EditSessionRatesScreenState();
}

class _EditSessionRatesScreenState extends State<EditSessionRatesScreen> {
  late final AuthService _authService;
  final _formKey = GlobalKey<FormState>();

  final _chatRateController = TextEditingController();
  final _callRateController = TextEditingController();
  final _videoRateController = TextEditingController();

  bool _isLoading = true;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _loadUserData();
  }

  @override
  void dispose() {
    _chatRateController.dispose();
    _callRateController.dispose();
    _videoRateController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    try {
      final user = _authService.currentUser;
      if (user != null) {
        _chatRateController.text = user.chatRate?.toString() ?? '';
        _callRateController.text = user.callRate?.toString() ?? '';
        _videoRateController.text = user.videoRate?.toString() ?? '';
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // Rates stay editable after approval; the server enforces what may change (and returns a plain message if not).
  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isUpdating = true);

    try {
      final updateData = <String, dynamic>{};
      if (_chatRateController.text.trim().isNotEmpty) updateData['chat_rate'] = double.parse(_chatRateController.text.trim());
      if (_callRateController.text.trim().isNotEmpty) updateData['call_rate'] = double.parse(_callRateController.text.trim());
      if (_videoRateController.text.trim().isNotEmpty) updateData['video_rate'] = double.parse(_videoRateController.text.trim());

      await _authService.updateUserProfile(updateData);
      await _authService.refreshCurrentUser();

      if (mounted) {
        showAmToast(context, 'Rates saved', tone: AmTone.success);
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      final errorMessage = ValidationPatterns.extractExceptionMessage(e.toString()) ?? 'Failed to update rates';
      if (mounted) {
        showAmToast(context, errorMessage, tone: AmTone.danger);
      }
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  String? _validateRate(String? value, String rateType) {
    if (value == null || value.trim().isEmpty) return 'Please enter $rateType rate';
    final rate = double.tryParse(value.trim());
    if (rate == null) return 'Please enter a valid number';
    if (rate < 1) return 'Rate must be at least ₹1';
    if (rate > 10000) return 'Rate cannot exceed ₹10,000';
    return null;
  }

  String _fmt(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  Widget _rateRow(IconData icon, String title, String type, TextEditingController c) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: B.red50, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: B.red),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: c,
              builder: (_, v, _) {
                final r = double.tryParse(v.text.trim());
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  Text(r == null ? 'Not set' : '₹${_fmt(r)} per minute', style: const TextStyle(color: B.mute, fontSize: 12)),
                ]);
              },
            ),
          ),
        ),
        SizedBox(
          width: 120,
          child: TextFormField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
            validator: (v) => _validateRate(v, type),
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: B.ink),
            cursorColor: B.red,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: B.surface,
              prefixText: '₹ ',
              prefixStyle: const TextStyle(color: B.mute, fontWeight: FontWeight.w600),
              hintText: '0',
              hintStyle: const TextStyle(color: B.faint),
              errorMaxLines: 3,
              errorStyle: const TextStyle(fontSize: 11, color: B.red),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.line)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.ink, width: 1.5)),
              errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.red, width: 1.5)),
              focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.red, width: 1.5)),
            ),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Consultation rates')),
      bottomNavigationBar: _isLoading
          ? null
          : AmDock(children: [AmButton('Save rates', loading: _isUpdating, onPressed: _isUpdating ? null : _updateProfile)]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  AmGroup(children: [
                    _rateRow(Icons.chat_bubble_outline, 'Chat', 'chat', _chatRateController),
                    _rateRow(Icons.phone_outlined, 'Voice call', 'call', _callRateController),
                    _rateRow(Icons.videocam_outlined, 'Video call', 'video', _videoRateController),
                  ]),
                  const SizedBox(height: 14),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _callRateController,
                    builder: (_, v, _) {
                      final r = double.tryParse(v.text.trim()) ?? 0;
                      // ponytail: preview assumes the default 25% platform commission; per-expert rates live only on the server.
                      final earn = (r * 10 * 0.75).floor();
                      return AmNote(
                        '',
                        icon: Icons.currency_rupee,
                        tone: AmTone.success,
                        child: Text.rich(
                          TextSpan(style: const TextStyle(fontSize: 13, color: B.success, height: 1.4), children: [
                            const TextSpan(text: 'You keep 75% (standard commission). '),
                            if (r > 0) ...[
                              TextSpan(text: 'A 10-minute call at ₹${_fmt(r)} earns you '),
                              TextSpan(text: '₹$earn', style: const TextStyle(fontWeight: FontWeight.w700)),
                              const TextSpan(text: '.'),
                            ],
                          ]),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  const Padding(
                    padding: EdgeInsets.only(left: 2),
                    child: Text('Allowed: ₹1 to ₹10,000 per minute.', style: TextStyle(fontSize: 12, color: B.mute)),
                  ),
                ],
              ),
            ),
    );
  }
}
