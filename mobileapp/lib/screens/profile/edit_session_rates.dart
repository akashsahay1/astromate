import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/enums.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../auth/auth_kit.dart';

// Same limits as the server (admin/src/lib/rate-validation.ts RATE_LIMITS)
const _limits = {'chat': (5, 500), 'call': (10, 1000), 'video': (15, 1500)};
const _rateTypes = [('chat', 'Chat', Icons.chat_bubble_outline), ('call', 'Voice call', Icons.phone_outlined), ('video', 'Video call', Icons.videocam_outlined)];

String? _validateRate(String? value, String rateType) {
  if (value == null || value.trim().isEmpty) return 'Please enter $rateType rate';
  final rate = double.tryParse(value.trim());
  if (rate == null) return 'Please enter a valid number';
  final (min, max) = _limits[rateType]!;
  if (rate < min || rate > max) return '₹$min to ₹$max';
  return null;
}

String _fmt(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

/// Server's own message for a failed request (e.g. "You already have a request under review").
String _serverMessage(Object e, String fallback) {
  if (e is DioException) {
    final d = e.response?.data;
    if (d is Map && d['message'] is String) return d['message'] as String;
  }
  return errorText(e, fallback);
}

/// "₹ 30" number field with the rate limits.
Widget _rupeeField(TextEditingController c, String type) => SizedBox(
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
    );

/// Rates screen. Before approval the three rates are editable (also a step of the profile wizard).
/// After approval they are locked: the astrologer sends a rate change request that the team approves.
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

  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _loadUserData();
    if (_locked) _loadRequests();
  }

  @override
  void dispose() {
    _chatRateController.dispose();
    _callRateController.dispose();
    _videoRateController.dispose();
    super.dispose();
  }

  void _loadUserData() {
    final user = _authService.currentUser;
    _chatRateController.text = user?.chatRate?.toString() ?? '';
    _callRateController.text = user?.callRate?.toString() ?? '';
    _videoRateController.text = user?.videoRate?.toString() ?? '';
  }

  // Before approval only; afterwards the screen is locked and changes go through a rate change request.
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
      if (mounted) showAmToast(context, errorText(e, 'Failed to update rates'), tone: AmTone.danger);
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  TextEditingController _controller(String type) => switch (type) { 'chat' => _chatRateController, 'call' => _callRateController, _ => _videoRateController };

  Widget _rateRow(IconData icon, String title, String type) {
    final c = _controller(type);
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
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              if (_locked)
                const Text('per minute', style: TextStyle(color: B.mute, fontSize: 12))
              else
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: c,
                  builder: (_, v, _) {
                    final r = double.tryParse(v.text.trim());
                    return Text(r == null ? 'Not set' : '₹${_fmt(r)} per minute', style: const TextStyle(color: B.mute, fontSize: 12));
                  },
                ),
            ]),
          ),
        ),
        if (_locked)
          // Locked after approval: shown, not editable
          Semantics(
            label: '$title ₹${c.text.isEmpty ? '0' : c.text} per minute, locked',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(10)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('₹${c.text.isEmpty ? '0' : _fmt(double.parse(c.text))}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
                const SizedBox(width: 6),
                const Icon(Icons.lock_outline, size: 14, color: B.mute),
              ]),
            ),
          )
        else
          _rupeeField(c, type),
      ]),
    );
  }

  // ── After approval: rate change requests ──

  bool get _locked => _authService.currentUser?.verificationStatus == VerificationStatus.verified;
  List<Map<String, dynamic>>? _requests;
  Map<String, dynamic>? get _pending => _requests?.where((r) => r['status'] == 'pending').firstOrNull;

  Future<void> _loadRequests() async {
    try {
      final d = (await getIt<Dio>().get('/astrologers/rate-requests')).data;
      if (!mounted) return;
      setState(() => _requests = [for (final r in (d['requests'] as List? ?? [])) Map<String, dynamic>.from(r as Map)]);
    } catch (_) {
      if (mounted) setState(() => _requests = const []); // screen still works; the server checks again on send
    }
  }

  Future<void> _openRequestSheet() async {
    final u = _authService.currentUser;
    final sent = await showAmSheet<bool>(
      context,
      title: 'Request new rates',
      child: (_) => _RateRequestSheet(current: {'chat': u?.chatRate ?? 0, 'call': u?.callRate ?? 0, 'video': u?.videoRate ?? 0}),
    );
    if (sent == true && mounted) {
      showAmToast(context, 'Request sent to the Astromate team', tone: AmTone.success);
      _loadRequests();
    }
  }

  Future<void> _withdraw() async {
    final ok = await showAmDialog(context, title: 'Withdraw this request?', message: 'Your current rates stay the same. You can send a new request any time.',
        primary: 'Withdraw', secondary: 'Keep it');
    if (ok != true) return;
    try {
      await getIt<Dio>().delete('/astrologers/rate-requests');
      if (mounted) showAmToast(context, 'Request withdrawn');
    } catch (e) {
      if (mounted) showAmToast(context, _serverMessage(e, 'Could not withdraw the request'), tone: AmTone.danger);
    }
    _loadRequests();
  }

  static String _changes(Map r) {
    final cur = Map<String, dynamic>.from(r['current'] as Map), req = Map<String, dynamic>.from(r['requested'] as Map);
    final parts = [
      for (final (k, label, _) in _rateTypes)
        if (num.parse('${cur[k]}') != num.parse('${req[k]}')) '$label ₹${_fmt(num.parse('${cur[k]}'))} → ₹${_fmt(num.parse('${req[k]}'))}',
    ];
    return parts.isEmpty ? 'No change' : parts.join(' · ');
  }

  static String _date(Object? iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]}';
  }

  Widget _pendingCard(Map<String, dynamic> r) {
    final cur = Map<String, dynamic>.from(r['current'] as Map), req = Map<String, dynamic>.from(r['requested'] as Map);
    return AmCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Row(children: [
          Expanded(child: Text('Rate change request', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
          AmBadge('Under review', tone: AmTone.warn),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          for (final (k, label, _) in _rateTypes) ...[
            if (k != 'chat') const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: B.bg, borderRadius: BorderRadius.circular(10)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label.split(' ').first, style: const TextStyle(fontSize: 11.5, color: B.mute)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('₹${_fmt(num.parse('${cur[k]}'))} → ₹${_fmt(num.parse('${req[k]}'))}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 10),
        Text('Sent ${_date(r['created_at'])}. We usually reply within 2 working days. Your current rates below stay live until then.',
            style: const TextStyle(fontSize: 12.5, color: B.mute, height: 1.45)),
      ]),
    );
  }

  Widget _pastRequests() {
    final past = (_requests ?? []).where((r) => r['status'] == 'approved' || r['status'] == 'rejected').take(3).toList();
    if (past.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 18),
      const Padding(
        padding: EdgeInsets.only(left: 2, bottom: 8),
        child: Text('PAST REQUESTS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: B.mute, letterSpacing: .5)),
      ),
      AmGroup(children: [
        for (final r in past)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_changes(r), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  Text('Requested ${_date(r['created_at'])} · ${r['status']} ${_date(r['decided_at'])}',
                      style: const TextStyle(fontSize: 12, color: B.mute)),
                  if (r['status'] == 'rejected' && (r['reject_reason'] ?? '').toString().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Reason: ${r['reject_reason']}', style: const TextStyle(fontSize: 12, color: B.ink2, height: 1.4)),
                    ),
                ]),
              ),
              const SizedBox(width: 10),
              AmBadge(r['status'] == 'approved' ? 'Approved' : 'Not approved', tone: r['status'] == 'approved' ? AmTone.success : AmTone.danger),
            ]),
          ),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final locked = _locked;
    final pending = _pending;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Consultation rates')),
      bottomNavigationBar: AmDock(children: [
        if (!locked)
          AmButton('Save rates', loading: _isUpdating, onPressed: _isUpdating ? null : _updateProfile)
        else if (pending != null) ...[
          const AmButton('Request under review'),
          AmButton('Withdraw request', kind: AmButtonKind.text, onPressed: _withdraw),
        ] else
          AmButton('Request rate change', icon: const Icon(Icons.edit_outlined), onPressed: _requests == null ? null : _openRequestSheet),
      ]),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (locked) ...[
              if (pending != null)
                _pendingCard(pending)
              else
                const AmNote('Your rates are locked after approval. To change them, send a request and the Astromate team will review it.',
                    icon: Icons.lock_outline),
              const SizedBox(height: 14),
            ],
            AmGroup(children: [for (final (k, label, icon) in _rateTypes) _rateRow(icon, label, k)]),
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
                  tone: AmTone.neutral, // informational, not a success
                  child: Text.rich(
                    TextSpan(style: const TextStyle(fontSize: 13, color: B.ink2, height: 1.4), children: [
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
            if (!locked) ...[
              const SizedBox(height: 10),
              const Padding(
                padding: EdgeInsets.only(left: 2),
                child: Text('Allowed per minute: chat ₹5–500, voice ₹10–1,000, video ₹15–1,500.', style: TextStyle(fontSize: 12, color: B.mute)),
              ),
            ],
            if (locked) _pastRequests(),
          ],
        ),
      ),
    );
  }
}

