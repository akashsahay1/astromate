import 'dart:convert';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'dart:ui' show ImageFilter;
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../services/socket/socket_service.dart';
import '../../services/webrtc/webrtc_service.dart' as webrtc;
import '../../services/billing/billing_service.dart';
import '../../services/network/network_diagnostics_service.dart';
import '../../services/call/call_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/user_api_service.dart';
import '../../services/notifications/notification_service.dart';
import '../../services/service_locator.dart';
import 'history.dart';
import '../wallet/wallet.dart';
import '../../models/astrologer.dart';
import '../../models/call.dart' as call_models;
import '../astrologer/astrologer_details.dart';

class ActiveCallScreen extends StatefulWidget {
  final Map<String, dynamic> callData;
  final bool isIncoming;

  const ActiveCallScreen({
    super.key,
    required this.callData,
    this.isIncoming = false,
  });

  @override
  State<ActiveCallScreen> createState() => _ActiveCallScreenState();
}

class _ActiveCallScreenState extends State<ActiveCallScreen> {
  late final SocketService _socketService;
  late final webrtc.WebRTCService _webrtcService;
  late final BillingService _billingService;
  late final NetworkDiagnosticsService _networkDiagnostics;
  late final CallService _callService;
  late final AuthService _authService;

  Timer? _callTimer;
  Timer? _connectWatchdog; // answered call that never connects (e.g. it was already missed) must not hang
  StreamSubscription<webrtc.CallState>? _callStateSub;
  Duration _callDuration = Duration.zero;

  bool _isMuted = false;
  bool _isSpeakerOn = false;
  bool _isCameraOn = true;
  bool _isConnected = false;
  bool _isConnecting = true;
  bool _isCallEndedHandled = false;
  bool _ending = false;
  bool _isBillingStarting = false;

