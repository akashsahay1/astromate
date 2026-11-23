import 'dart:async';
import 'package:flutter/material.dart';
import '../../common/design/astro_design.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../common/themes/app_colors.dart';
import '../../common/themes/text_styles.dart';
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
  Duration _callDuration = Duration.zero;

  bool _isMuted = false;
  bool _isSpeakerOn = false;
  bool _isCameraOn = true;
  bool _isConnected = false;
  bool _isConnecting = true;
  bool _isCallEndedHandled = false;
  bool _isBillingStarting = false;

  @override
  void initState() {
    super.initState();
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
  }

  String? get _sessionId => (widget.callData['session_id'] ?? widget.callData['sessionId'])?.toString();
  bool _isThisCall(dynamic data) =>
      data is Map && (data['session_id'] ?? data['sessionId'])?.toString() == _sessionId;

  // Kept as fields so dispose() removes exactly these (they used to pile up with every call)
  late final void Function(dynamic) _onCallEndedEvent = (data) {
    if (!_isThisCall(data)) return;
    final endedBy = data['ended_by'] ?? data['endedBy'];
    _handleCallEnded(endedBy == _authService.currentUser?.id ? 'Call ended by you' : 'Call ended by other party');
  };
  late final void Function(dynamic) _onCallErrorEvent = (data) {
    final sid = data is Map ? (data['session_id'] ?? data['sessionId']) : null;
    if (sid != null && sid.toString() != _sessionId) return; // another session's error
    _handleCallEnded('Call failed: ${data is Map ? data['error'] : data}');
  };
  late final void Function(dynamic) _onCallAnsweredEvent = (data) {
    if (!_isThisCall(data)) return;
    if (_callTimer == null) _startCallTimer();
    if (!_billingService.isSessionActive) _startBilling();
  };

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
      final wasConnected = _isConnected;
      final wasConnecting = _isConnecting;
      setState(() {
        _isConnected = _webrtcService.isCallActive;
        _isConnecting = _webrtcService.callState == webrtc.CallState.connecting;
        _isMuted = _webrtcService.isMuted;
        _isCameraOn = _webrtcService.isCameraOn;
      });

      final shouldStartTimer = (_isConnected || _isConnecting) &&
          !wasConnected &&
          !wasConnecting &&
          _callTimer == null;
      if (shouldStartTimer) {
        _startCallTimer();
      }

      final shouldStartBilling = (_isConnected || _isConnecting) &&
          !wasConnected &&
          !wasConnecting &&
          !_billingService.isSessionActive;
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

      _webrtcService.callStateStream.listen((callState) {
        if (mounted) {
          setState(() {
            _isConnecting = callState == webrtc.CallState.connecting ||
                callState == webrtc.CallState.initiating ||
                callState == webrtc.CallState.ringing;
            _isConnected = callState == webrtc.CallState.connected;
          });

          if ((callState == webrtc.CallState.connected ||
                  callState == webrtc.CallState.connecting) &&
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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Connection failed: $e'),
              backgroundColor: AppColors.error,
            ),
          );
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
    _callTimer?.cancel();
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
    // Client design (Lovable routes/calling.$id.tsx)
    final isVideoCall = widget.callData['call_type'] == 'video';

    return Scaffold(
      backgroundColor: AD.callBase,
      body: Stack(
        children: [
          if (isVideoCall) _buildVideoBackground() else const _CallGradient(),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildHeader(),
                if (!isVideoCall) _buildCallerInfo(),
                const Spacer(),
                _buildCallControls(),
                _buildEndCallButton(),
              ],
            ),
          ),
          if (_isConnecting) _buildConnectionStatus(),
        ],
      ),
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
            placeholderBuilder: (context) => Container(
              color: AppColors.callBackground,
              child: const Center(
                child: Icon(Icons.videocam_off, size: 64, color: Colors.white54),
              ),
            ),
          ),
        ),

        // Local video (picture-in-picture)
        if (_isCameraOn)
          Positioned(
            top: 80,
            right: 20,
            child: Container(
              width: 100,
              height: 140,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.white, width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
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

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(_isConnecting ? 'Connecting…' : 'In call',
                style: TextStyle(color: AD.white.withValues(alpha: 0.75), fontSize: 13)),
          ),
          const Text('Astromate', style: TextStyle(color: AD.white, fontSize: 14, fontWeight: FontWeight.w600)),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: _billingService.isSessionActive
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        border: Border.all(color: AD.white.withValues(alpha: 0.14)),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(_billingService.getFormattedTotalBilled(),
                          style: const TextStyle(color: AD.white, fontSize: 11, fontWeight: FontWeight.w600)),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCallerInfo() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 148,
            height: 148,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AD.callRed, width: 4)),
            child: ClipOval(
              child: _getProfileImage() != null
                  ? Image.network(_getProfileImage()!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _buildDefaultAvatar())
                  : _buildDefaultAvatar(),
            ),
          ),
          const SizedBox(height: 24),
          Text(_getDisplayName(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AD.white, fontSize: 28, fontWeight: FontWeight.w700)),
          const SizedBox(height: 18),
          Text(
            _isConnecting ? 'Calling…' : _formatCallDuration(_callDuration),
            style: const TextStyle(color: AD.white, fontSize: 18, fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ],
      ),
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
    return Container(
      color: AppColors.primary.withValues(alpha: 0.3),
      child: const Icon(Icons.person, size: 60, color: AppColors.white),
    );
  }

  Widget _buildConnectionStatus() {
    return Positioned(
      top: 100,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.info,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.white),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Connecting...',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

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
        label: _isSpeakerOn ? 'Speaker' : 'Earpiece',
        isActive: _isSpeakerOn,
      ),
      if (isVideoCall)
        _buildControlButton(
          onPressed: _toggleCamera,
          icon: _isCameraOn ? Icons.videocam_outlined : Icons.videocam_off_outlined,
          label: _isCameraOn ? 'Camera' : 'Camera off',
          isActive: !_isCameraOn,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Row(children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: tiles[i]),
        ],
      ]),
    );
  }

  Widget _buildControlButton({
    required VoidCallback onPressed,
    required IconData icon,
    required String label,
    bool isActive = false,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.mediumImpact();
        onPressed();
      },
      child: Container(
        height: 76,
        decoration: BoxDecoration(
          color: AD.white.withValues(alpha: isActive ? 0.35 : 0.14),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AD.white, size: 23),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(color: AD.white, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  /// Red "tab" end-call button anchored to the bottom edge.
  Widget _buildEndCallButton() {
    return GestureDetector(
      onTap: () {
        HapticFeedback.heavyImpact();
        _endCall();
      },
      child: Container(
        width: 92,
        height: 100 + MediaQuery.of(context).padding.bottom,
        alignment: Alignment.topCenter,
        padding: const EdgeInsets.only(top: 30),
        decoration: const BoxDecoration(
          color: AD.callRed,
          borderRadius: BorderRadius.vertical(top: Radius.circular(46)),
        ),
        child: const Icon(Icons.call_end, color: AD.white, size: 30, semanticLabel: 'End call'),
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
    try {
      await NotificationService().endCallKit();
      await _billingService.stopBilling();
      await _webrtcService.endCall();
      _handleCallEnded('Call ended');
    } catch (e) {
      debugPrint('❌ Failed to end call: $e');
      _handleCallEnded('Call ended');
    }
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

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(reason),
        backgroundColor: AppColors.info,
        duration: const Duration(seconds: 2),
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).maybePop();
      }
    });
  }

  void _navigateAstrologerToHistory(
      String formattedBilled, String callDuration, String reason) {
    if (!mounted) return;

    final totalBilled = _billingService.totalBilled;
    final astrologerEarnings = totalBilled * 0.8;
    final formattedEarnings = '₹${astrologerEarnings.toStringAsFixed(2)}';

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const HistoryScreen()),
      (route) => route.isFirst,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Call completed! Earned $formattedEarnings (Duration: $callDuration)'),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 4),
        ),
      );
    });
  }

  void _navigateCustomerToAstrologerDetails(
      String formattedBilled, String callDuration, String reason) {
    if (!mounted) return;

    _navigateToAstrologerDetailsImmediate();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Call completed! Charged $formattedBilled (Duration: $callDuration)'),
          backgroundColor: AppColors.primary,
          duration: const Duration(seconds: 4),
        ),
      );
    });
  }

  Future<void> _startBilling() async {
    if (_isBillingStarting || _billingService.isSessionActive) return;
    _isBillingStarting = true;

    try {
      var astrologerData = widget.callData['astrologer'];

      if (astrologerData == null) {
        final astrologerId =
            widget.callData['astrologer_id'] ?? widget.callData['astrologerId'];
        if (astrologerId != null) {
          astrologerData = await _fetchAstrologerData(astrologerId.toString());
        }
      }

      if (astrologerData == null) {
        debugPrint('❌ No astrologer data found for billing');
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

  void _showLowBalanceWarning(int remainingMinutes) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('⚠️ Low balance: $remainingMinutes minutes remaining'),
          backgroundColor: AppColors.warning,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  void _handleInsufficientBalance() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ Insufficient balance. Call will end shortly.'),
          backgroundColor: AppColors.error,
          duration: Duration(seconds: 3),
        ),
      );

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


/// Design background: violet / gold / teal / rose glows on deep purple, with a dark shade on top.
class _CallGradient extends StatelessWidget {
  const _CallGradient();

  @override
  Widget build(BuildContext context) {
    Widget glow(Alignment at, Color c) => Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(center: at, radius: 0.9, colors: [c, c.withValues(alpha: 0)]),
            ),
          ),
        );
    return Stack(children: [
      const Positioned.fill(child: ColoredBox(color: AD.callBase)),
      glow(const Alignment(-0.7, -0.7), AD.callViolet),
      glow(const Alignment(0.8, -0.5), const Color(0xFFD9A21B)),
      glow(const Alignment(-0.6, 0.2), const Color(0xFF1C9AA8)),
      glow(const Alignment(0.7, 0.5), const Color(0xFFC0306A)),
      Positioned.fill(child: ColoredBox(color: const Color(0xFF0E1422).withValues(alpha: 0.62))),
    ]);
  }
}