/// "Request new rates" sheet: the three new rates and a required message, sent to the team.
class _RateRequestSheet extends StatefulWidget {
  final Map<String, double> current;
  const _RateRequestSheet({required this.current});

  @override
  State<_RateRequestSheet> createState() => _RateRequestSheetState();
}

class _RateRequestSheetState extends State<_RateRequestSheet> {
  final _form = GlobalKey<FormState>();
  late final _c = {for (final (k, _, _) in _rateTypes) k: TextEditingController(text: _fmt(widget.current[k] ?? 0))};
  final _message = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    if (_rateTypes.every((t) => double.parse(_c[t.$1]!.text) == (widget.current[t.$1] ?? 0))) {
      showAmToast(context, 'These are your current rates. Change at least one.', tone: AmTone.danger);
      return;
    }
    setState(() => _sending = true);
    try {
      await getIt<Dio>().post('/astrologers/rate-requests', data: {
        for (final (k, _, _) in _rateTypes) '${k}_rate': double.parse(_c[k]!.text),
        'message': _message.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showAmToast(context, _serverMessage(e, 'Could not send the request'), tone: AmTone.danger);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const Text('The Astromate team checks every request. Your current rates stay live until it is approved.',
            style: TextStyle(fontSize: 13, color: B.mute, height: 1.45)),
        const SizedBox(height: 14),
        for (final (k, label, _) in _rateTypes)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    Text('Now ₹${_fmt(widget.current[k] ?? 0)} · allowed ₹${_limits[k]!.$1}–${_limits[k]!.$2}',
                        style: const TextStyle(fontSize: 12, color: B.mute)),
                  ]),
                ),
              ),
              _rupeeField(_c[k]!, k),
            ]),
          ),
        const SizedBox(height: 4),
        const Text('Message to the team', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        const SizedBox(height: 6),
        TextFormField(
          controller: _message,
          minLines: 3,
          maxLines: 5,
          maxLength: 1000,
          textCapitalization: TextCapitalization.sentences,
          validator: (v) => (v ?? '').trim().length < 10 ? 'Tell us why the new rates are fair (at least 10 characters)' : null,
          decoration: InputDecoration(
            hintText: 'e.g. More experience, fully booked most evenings',
            hintStyle: const TextStyle(color: B.faint, fontSize: 13.5),
            counterText: '',
            filled: true,
            fillColor: B.surface,
            errorMaxLines: 2,
            contentPadding: const EdgeInsets.all(12),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.line)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.ink, width: 1.5)),
            errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.red, width: 1.5)),
            focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: const BorderSide(color: B.red, width: 1.5)),
          ),
        ),
        const SizedBox(height: 16),
        AmButton('Send request', icon: const Icon(Icons.send_outlined), loading: _sending, onPressed: _sending ? null : _send),
        const SizedBox(height: 4),
        AmButton('Cancel', kind: AmButtonKind.text, onPressed: () => Navigator.of(context).pop(false)),
      ]),
    );
  }
}
