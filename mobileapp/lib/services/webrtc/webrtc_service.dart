import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import '../socket/socket_service.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/config.dart';
import '../auth/auth_service.dart';
import '../service_locator.dart';

enum CallState {
  idle,
  initiating,
  ringing,
  connecting,
  connected,
  reconnecting,  // Added for reconnection support
  ended,
  rejected,
  failed
}

enum CallType {
  voice,
  video
}

class WebRTCService extends ChangeNotifier {
  static WebRTCService? _instance;
  static WebRTCService get instance => _instance ??= WebRTCService._();
  
  WebRTCService._();

  // Dependencies
  final SocketService _socketService = getIt<SocketService>();

  // WebRTC components
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  // Call state
  CallState _callState = CallState.idle;
  CallType _callType = CallType.voice;
  String? _currentSessionId;
  String? _remoteUserId;
  String? _remoteUserName;
  bool _isInitiator = false;
  bool _isMuted = false;
  bool _isOnHold = false;
  bool _isCameraOn = true;
  bool _isSpeakerOn = false;

  // Pending offer queue for race condition handling
  Map<String, dynamic>? _pendingOffer;

  // ICE candidates can arrive before the peer connection / remote description exists; adding them then throws.
  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _remoteDescriptionSet = false;
  bool _mediaReady = false; // caller: tracks added, so an offer would carry audio/video
  Timer? _connectTimer;
  String? _answeredSessionId; // answered before our own media was ready (e.g. mic prompt still open)

  // Reconnection support
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 3;
  static const Duration _reconnectDelay = Duration(seconds: 2);
  Timer? _reconnectTimer;
  bool _isReconnecting = false;

  // Track if socket listeners are already set up
  bool _listenersInitialized = false;

  final StreamController<CallState> _callStateController = 
      StreamController<CallState>.broadcast();

  // Getters
  CallState get callState => _callState;
  CallType get callType => _callType;
  String? get remoteUserName => _remoteUserName;
  bool get isMuted => _isMuted;
  bool get isCameraOn => _isCameraOn;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get isOnHold => _isOnHold;
  RTCVideoRenderer get localRenderer => _localRenderer;
  RTCVideoRenderer get remoteRenderer => _remoteRenderer;

  // Streams
  Stream<CallState> get callStateStream => _callStateController.stream;

  // STUN defaults; _createPeerConnection adds our TURN relay per call
  static const List<Map<String, String>> _stunServers = [
    {'urls': 'stun:stun.l.google.com:19302'},
    {'urls': 'stun:stun1.l.google.com:19302'},
    {'urls': 'stun:stun2.l.google.com:19302'},
  ];

  /// Initialize renderers and the signalling listeners (safe to call more than once)
  Future<void> initialize() async {
    await _localRenderer.initialize().timeout(const Duration(seconds: 5));
    await _remoteRenderer.initialize().timeout(const Duration(seconds: 5));
    _setupSocketListeners();
  }