  @override
  void initState() {
    super.initState();
    // Screen stays on for the whole call; voice calls also blank it when held to the ear
    CallService.setScreenMode(awake: true, proximity: widget.callData['call_type'] != 'video');
    NotificationService.onNativeHangUp = _endCall;
    _socketService = getIt<SocketService>();
    _webrtcService = getIt<webrtc.WebRTCService>();
    _billingService = BillingService.instance;
    _networkDiagnostics = NetworkDiagnosticsService.instance;
    _callService = getIt<CallService>();
    _authService = getIt<AuthService>();

    _setupCallListeners();
    _setupBillingListeners();
    _setupNetworkDiagnostics();

    // Register this call screen with CallService
    _callService.setCallScreenActive(widget.callData);

    // Initialize call connection
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final delay = widget.isIncoming
          ? const Duration(milliseconds: 100)
          : const Duration(milliseconds: 300);
      await Future.delayed(delay);
      if (mounted) {
        _initializeCall();
      }
    });
    if (widget.isIncoming) {
      _connectWatchdog = Timer(const Duration(seconds: 30), () {
        if (mounted && !_isConnected && !_isCallEndedHandled) _endCall();
      });
    }
  }

  String? get _sessionId => (widget.callData['session_id'] ?? widget.callData['sessionId'])?.toString();
  bool _isThisCall(dynamic data) =>
      data is Map && (data['session_id'] ?? data['sessionId'])?.toString() == _sessionId;

  // Kept as fields so dispose() removes exactly these (they used to pile up with every call)
  void _onCallEndedEvent(dynamic data) {
    if (!_isThisCall(data)) return;
    final endedBy = data['ended_by'] ?? data['endedBy'];
    _handleCallEnded(endedBy == _authService.currentUser?.id ? 'Call ended by you' : 'Call ended by other party');
  }
  void _onCallErrorEvent(dynamic data) {
    final sid = data is Map ? (data['session_id'] ?? data['sessionId']) : null;
    if (sid != null && sid.toString() != _sessionId) return; // another session's error
    _handleCallEnded('Call failed: ${data is Map ? data['error'] : data}');
  }
  void _onCallAnsweredEvent(dynamic data) {
    if (!_isThisCall(data)) return;
    if (mounted) setState(() => _isConnecting = true); // timer and billing start once media is connected
  }

  void _setupCallListeners() {
    _socketService.on('call_ended', _onCallEndedEvent);
    _socketService.on('call_error', _onCallErrorEvent);
    _socketService.on('call_answered', _onCallAnsweredEvent);

    _webrtcService.addListener(_onWebRTCStateChanged);
  }

  void _setupBillingListeners() {
    _billingService.addListener(_onBillingStateChanged);

    _billingService.setLowBalanceCallback((remainingMinutes) {
      if (mounted) {
        _showLowBalanceWarning(remainingMinutes);
      }
    });

    _billingService.setInsufficientBalanceCallback(() {
      if (mounted) {
        _handleInsufficientBalance();
      }
    });

    _billingService.setBillingCompleteCallback((summary) {
      if (mounted) {
        debugPrint('💰 Billing completed: ${summary.formattedAmount} for ${summary.formattedDuration}');
      }
    });
  }

  void _setupNetworkDiagnostics() {
    _networkDiagnostics.addListener(_onNetworkMetricsChanged);
  }

  void _onNetworkMetricsChanged() {
    if (mounted) setState(() {});
  }

  void _onWebRTCStateChanged() {
    if (mounted) {
      setState(() {
        _isConnected = _webrtcService.isCallActive;
        _isConnecting = _webrtcService.callState == webrtc.CallState.connecting;
        _isMuted = _webrtcService.isMuted;
        _isCameraOn = _webrtcService.isCameraOn;
      });

      final shouldStartTimer = _isConnected && _callTimer == null;
      if (shouldStartTimer) {
        _startCallTimer();
      }

      final shouldStartBilling = _isConnected && !_billingService.isSessionActive;
      if (shouldStartBilling) {
        _startBilling();
      }
    }
  }

  void _onBillingStateChanged() {
    if (mounted) setState(() {});
  }

  void _startCallTimer() {
    _callTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _callDuration = Duration(seconds: _callDuration.inSeconds + 1);
        });
      }
    });
  }

  Future<void> _initializeCall() async {
    try {
      if (mounted) {
        setState(() {
          _isConnecting = true;
        });
      }

      _initializeWebRTCAsync();

      _callStateSub = _webrtcService.callStateStream.listen((callState) {
        if (mounted) {
          setState(() {
            _isConnecting = callState == webrtc.CallState.connecting ||
                callState == webrtc.CallState.initiating ||
                callState == webrtc.CallState.ringing;
            _isConnected = callState == webrtc.CallState.connected;
          });

          if (callState == webrtc.CallState.connected &&
              !_billingService.isSessionActive) {
            _startBilling();
            if (_callTimer == null) {
              _startCallTimer();
            }
            _networkDiagnostics.startMonitoring(null);
          }

          if (callState == webrtc.CallState.ended ||
              callState == webrtc.CallState.failed ||
              callState == webrtc.CallState.rejected) {
            _handleCallEnded('Call ${callState.name}');
          }
        }
      });
    } catch (e) {
      debugPrint('❌ Failed to initialize call: $e');
      _handleCallEnded('Failed to connect: $e');
    }
  }

  void _initializeWebRTCAsync() {
    Future(() async {
      try {
        await Future.delayed(const Duration(milliseconds: 100));
        if (!mounted) return;

        await _webrtcService.initialize();
        if (!mounted) return;

        if (widget.isIncoming) {
          final sessionId = widget.callData['session_id']?.toString() ?? '';
          final callerId = widget.callData['caller_id']?.toString() ?? '';
          final callerName = widget.callData['caller_name']?.toString() ?? 'Unknown';
          final callTypeStr = widget.callData['call_type']?.toString() ?? 'voice';
          final callType = callTypeStr == 'video'
              ? webrtc.CallType.video
              : webrtc.CallType.voice;

          if (sessionId.isNotEmpty && callerId.isNotEmpty) {
            await _webrtcService.setIncomingCallData(
                sessionId, callerId, callerName, callType);
            await _webrtcService.answerCall();
          } else {
            throw Exception('Missing session_id or caller_id');
          }
        } else {
          final callTypeStr = widget.callData['call_type']?.toString() ?? 'voice';
          final callType = callTypeStr == 'video'
              ? webrtc.CallType.video
              : webrtc.CallType.voice;
          final targetUserId = widget.callData['receiver_id']?.toString() ?? '';
          final sessionId = widget.callData['session_id']?.toString();
          await _webrtcService.initiateCall(targetUserId, callType,
              sessionId: sessionId);
        }
      } catch (e) {
        debugPrint('❌ Background WebRTC initialization failed: $e');
        if (mounted) {
          showAmToast(context, 'Connection failed: $e', tone: AmTone.danger);
        }
      }
    });
  }

  @override
  void dispose() {
    _socketService.off('call_ended', _onCallEndedEvent);
    _socketService.off('call_error', _onCallErrorEvent);
    _socketService.off('call_answered', _onCallAnsweredEvent);
    _callService.clearCallScreenActive();
    CallService.setScreenMode(); // screen may sleep again
    NotificationService.onNativeHangUp = null;
    NotificationService().endCallKit(); // close the native (iPhone) call if it was kept open
    // Screen gone any other way than End call: the per-minute billing timer must not keep charging
    if (_billingService.isSessionActive) _billingService.stopBilling();
    _callTimer?.cancel();
    _connectWatchdog?.cancel();
    _callStateSub?.cancel();
    _webrtcService.removeListener(_onWebRTCStateChanged);
    _billingService.removeListener(_onBillingStateChanged);
    _networkDiagnostics.removeListener(_onNetworkMetricsChanged);
    _networkDiagnostics.stopMonitoring();

    try {
      _webrtcService.endCall();
    } catch (e) {
      debugPrint('⚠️ Error cleaning up WebRTC: $e');
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Approved design: warm near-black with a deep-red glow; voice = centred caller, video = glass control bar.
    final isVideoCall = widget.callData['call_type'] == 'video';

    // Back must never silently drop a paid call: ask, then end it properly.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _isCallEndedHandled) return;
        if (await amConfirm(context, title: 'End call?', confirm: 'End call', destructive: true)) {
          _endCall();
        }
      },
      child: Scaffold(
      backgroundColor: B.night,
      body: Stack(
        children: [
          if (isVideoCall) _buildVideoBackground() else const _CallGradient(),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, isVideoCall ? 6 : 20, 16, isVideoCall ? 22 : 34),
              child: isVideoCall ? _buildVideoLayout() : _buildVoiceLayout(),
            ),
          ),
          if (_isConnecting) _buildConnectionStatus(),
        ],
      ),
    ),
    );
  }

  String get _timeText => _isConnecting ? 'Calling…' : _formatCallDuration(_callDuration);

  Widget _costBadge({bool dark = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: dark ? B.ink : B.yellow100, borderRadius: BorderRadius.circular(99)),
        child: Text(
          _billingService.getFormattedTotalBilled(),
          style: TextStyle(color: dark ? Colors.white : B.warnInk, fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      );

  Widget _buildVoiceLayout() {
    return Column(
      children: [
        Row(children: [
          Icon(Icons.lock_outline, size: 14, color: Colors.white.withValues(alpha: 0.7)),
          const SizedBox(width: 4),
          Text('Encrypted', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
          const Spacer(),
          if (_billingService.isSessionActive) _costBadge(),
        ]),
        const Spacer(),
        _buildCallerInfo(),
        const Spacer(),
        _buildCallControls(),
        const SizedBox(height: 28),
        _buildEndCallButton(size: 64, iconSize: 30),
      ],
    );
  }

  Widget _buildVideoLayout() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: B.ink, borderRadius: BorderRadius.circular(99)),
          child: Text(
            [
              _getDisplayName(),
              _timeText,
              if (_billingService.isSessionActive) _billingService.getFormattedTotalBilled(),
            ].join(' · '),
            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ),
        const Spacer(),
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Container(
              padding: const EdgeInsets.all(10),
              color: Colors.black.withValues(alpha: 0.35),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _buildControlButton(
                  onPressed: _toggleMute,
                  icon: _isMuted ? Icons.mic_off : Icons.mic_none,
                  label: _isMuted ? 'Unmute' : 'Mute',
                  isActive: _isMuted,
                  size: 50,
                ),
                const SizedBox(width: 14),
                _buildControlButton(
                  onPressed: _toggleCamera,
                  icon: _isCameraOn ? Icons.videocam_outlined : Icons.videocam_off_outlined,
                  label: _isCameraOn ? 'Turn camera off' : 'Turn camera on',
                  isActive: !_isCameraOn,
                  size: 50,
                ),
                const SizedBox(width: 14),
                _buildControlButton(
                  onPressed: () => _webrtcService.switchCamera(),
                  icon: Icons.cameraswitch_outlined,
                  label: 'Switch camera',
                  size: 50,
                ),
                const SizedBox(width: 14),
                _buildEndCallButton(size: 50, iconSize: 24),
              ]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVideoBackground() {
    return Stack(
      children: [
        // Remote video (full screen)
        Positioned.fill(
          child: RTCVideoView(
            _webrtcService.remoteRenderer,
            mirror: false,
            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            placeholderBuilder: (context) => const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF6B4A36), Color(0xFF2B1B12)], stops: [0, 0.7]),
              ),
              child: Center(child: Icon(Icons.videocam_off, size: 64, color: Colors.white54)),
            ),
          ),
        ),

        // Local video (picture-in-picture)
        if (_isCameraOn)
          Positioned(
            top: MediaQuery.of(context).padding.top + 50,
            right: 14,
            child: Container(
              width: 92,
              height: 130,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: RTCVideoView(
                  _webrtcService.localRenderer,
                  mirror: true,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCallerInfo() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.15), width: 4),
          ),
          child: ClipOval(
            child: _getProfileImage() != null
                ? Image.network(_getProfileImage()!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _buildDefaultAvatar())
                : _buildDefaultAvatar(),
          ),
        ),
        const SizedBox(height: 14),
        Text(_getDisplayName(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          _timeText,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 18, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }

  String? _getProfileImage() {
    return widget.callData['callerProfileImage'] ??
        widget.callData['receiverProfileImage'] ??
        widget.callData['caller_profile_image'] ??
        widget.callData['receiver_profile_image'];
  }

  String _getDisplayName() {
    final callerName =
        widget.callData['callerName'] ?? widget.callData['caller_name'];
    final receiverName =
        widget.callData['receiverName'] ?? widget.callData['receiver_name'];
    final webrtcRemoteName = _webrtcService.remoteUserName;

    if (widget.isIncoming) {
      return callerName ?? webrtcRemoteName ?? 'Connecting...';
    } else {
      return receiverName ?? webrtcRemoteName ?? 'Connecting...';
    }
  }

  Widget _buildDefaultAvatar() {
    return const ColoredBox(
      color: B.nightRed,
      child: Center(child: Icon(Icons.person, size: 56, color: Colors.white)),
    );
  }

  Widget _buildConnectionStatus() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 56,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(99),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: B.yellow),
              ),
              SizedBox(width: 8),
              Text('Connecting…', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }

  /// Voice call: mute, speaker, (camera). Speaker shows white when on.
  Widget _buildCallControls() {
    final isVideoCall = widget.callData['call_type'] == 'video';
    final tiles = [
      _buildControlButton(
        onPressed: _toggleMute,
        icon: _isMuted ? Icons.mic_off : Icons.mic_none,
        label: _isMuted ? 'Unmute' : 'Mute',
        isActive: _isMuted,
      ),
      _buildControlButton(
        onPressed: _toggleSpeaker,
        icon: _isSpeakerOn ? Icons.volume_up : Icons.volume_down_outlined,
        label: _isSpeakerOn ? 'Speaker on' : 'Speaker off',
        isActive: _isSpeakerOn,
      ),
      if (isVideoCall)
        _buildControlButton(
          onPressed: _toggleCamera,
          icon: _isCameraOn ? Icons.videocam_outlined : Icons.videocam_off_outlined,
          label: _isCameraOn ? 'Turn camera off' : 'Turn camera on',
          isActive: !_isCameraOn,
        ),
    ];
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var i = 0; i < tiles.length; i++) ...[
        if (i > 0) const SizedBox(width: 18),
        tiles[i],
      ],
    ]);
  }

  /// Round control; active = white with ink icon.
  Widget _buildControlButton({
    required VoidCallback onPressed,
    required IconData icon,
    required String label,
    bool isActive = false,
    double size = 58,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.mediumImpact();
          onPressed();
        },
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isActive ? Colors.white : Colors.white.withValues(alpha: 0.12),
          ),
          child: Icon(icon, color: isActive ? B.ink : Colors.white, size: size * 0.4),
        ),
      ),
    );
  }

  Widget _buildEndCallButton({double size = 64, double iconSize = 30}) {
    return Semantics(
      button: true,
      label: 'End call',
      child: GestureDetector(
        onTap: () {
          HapticFeedback.heavyImpact();
          _endCall();
        },
        child: Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(color: B.red, shape: BoxShape.circle),
          child: Icon(Icons.call_end, color: Colors.white, size: iconSize),
        ),
      ),
    );
  }

  void _toggleMute() {
    _webrtcService.toggleMute();
  }

  void _toggleSpeaker() {
    setState(() {
      _isSpeakerOn = !_isSpeakerOn;
    });
    _webrtcService.toggleSpeaker();
  }

  void _toggleCamera() {
    _webrtcService.toggleCamera();
  }

  void _endCall() async {
    if (_ending || _isCallEndedHandled) return; // ending the native call fires "ended" back at us
    _ending = true;
    // Each step gets a time limit: one hung step (dead socket, CallKit busy with another call) used to
    // leave the screen open with the button already "used", so the call could not be ended at all
    Future<void> step(Future<void> Function() f) =>
        f().timeout(const Duration(seconds: 3)).catchError((Object e) => debugPrint('❌ End call step: $e'));
    await step(() => NotificationService().endCallKit());
    await step(() => _billingService.stopBilling());
    await step(() => _webrtcService.endCall());
    _handleCallEnded(_isConnected ? 'Call ended' : 'Call could not connect');
  }

  void _handleCallEnded(String reason) async {
    if (!mounted || _isCallEndedHandled) return;
    _isCallEndedHandled = true;

    debugPrint('📴 Handling call ended: $reason');

    final billingWasActive = _billingService.isSessionActive;
    final formattedBilled = _billingService.getFormattedTotalBilled();
    final callDuration = _formatCallDuration(_callDuration);

    try {
      await _billingService.stopBilling();
    } catch (e) {
      debugPrint('❌ Error stopping billing: $e');
    }

    _callTimer?.cancel();
    _callTimer = null;

    final currentUser = _authService.currentUser;
    final isAstrologer = currentUser != null && currentUser.isAstrologer;
    final hasAstrologerData = widget.callData['astrologer'] != null;

    final shouldShowDialog =
        billingWasActive || (isAstrologer && _callDuration.inSeconds > 0);
    final shouldNavigateToAstrologerDetails =
        !isAstrologer && hasAstrologerData;

    if (shouldShowDialog) {
      if (isAstrologer) {
        _navigateAstrologerToHistory(formattedBilled, callDuration, reason);
      } else {
        _navigateCustomerToAstrologerDetails(
            formattedBilled, callDuration, reason);
      }
    } else if (shouldNavigateToAstrologerDetails) {
      _navigateToAstrologerDetailsImmediate();
    } else {
      _simpleNavigateBack(reason);
    }
  }

  void _simpleNavigateBack(String reason) {
    if (!mounted) return;

    final currentUser = _authService.currentUser;
    final isAstrologer = currentUser != null && currentUser.isAstrologer;

    if (!isAstrologer && widget.callData['astrologer'] != null) {
      _navigateToAstrologerDetailsImmediate();
      return;
    }

    showAmToast(context, reason, duration: const Duration(seconds: 2));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).maybePop();
      }
    });
  }

  void _navigateAstrologerToHistory(
      String formattedBilled, String callDuration, String reason) {
    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const HistoryScreen()),
      (route) => route.isFirst,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      showAmToast(context, 'Call ended ($callDuration). Earnings are in your wallet.', tone: AmTone.success, duration: const Duration(seconds: 4));
    });
  }

  void _navigateCustomerToAstrologerDetails(
      String formattedBilled, String callDuration, String reason) {
    if (!mounted) return;

    _navigateToAstrologerDetailsImmediate();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      showAmToast(context, 'Call ended. Charged $formattedBilled ($callDuration)', duration: const Duration(seconds: 4));
    });
  }

  Future<void> _startBilling() async {
    // Only the customer is billed (same as chat); the expert's phone tried every second and failed
    if (_isBillingStarting || _billingService.isSessionActive || (_authService.currentUser?.isAstrologer ?? false)) return;
    _isBillingStarting = true;

    try {
      var astrologerData = widget.callData['astrologer'];
      // push/CallKit data carries the expert as a JSON string
      if (astrologerData is String) astrologerData = astrologerData.isEmpty ? null : jsonDecode(astrologerData);

      if (astrologerData == null) {
        final astrologerId =
            widget.callData['astrologer_id'] ?? widget.callData['astrologerId'];
        if (astrologerId != null) {
          astrologerData = await _fetchAstrologerData(astrologerId.toString());
        }
      }

      if (astrologerData == null) {
        debugPrint('❌ No astrologer data found for billing');
        _handleCallEnded('Could not start the call. Please try again.');
        return;
      }

      final astrologer = Astrologer.fromJson(astrologerData);
      final callTypeStr =
          widget.callData['call_type'] ?? widget.callData['callType'];
      final callType = callTypeStr == 'video'
          ? call_models.CallType.video
          : call_models.CallType.voice;
      final sessionId = (widget.callData['session_id'] ??
              widget.callData['sessionId'])
          ?.toString() ??
          'unknown';

      final currentUser = _authService.currentUser;
      final userId = currentUser?.id;

      final success = await _billingService.startCallBilling(
        sessionId: sessionId,
        astrologer: astrologer,
        callType: callType,
        userId: userId,
      );

      if (!success) {
        _handleInsufficientBalance();
      }
    } catch (e) {
      debugPrint('❌ Failed to start billing: $e');
      _handleCallEnded('Could not start the call. Please try again.'); // never continue unbilled
    } finally {
      _isBillingStarting = false;
    }
  }

  Future<Map<String, dynamic>?> _fetchAstrologerData(
      String astrologerId) async {
    try {
      final userApiService = getIt<UserApiService>();
      final astrologer = await userApiService.getAstrologerById(astrologerId);
      return astrologer.toJson();
    } catch (e) {
      debugPrint('❌ Failed to fetch astrologer data: $e');
    }
    return null;
  }

  void _showLowBalanceWarning(int remainingMinutes) async {
    if (!mounted) return;
    final add = await showAmDialog(context,
        title: 'Balance running low',
        message: 'About $remainingMinutes min left. Add money to keep talking; the call stays connected.',
        icon: Icons.account_balance_wallet_outlined, tone: AmTone.warn,
        primary: 'Add money', secondary: 'Later');
    if (add == true && mounted) {
      // Pushed on top, so the call (and its billing) keeps running underneath
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => WalletScreen(topUpAmount: (_billingService.getCurrentRate() ?? 0) * 10)));
    }
  }

  void _handleInsufficientBalance() {
    if (mounted) {
      showAmToast(context, 'Balance too low. The call will end shortly.', tone: AmTone.danger, duration: const Duration(seconds: 3));

      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) _endCall();
      });
    }
  }

  String _formatCallDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = twoDigits(duration.inHours);
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));

    if (duration.inHours > 0) {
      return '$hours:$minutes:$seconds';
    } else {
      return '$minutes:$seconds';
    }
  }

  void _navigateToAstrologerDetailsImmediate() {
    if (!mounted) return;

    try {
      final astrologerData = widget.callData['astrologer'];
      if (astrologerData == null) {
        Navigator.of(context).pop();
        return;
      }

      final astrologer = Astrologer.fromJson(astrologerData);

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => AstrologerDetailsScreen(astrologer: astrologer),
        ),
      );
    } catch (e) {
      debugPrint('❌ Failed navigation: $e');
      Navigator.of(context).pop();
    }
  }
}


/// Warm near-black with a deep-red glow on top and a faint ember at the bottom (replaces the old violet).
class _CallGradient extends StatelessWidget {
  const _CallGradient();

  @override
  Widget build(BuildContext context) {
    return const Stack(children: [
      Positioned.fill(child: ColoredBox(color: B.night)),
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(center: Alignment(0, -1), radius: 1.1, colors: [B.nightRed, Color(0x004A0A06)], stops: [0, 0.6]),
          ),
        ),
      ),
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(center: Alignment(0, 1), radius: 0.9, colors: [Color(0xFF2A0A05), Color(0x002A0A05)], stops: [0, 0.7]),
          ),
        ),
      ),
    ]);
  }
}
