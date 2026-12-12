import 'dart:convert';
import '../../common/design/call_pattern.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'package:material_ui/material_ui.dart';
import 'dart:ui' show ImageFilter;
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../services/socket/socket_service.dart';
import '../../services/webrtc/webrtc_service.dart' as webrtc;
import '../../services/billing/billing_service.dart';
import '../../services/call/call_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/user_api_service.dart';
import '../../services/notifications/notification_service.dart';
import '../../services/service_locator.dart';
import 'history.dart';
import '../wallet/wallet.dart';
import '../../models/astrologer.dart';
import '../../models/call.dart' as call_models;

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
  late final CallService _callService;
  late final AuthService _authService;

  Timer? _callTimer;
  Timer? _connectWatchdog; // answered call that never connects (e.g. it was already missed) must not hang
  StreamSubscription<webrtc.CallState>? _callStateSub;
  Duration _callDuration = Duration.zero;

  bool _isMuted = false;
  bool _isCameraOn = true;
  bool _isConnected = false;
  bool _isConnecting = true;
  bool _isCallEndedHandled = false;
  bool _ending = false;
  bool _billingStarted = false; // once per call: billing stops itself on low balance and must not restart

  @override
  void initState() {
    super.initState();
    // Screen stays on for the whole call; voice calls also blank it when held to the ear
    CallService.setScreenMode(awake: true, proximity: widget.callData['call_type'] != 'video');
    NotificationService.onNativeHangUp = _endCall;
    _socketService = getIt<SocketService>();
    _webrtcService = getIt<webrtc.WebRTCService>();
    _billingService = BillingService.instance;
    _callService = getIt<CallService>();
    _authService = getIt<AuthService>();

    _setupCallListeners();
    _setupBillingListeners();

    // Register this call screen with CallService
    _callService.setCallScreenActive(widget.callData);

    // Connect once the first frame is up
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _connectCall();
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
    if (sid == null && _isConnected) return; // an error with no session (e.g. answering a 2nd call) isn't this live call's
    debugPrint('Call error: ${data is Map ? data['error'] : data}');
    _handleCallEnded(_notConnected);
  }

  void _setupCallListeners() {
    _socketService.on('call_ended', _onCallEndedEvent);
    _socketService.on('call_error', _onCallErrorEvent);
    // Mute / camera / speaker; call state changes come from the stream in _connectCall
    _webrtcService.addListener(_onWebRTCStateChanged);
  }

  void _setupBillingListeners() {
    _billingService.addListener(_onBillingStateChanged);
    _billingService.onLowBalance = _showLowBalanceWarning;
    _billingService.onInsufficientBalance = _handleInsufficientBalance;
  }

  void _onWebRTCStateChanged() {
    if (!mounted) return;
    setState(() {
      _isMuted = _webrtcService.isMuted;
      _isCameraOn = _webrtcService.isCameraOn;
    });
  }

  void _onBillingStateChanged() {
    if (mounted) setState(() {});
  }

  Timer _startCallTimer() {
    return Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _callDuration = Duration(seconds: _callDuration.inSeconds + 1);
        });
      }
    });
  }

  void _onCallState(webrtc.CallState callState) {
    if (!mounted) return;
    setState(() {
      _isConnecting = callState == webrtc.CallState.connecting ||
          callState == webrtc.CallState.initiating ||
          callState == webrtc.CallState.ringing;
      _isConnected = callState == webrtc.CallState.connected;
    });

    if (_isConnected && !_isCallEndedHandled && !_ending) {
      _callTimer ??= _startCallTimer();
      if (!_billingStarted) {
        _billingStarted = true;
        _startBilling();
        if (Platform.isAndroid && _sessionId != null) {
          NotificationService.markAndroidCallOngoing(_sessionId!, _getDisplayName(),
              video: widget.callData['call_type'] == 'video');
        }
      }
    }

    if (callState == webrtc.CallState.ended ||
        callState == webrtc.CallState.failed ||
        callState == webrtc.CallState.rejected) {
      _handleCallEnded(_callTimer != null ? 'Call ended' : _notConnected);
    }
  }

  static const _notConnected = 'The call could not be connected. Check your connection and microphone access.';

  Future<void> _connectCall() async {
    setState(() => _isConnecting = true);
    _callStateSub = _webrtcService.callStateStream.listen(_onCallState);
    try {
      await _webrtcService.initialize();
      if (!mounted) return;

      final callType = widget.callData['call_type']?.toString() == 'video' ? webrtc.CallType.video : webrtc.CallType.voice;
      if (widget.isIncoming) {
        final sessionId = widget.callData['session_id']?.toString() ?? '';
        final callerId = widget.callData['caller_id']?.toString() ?? '';
        final callerName = widget.callData['caller_name']?.toString() ?? 'Unknown';
        if (sessionId.isEmpty || callerId.isEmpty) throw Exception('Missing session_id or caller_id');
        await _webrtcService.setIncomingCallData(sessionId, callerId, callerName, callType);
        await _webrtcService.answerCall();
      } else {
        final targetUserId = widget.callData['receiver_id']?.toString() ?? '';
        await _webrtcService.initiateCall(targetUserId, callType, sessionId: widget.callData['session_id']?.toString());
      }
    } catch (e) {
      debugPrint('Call setup failed: $e');
      _handleCallEnded(_notConnected);
    }
  }

  @override
  void dispose() {
    _socketService.off('call_ended', _onCallEndedEvent);
    _socketService.off('call_error', _onCallErrorEvent);
    _callService.clearCallScreenActive();
    CallService.setScreenMode(); // screen may sleep again
    NotificationService.onNativeHangUp = null;
    // close the native (iPhone) call if it was kept open; only this one, not a next call already ringing
    NotificationService().endCallKit(sessionId: _sessionId);
    // Screen gone any other way than End call: the per-minute billing timer must not keep charging,
    // and a start still in flight must not begin later (stopBilling cancels it)
    _billingService.stopBilling();
    if (_billingService.onLowBalance == _showLowBalanceWarning) _billingService.onLowBalance = null;
    if (_billingService.onInsufficientBalance == _handleInsufficientBalance) _billingService.onInsufficientBalance = null;
    _callTimer?.cancel();
    _connectWatchdog?.cancel();
    _callStateSub?.cancel();
    _webrtcService.removeListener(_onWebRTCStateChanged);
    _billingService.removeListener(_onBillingStateChanged);

    _webrtcService.endCall();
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

  String get _timeText => _isConnecting ? 'Calling…' : formatDuration(_callDuration);

  Widget _costBadge() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: B.yellow100, borderRadius: BorderRadius.circular(99)),
        child: Text(
          _billingService.getFormattedTotalBilled(),
          style: const TextStyle(color: B.warnInk, fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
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
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [B.nightRed, B.night], stops: [0, 0.7]),
              ),
              child: Center(child: Icon(Icons.videocam_off, size: 64, color: B.faint)),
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
                ? netImage(_getProfileImage()!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _buildDefaultAvatar())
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
        icon: _webrtcService.isSpeakerOn ? Icons.volume_up : Icons.volume_down_outlined,
        label: _webrtcService.isSpeakerOn ? 'Speaker on' : 'Speaker off',
        isActive: _webrtcService.isSpeakerOn,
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

  void _toggleSpeaker() => _webrtcService.toggleSpeaker(); // the button reads the service's state

  void _toggleCamera() {
    _webrtcService.toggleCamera();
  }

  void _endCall() async {
    if (_ending || _isCallEndedHandled) return; // ending the native call fires "ended" back at us
    _ending = true;
    // Each step gets a time limit: one hung step (dead socket, CallKit busy with another call) used to
    // leave the screen open with the button already "used", so the call could not be ended at all
    Future<void> step(Future<void> Function() f) =>
        f().timeout(const Duration(seconds: 3)).catchError((Object e) => debugPrint('End call step: $e'));
    await step(() => NotificationService().endCallKit(sessionId: _sessionId));
    await step(() => _billingService.stopBilling());
    await step(() => _webrtcService.endCall());
    _handleCallEnded(_callTimer != null ? 'Call ended' : _notConnected);
  }

  void _handleCallEnded(String reason) async {
    if (!mounted || _isCallEndedHandled) return;
    _isCallEndedHandled = true;

    final billingWasActive = _billingService.isSessionActive;
    final formattedBilled = _billingService.getFormattedTotalBilled();
    final callDuration = formatDuration(_callDuration);

    try {
      await _billingService.stopBilling();
    } catch (e) {
      debugPrint('Error stopping billing: $e');
    }

    _callTimer?.cancel();
    _callTimer = null;
    if (!mounted) return;

    final isAstrologer = _authService.currentUser?.isAstrologer ?? false;
    // Toast first: the messenger is app-wide, and this screen's context is gone after navigating
    if (isAstrologer && _callDuration.inSeconds > 0) {
      showAmToast(context, 'Call ended ($callDuration). Earnings are in your wallet.', tone: AmTone.success, duration: const Duration(seconds: 4));
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const HistoryScreen()),
        (route) => route.isFirst,
      );
      return;
    }
    if (billingWasActive) {
      showAmToast(context, 'Call ended. Charged $formattedBilled ($callDuration)', duration: const Duration(seconds: 4));
    } else if (isAstrologer || widget.callData['astrologer'] == null) {
      showAmToast(context, reason, duration: const Duration(seconds: 2));
    }
    // The call was started from the astrologer's page: going back returns to it
    _closeThisScreen();
  }

  Future<void> _startBilling() async {
    // Only the customer is billed (same as chat)
    if (_authService.currentUser?.isAstrologer ?? false) return;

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

      final sessionId = _sessionId;
      // Never bill against a made-up session id: fail instead
      if (astrologerData == null || sessionId == null || sessionId.isEmpty) throw Exception('No astrologer or session for billing');

      final callTypeStr = widget.callData['call_type'] ?? widget.callData['callType'];
      // Too low a balance reports itself through onInsufficientBalance; a cancelled start (call ended) is fine
      await _billingService.startCallBilling(
        sessionId: sessionId,
        astrologer: Astrologer.fromJson(astrologerData),
        callType: callTypeStr == 'video' ? call_models.CallType.video : call_models.CallType.voice,
        userId: _authService.currentUser?.id,
      );
    } catch (e) {
      debugPrint('Failed to start billing: $e');
      _handleCallEnded('Could not start the call. Please try again.'); // never continue unbilled
    }
  }

  Future<Map<String, dynamic>?> _fetchAstrologerData(
      String astrologerId) async {
    try {
      final userApiService = getIt<UserApiService>();
      final astrologer = await userApiService.getAstrologerById(astrologerId);
      return astrologer.toJson();
    } catch (e) {
      debugPrint('Failed to fetch astrologer data: $e');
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
    if (mounted && !_isCallEndedHandled) {
      showAmToast(context, 'Balance too low. The call will end shortly.', tone: AmTone.danger, duration: const Duration(seconds: 3));

      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) _endCall();
      });
    }
  }

  /// Close this screen even when the wallet or a dialog is open on top of it (a plain pop closed
  /// that instead). pop(), not maybePop(): this screen's PopScope blocks maybePop.
  void _closeThisScreen() {
    final nav = Navigator.of(context);
    final me = ModalRoute.of(context);
    nav.popUntil((r) => r == me || r.isFirst);
    if (me != null && me.isCurrent && nav.canPop()) nav.pop();
  }

}


/// Warm near-black with a deep-red glow on top and a faint ember at the bottom (replaces the old violet).
class _CallGradient extends StatelessWidget {
  const _CallGradient();

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      const Positioned.fill(child: ColoredBox(color: B.night)),
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(center: const Alignment(0, -1), radius: 1.1, colors: [B.nightRed, B.nightRed.withAlpha(0)], stops: const [0, 0.6]),
          ),
        ),
      ),
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(center: const Alignment(0, 1), radius: 0.9, colors: [B.nightRed.withAlpha(140), B.nightRed.withAlpha(0)], stops: const [0, 0.7]),
          ),
        ),
      ),
      const Positioned.fill(child: CallPattern()), // faint astrology doodle, like WhatsApp's call wallpaper
    ]);
  }
}