  /// Setup socket event listeners for WebRTC signaling
  void _setupSocketListeners() {
    // Prevent duplicate listener registration
    if (_listenersInitialized) return;
    _listenersInitialized = true;

    // incoming_call is handled by Home / setIncomingCallData; tracking it here too left a stale
    // "ringing" state behind every declined call.

    // Call initiated - snake_case only
    _socketService.on('call_initiated', (data) async {
      try {
        _currentSessionId = data['session_id'];
        _remoteUserName = data['target_name'];
        _updateCallState(CallState.ringing);
      } catch (e) {
        debugPrint('Error handling call initiated: $e');
      }
    });

    // Call answered - snake_case only
    _socketService.on('call_answered', (data) async {
      try {
        final sessionId = data['session_id'];
        _answeredSessionId = sessionId;
        if (sessionId == _currentSessionId) {
          _updateCallState(CallState.connecting);
          // The caller sends the offer (once its media is ready; initiateCall does it otherwise)
          if (_isInitiator && _peerConnection != null && _mediaReady) await _createAndSendOffer();
        } else if (_currentSessionId == null && !_isInitiator && sessionId != null) {
          // Incoming call whose id we don't know yet: wait for the offer
          _currentSessionId = sessionId;
        }
      } catch (e) {
        debugPrint('Error handling call answered: $e');
      }
    });

    // Call rejected - snake_case only
    _socketService.on('call_rejected', (data) async {
      try {
        final sessionId = data['session_id'];
        if (sessionId == _currentSessionId) {
          _updateCallState(CallState.rejected);
          await _cleanup();
        }
      } catch (e) {
        debugPrint('Error handling call rejected: $e');
      }
    });

    // Call ended - snake_case only
    _socketService.on('call_ended', (data) async {
      try {
        final sessionId = data['session_id'];

        if (sessionId == _currentSessionId) {
          _updateCallState(CallState.ended);
          await _cleanup();
        }
      } catch (e) {
        debugPrint('Error handling call ended: $e');
      }
    });

    // WebRTC signaling events
    _socketService.on('webrtc_offer', (data) async {
      try {
        await _handleOffer(data);
      } catch (e) {
        debugPrint('Error handling WebRTC offer: $e');
      }
    });

    _socketService.on('webrtc_answer', (data) async {
      try {
        await _handleAnswer(data);
      } catch (e) {
        debugPrint('Error handling WebRTC answer: $e');
      }
    });

    _socketService.on('webrtc_ice_candidate', (data) async {
      try {
        await _handleIceCandidate(data);
      } catch (e) {
        debugPrint('Error handling ICE candidate: $e');
      }
    });
  }

  /// Initiate a call to another user
  Future<void> initiateCall(String targetUserId, CallType callType, {String? sessionId}) async {
    try {
      // Clean up a previous call. Not this one: call_initiated already moved it to ringing, and
      // tearing down would lose an answer that arrived in the meantime.
      if (_callState != CallState.idle && _currentSessionId != sessionId) await _cleanup();

      _remoteUserId = targetUserId;
      _callType = callType;
      _isInitiator = true;
      
      if (sessionId != null) _currentSessionId = sessionId;

      _updateCallState(CallState.initiating);

      // Create peer connection and local stream
      await _createPeerConnection();
      await _createLocalStream();

      // initiate_call was already emitted by CallService. Answered while our media was being set up:
      // send the offer now, otherwise call_answered will.
      if (_answeredSessionId != null && _answeredSessionId == _currentSessionId) {
        _updateCallState(CallState.connecting);
        await _createAndSendOffer();
      } else {
        _updateCallState(CallState.ringing);
      }
      _mediaReady = true;

    } catch (e) {
      if (_currentSessionId != null) _socketService.emit('end_call', {'session_id': _currentSessionId});
      _updateCallState(CallState.failed);
      await _cleanup();
      rethrow;
    }
  }

  /// Set incoming call data (for when UI handles incoming call events)
  Future<void> setIncomingCallData(String sessionId, String callerId, String callerName, CallType callType) async {
    _currentSessionId = sessionId;
    _remoteUserId = callerId;
    _remoteUserName = callerName;
    _callType = callType;
    _isInitiator = false;
    _updateCallState(CallState.ringing);
  }

  /// Answer an incoming call
  Future<void> answerCall() async {
    try {
      if (_callState != CallState.ringing || _currentSessionId == null) {
        throw Exception('No incoming call to answer');
      }

      _updateCallState(CallState.connecting);

      // Create peer connection and local stream
      await _createPeerConnection();
      await _createLocalStream();

      // The offer already arrived (the caller knows we answered): just answer it
      if (_pendingOffer != null) {
        final pendingOfferData = _pendingOffer!;
        _pendingOffer = null;
        await _handleOffer(pendingOfferData);
        return;
      }

      // Send answer call event using snake_case
      _socketService.emit('answer_call', {
        'session_id': _currentSessionId,
      });

    } catch (e) {
      if (_currentSessionId != null) _socketService.emit('reject_call', {'session_id': _currentSessionId, 'reason': 'failed'});
      _updateCallState(CallState.failed);
      await _cleanup();
      rethrow;
    }
  }

