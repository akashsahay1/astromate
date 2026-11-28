import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/socket/socket_service.dart';
import '../../services/webrtc/webrtc_service.dart';
import '../../services/audio/ringtone_service.dart';
import '../../services/notifications/notification_service.dart';
import '../../services/service_locator.dart';
import 'active_call.dart';

class IncomingCallScreen extends StatefulWidget {
  final Map<String, dynamic> callData;

  const IncomingCallScreen({
    super.key,
    required this.callData,
  });

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  late final SocketService _socketService;
  late final WebRTCService _webrtcService;
  late final RingtoneService _ringtoneService;

  bool _isAnswering = false;
  bool _isRejecting = false;
  StreamSubscription? _endedSub;
  Timer? _missedTimer;

  bool _isMine(Map<String, dynamic> d) => (d['session_id'] ?? d['sessionId'])?.toString() == _sessionId;

  /// Caller hung up / call timed out: stop ringing and close (it used to ring forever)
  void _closeBecauseGone() {
    if (!mounted || _isAnswering) return;
    _ringtoneService.stopRingtone();
    NotificationService().endCallKit();
    Navigator.of(context).pop();
  }

  // Helper getters to support both snake_case and camelCase
  String get _callType =>
      (widget.callData['call_type'] ?? widget.callData['callType'])?.toString() ?? 'voice';
  String get _callerName =>
      (widget.callData['caller_name'] ?? widget.callData['callerName'])?.toString() ?? 'Incoming Call...';
  String? get _callerProfileImage =>
      (widget.callData['caller_profile_image'] ?? widget.callData['callerProfileImage'])?.toString();
  String get _sessionId =>
      (widget.callData['session_id'] ?? widget.callData['sessionId'])?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _socketService = getIt<SocketService>();
    _webrtcService = getIt<WebRTCService>();
    _ringtoneService = getIt<RingtoneService>();

    // Debug the callData we received
    debugPrint('📱 IncomingCallScreen callData: ${widget.callData}');

    // Provide haptic feedback
    HapticFeedback.heavyImpact();

    // Start ringtone
    _ringtoneService.startRingtone();

    _endedSub = _socketService.callEndedStream.where(_isMine).listen((_) => _closeBecauseGone());
    // Same 45s window the push notification uses; after that it's a missed call
    _missedTimer = Timer(const Duration(seconds: 45), () {
      if (_isAnswering || _isRejecting) return;
      _socketService.rejectCallSession(_sessionId, reason: 'missed').catchError((_) {});
      _closeBecauseGone();
    });
  }

  @override
  void dispose() {
    _endedSub?.cancel();
    _missedTimer?.cancel();
    _ringtoneService.stopRingtone();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = _callType == 'video';
    return Scaffold(
      backgroundColor: B.night,
      body: Container(
        // Dark warm screen with a deep-red glow (was violet)
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -1.1),
            radius: 1.3,
            colors: [B.nightRed, B.night],
            stops: [0, 0.6],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 30, 16, 40),
            child: Column(
              children: [
                Text(
                  'Astromate · ${isVideo ? 'Video call' : 'Voice call'}',
                  style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.7)),
                ),
                const Spacer(),
                _buildCallerInfo(isVideo),
                const Spacer(flex: 2),
                _buildCallActions(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCallerInfo(bool isVideo) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 8),
            boxShadow: [BoxShadow(color: B.red.withValues(alpha: 0.35), blurRadius: 40, spreadRadius: 4)],
          ),
          child: ClipOval(
            child: _callerProfileImage != null
                ? Image.network(
                    _callerProfileImage!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return _buildDefaultAvatar();
                    },
                  )
                : _buildDefaultAvatar(),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          _callerName,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          isVideo ? 'Incoming video call…' : 'Incoming voice call…',
          style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.7)),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildDefaultAvatar() {
    final initials = _callerName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join().toUpperCase();
    return Container(
      color: B.yellow,
      alignment: Alignment.center,
      child: Text(initials.isEmpty ? '?' : initials,
          style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700, color: B.ink)),
    );
  }

  Widget _buildCallActions() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Decline left
        _buildActionButton(
          onPressed: _isAnswering ? null : _rejectCall,
          backgroundColor: B.red,
          icon: Icons.call_end,
          label: 'Decline',
          isLoading: _isRejecting,
        ),
        const SizedBox(width: 70),
        // Answer right
        _buildActionButton(
          onPressed: _isRejecting ? null : _answerCall,
          backgroundColor: B.success,
          icon: _callType == 'video' ? Icons.videocam : Icons.call,
          label: 'Answer',
          isLoading: _isAnswering,
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required VoidCallback? onPressed,
    required Color backgroundColor,
    required IconData icon,
    required String label,
    bool isLoading = false,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onPressed != null
              ? () {
                  HapticFeedback.mediumImpact();
                  onPressed();
                }
              : null,
          child: Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: onPressed == null
                  ? backgroundColor.withValues(alpha: 0.5)
                  : backgroundColor,
            ),
            child: Center(
              child: isLoading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        strokeWidth: 2.5,
                      ),
                    )
                  : Icon(
                      icon,
                      color: Colors.white,
                      size: 28,
                    ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.9), fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

  void _rejectCall() async {
    if (_isRejecting || _isAnswering) return;

    setState(() {
      _isRejecting = true;
    });

    try {
      // Stop ringtone
      _ringtoneService.stopRingtone();

      // End CallKit notification (if shown)
      await NotificationService().endCallKit();

      // Provide haptic feedback
      HapticFeedback.mediumImpact();

      // Send reject call event using SocketService method
      await _socketService.rejectCallSession(_sessionId, reason: 'rejected');

      // Close the screen
      if (mounted) {
        Navigator.of(context).pop();
      }

    } catch (e) {
      debugPrint('❌ Failed to reject call: $e');
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  void _answerCall() async {
    if (_isAnswering || _isRejecting) return;

    setState(() {
      _isAnswering = true;
    });

    try {
      // Stop ringtone
      _ringtoneService.stopRingtone();

      // Provide haptic feedback
      HapticFeedback.mediumImpact();

      // Initialize WebRTC renderers (but don't create peer connection yet)
      await _webrtcService.initialize();

      debugPrint('📞 WebRTC initialized, navigating to ActiveCallScreen...');

      // Navigate to active call screen
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => ActiveCallScreen(
              callData: widget.callData,
              isIncoming: true,
            ),
          ),
        );
      }

    } catch (e) {
      debugPrint('❌ Failed to answer call: $e');
      setState(() {
        _isAnswering = false;
      });

      if (mounted) {
        showAmToast(context, 'Failed to answer call: $e', tone: AmTone.danger);
      }
    }
  }
}