  /// End the current call
  Future<void> endCall() async {
    try {
      if (_currentSessionId == null || _callState == CallState.idle) return;

      _socketService.emit('end_call', {
        'session_id': _currentSessionId,
      });

      _updateCallState(CallState.ended);
      await _cleanup();

    } catch (e) {
      debugPrint('Failed to end call: $e');
    }
  }

  /// Toggle microphone mute
  Future<void> toggleMute() async {
    try {
      if (_localStream == null) return;

      final audioTrack = _localStream!.getAudioTracks().first;
      _isMuted = !_isMuted;
      audioTrack.enabled = !_isMuted && !_isOnHold;
      
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to toggle mute: $e');
    }
  }

  /// Hold: neither side hears the other until it is taken off hold (the call and its timer keep running).
  // ponytail: local only, the other side isn't told it is on hold; add a socket event if they need to see it
  void toggleHold() {
    _isOnHold = !_isOnHold;
    for (final t in _localStream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !_isMuted && !_isOnHold;
    }
    for (final t in _remoteRenderer.srcObject?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !_isOnHold;
    }
    notifyListeners();
  }

  /// Toggle camera on/off (video calls only)
  Future<void> toggleCamera() async {
    try {
      if (_localStream == null || _callType != CallType.video) return;

      final videoTrack = _localStream!.getVideoTracks().first;
      _isCameraOn = !_isCameraOn;
      videoTrack.enabled = _isCameraOn;
      
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to toggle camera: $e');
    }
  }

  /// Switch between front and back camera
  Future<void> switchCamera() async {
    final tracks = _localStream?.getVideoTracks() ?? [];
    if (tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks.first);
    } catch (e) {
      debugPrint('Failed to switch camera: $e');
    }
  }

  /// Toggle speaker on/off
  Future<void> toggleSpeaker() async {
    try {
      _isSpeakerOn = !_isSpeakerOn;
      await _setAudioRoute(_isSpeakerOn);
      
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to toggle speaker: $e');
    }
  }

  Future<void> _setAudioRoute(bool useSpeaker) async {
    try {
      await Helper.setSpeakerphoneOn(useSpeaker);
    } catch (e) {
      debugPrint('Failed to set audio route: $e');
    }
  }

  /// The route can be reset while the call connects (seen on iPhone): apply the chosen route again
  void _ensureSpeakerOnConnection() {
    Future.delayed(const Duration(milliseconds: 500), () async {
      if (_callState == CallState.connected) await _setAudioRoute(_isSpeakerOn);
    });
  }

  /// Our TURN relay (short-lived credentials from the API) so calls connect on mobile data / strict NATs.
  /// Fetched per call; falls back to STUN only (never to an earlier call's expired credentials).
  Future<List<dynamic>> _loadIceServers() async {
    try {
      final token = getIt<AuthService>().authToken;
      if (token == null) return _stunServers;
      final res = await http
          .get(Uri.parse('${await Config.baseUrl}/webrtc/ice-servers'), headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final servers = json.decode(res.body)['data']?['iceServers'];
        if (servers is List && servers.isNotEmpty) return servers;
      }
    } catch (e) {
      debugPrint('Could not load ICE servers, using STUN only: $e');
    }
    return _stunServers;
  }

  Future<void> _createPeerConnection() async {
    try {
      _peerConnection = await createPeerConnection({
        'iceServers': await _loadIceServers(),
        'sdpSemantics': 'unified-plan',
        'iceCandidatePoolSize': 10,
        'bundlePolicy': 'balanced',
        'rtcpMuxPolicy': 'require',
      }).timeout(const Duration(seconds: 10));

      _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
        _socketService.emit('webrtc_ice_candidate', {
          'sessionId': _currentSessionId,
          'candidate': candidate.toMap(),
          'targetUserId': _remoteUserId,
        });
      };

      _peerConnection!.onAddStream = (MediaStream stream) {
        _remoteRenderer.srcObject = stream;
        // Not "connected" yet: that (and billing) waits for onConnectionState, i.e. media really flowing.
      };

      _peerConnection!.onRemoveStream = (MediaStream stream) {
        _remoteRenderer.srcObject = null;
      };

      _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
        switch (state) {
          case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
            // Reset reconnect attempts on successful connection
            _connectTimer?.cancel();
            _reconnectTimer?.cancel();
            _reconnectAttempts = 0;
            _isReconnecting = false;
            if (_callState != CallState.connected) {
              _updateCallState(CallState.connected);
            }
            break;
          case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
            _attemptReconnection();
            break;
          case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
            // Attempt reconnection on disconnection
            if (_callState == CallState.connected) _attemptReconnection();
            break;
          default:
            break;
        }
      };
    } catch (e) {
      throw Exception('Failed to create peer connection: $e');
    }
  }

  /// Create local media stream and add its tracks to the peer connection
  Future<void> _createLocalStream() async {
    try {
      await _requestMediaPermissions();

      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': _callType == CallType.video
            ? {
                'facingMode': 'user',
                'width': {'min': 320, 'ideal': 640, 'max': 1280},
                'height': {'min': 240, 'ideal': 480, 'max': 720},
                'frameRate': {'min': 15, 'ideal': 30, 'max': 30},
              }
            : false,
      }).timeout(const Duration(seconds: 10)); // can hang on iOS
      _localRenderer.srcObject = _localStream;

      for (final track in _localStream!.getTracks()) {
        track.enabled = true; // audio must be on (seen disabled on Android)
        await _peerConnection?.addTrack(track, _localStream!);
      }

      // Voice calls start on the earpiece like a phone call; video calls on the speaker
      _isSpeakerOn = _callType == CallType.video;
      await _setAudioRoute(_isSpeakerOn);
      notifyListeners();
    } catch (e) {
      throw Exception('Failed to access camera/microphone: $e');
    }
  }

  /// Request media permissions
  Future<void> _requestMediaPermissions() async {
    if (await Permission.microphone.request() != PermissionStatus.granted) {
      throw Exception('Microphone permission denied');
    }
    if (_callType == CallType.video && await Permission.camera.request() != PermissionStatus.granted) {
      throw Exception('Camera permission denied');
    }
  }

  /// Handle WebRTC offer
  Future<void> _handleOffer(Map<String, dynamic> data) async {
    try {
      final sessionId = data['sessionId'];
      final offer = data['offer'];
      final fromUserId = data['fromUserId'];

      if (sessionId != _currentSessionId) return;

      if (_peerConnection == null) {
        _pendingOffer = data; // answered once the peer connection exists
        return;
      }

      await _peerConnection!.setRemoteDescription(RTCSessionDescription(offer['sdp'], offer['type']));
      await _flushCandidates();

      final answer = await _peerConnection!.createAnswer();
      await _peerConnection!.setLocalDescription(answer);

      _socketService.emit('webrtc_answer', {
        'sessionId': sessionId,
        'answer': answer.toMap(),
        'targetUserId': fromUserId,
      });
    } catch (e) {
      debugPrint('Failed to handle offer: $e');
    }
  }

  /// Handle WebRTC answer
  Future<void> _handleAnswer(Map<String, dynamic> data) async {
    try {
      final sessionId = data['sessionId'];
      final answer = data['answer'];

      if (sessionId != _currentSessionId || !_isInitiator) return;

      final rtcAnswer = RTCSessionDescription(answer['sdp'], answer['type']);
      await _peerConnection!.setRemoteDescription(rtcAnswer);
      await _flushCandidates();
    } catch (e) {
      debugPrint('Failed to handle answer: $e');
    }
  }

  /// Handle ICE candidate
  Future<void> _handleIceCandidate(Map<String, dynamic> data) async {
    try {
      final sessionId = data['sessionId'];
      final candidate = data['candidate'];

      if (sessionId != _currentSessionId) return;

      final iceCandidate = RTCIceCandidate(
        candidate['candidate'],
        candidate['sdpMid'],
        candidate['sdpMLineIndex'],
      );

      if (_peerConnection == null || !_remoteDescriptionSet) {
        _pendingCandidates.add(iceCandidate);
        return;
      }
      await _peerConnection!.addCandidate(iceCandidate);
    } catch (e) {
      debugPrint('Failed to handle ICE candidate: $e');
    }
  }

  /// Create and send WebRTC offer
  Future<void> _createAndSendOffer({bool iceRestart = false}) async {
    try {
      if (_peerConnection == null) return;

      final offer = await _peerConnection!.createOffer(iceRestart ? {'mandatory': {'IceRestart': true}, 'optional': []} : {});
      await _peerConnection!.setLocalDescription(offer);

      _socketService.emit('webrtc_offer', {
        'sessionId': _currentSessionId,
        'targetUserId': _remoteUserId,
        'offer': offer.toMap(),
      });
    } catch (e) {
      debugPrint('Failed to create and send offer: $e');
      _updateCallState(CallState.failed);
    }
  }

  void _updateCallState(CallState newState) {
    if (_callState != newState) {
      _callState = newState;

      // Answered but media never connects: give up instead of showing "Connecting…" forever
      if (newState == CallState.connecting) {
        _connectTimer?.cancel();
        _connectTimer = Timer(const Duration(seconds: 40), () {
          if (_callState == CallState.connecting) _failCall();
        });
      }

      if (newState == CallState.connected) _ensureSpeakerOnConnection();

      _callStateController.add(newState);
      notifyListeners();
    }
  }

  /// Connection dropped: the caller restarts ICE on the same connection (the other side just answers the new
  /// offer). Gives up after [_maxReconnectAttempts] tries instead of hanging in "reconnecting" while billing runs.
  void _attemptReconnection() {
    if (_isReconnecting) return;
    _isReconnecting = true;
    _updateCallState(CallState.reconnecting);
    _reconnectTimer?.cancel();
    Future<void> tick() async {
      if (!_isReconnecting) return;
      if (_reconnectAttempts >= _maxReconnectAttempts) {
        await _failCall();
        return;
      }
      _reconnectAttempts++;
      if (_isInitiator) await _createAndSendOffer(iceRestart: true);
      if (_isReconnecting) _reconnectTimer = Timer(const Duration(seconds: 8), tick);
    }
    _reconnectTimer = Timer(_reconnectDelay, tick);
  }

  /// Media could not be (re)connected: tell the server so the astrologer is not left "busy", then clean up.
  Future<void> _failCall() async {
    if (_currentSessionId != null) _socketService.emit('end_call', {'session_id': _currentSessionId});
    _updateCallState(CallState.failed);
    await _cleanup();
  }

  /// Apply candidates that arrived before the remote description was set.
  Future<void> _flushCandidates() async {
    _remoteDescriptionSet = true;
    final queued = List.of(_pendingCandidates);
    _pendingCandidates.clear();
    for (final c in queued) {
      try {
        await _peerConnection?.addCandidate(c);
      } catch (e) {
        debugPrint('Queued ICE candidate rejected: $e');
      }
    }
  }

  /// Cleanup WebRTC resources
  Future<void> _cleanup() async {
    try {
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      _isReconnecting = false;
      _reconnectAttempts = 0;

      // Stop local stream
      if (_localStream != null) {
        _localStream!.getTracks().forEach((track) => track.stop());
        _localStream!.dispose();
        _localStream = null;
      }

      // Clear renderers
      _localRenderer.srcObject = null;
      _remoteRenderer.srcObject = null;

      // Close peer connection
      if (_peerConnection != null) {
        await _peerConnection!.close();
        _peerConnection = null;
      }

      // Reset state
      _currentSessionId = null;
      _answeredSessionId = null;
      _remoteUserId = null;
      _remoteUserName = null;
      _isInitiator = false;
      _isMuted = false;
      _isOnHold = false;
      _isCameraOn = true;
      // _isSpeakerOn is not reset: the audio route stays where it is, and the flag must match it

      _pendingOffer = null;
      _pendingCandidates.clear();
      _remoteDescriptionSet = false;
      _mediaReady = false;
      _connectTimer?.cancel();

      // Update state to idle
      if (_callState != CallState.idle) {
        _updateCallState(CallState.idle);
      }
    } catch (e) {
      debugPrint('WebRTC cleanup failed: $e');
    }
  }

  /// Dispose resources
  @override
  void dispose() {
    _cleanup();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    _callStateController.close();
    super.dispose();
  }

  /// Check if call is active
  bool get isCallActive => _callState == CallState.connected;
}