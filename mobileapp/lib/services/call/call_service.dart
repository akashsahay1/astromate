import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../models/call.dart';
import '../api/bookings_api_service.dart';
import '../api/calls_api_service.dart';
import '../auth/auth_service.dart';
import '../socket/socket_service.dart';
import '../service_locator.dart';
import '../webrtc/webrtc_service.dart' show WebRTCService;

/// CallKit id for a call session, the same on the server (server.mjs callUuid) and in VoIP pushes,
/// so one call can't show up twice and can be ended from anywhere.
String callUuid(String sessionId) {
  final h = sessionId.padLeft(32, '0');
  final x = h.substring(h.length - 32);
  return '${x.substring(0, 8)}-${x.substring(8, 12)}-${x.substring(12, 16)}-${x.substring(16, 20)}-${x.substring(20)}';
}

/// The incoming call banner's second line; a booking call names its puja/plan.
String callBanner(Object? callType, Object? bookingService) {
  final service = '${bookingService ?? ''}';
  if (service.isNotEmpty) return '$service · free call';
  return '$callType'.toLowerCase() == 'video' ? 'Incoming video call' : 'Incoming voice call';
}

class CallService extends ChangeNotifier {
  static const _screenChannel = MethodChannel('astromate/call_screen');

  /// Keep the screen on during a call/chat; [proximity] lets the ear blank the screen on voice calls.
  /// Native side: MainActivity.kt / AppDelegate.swift.
  static Future<void> setScreenMode({bool awake = false, bool proximity = false}) async {
    try {
      await _screenChannel.invokeMethod('set', {'awake': awake, 'proximity': proximity});
    } catch (_) {
      // tests/other platforms: no native side
    }
  }

  static CallService? _instance;
  static CallService get instance => _instance ??= CallService._();

  CallService._();

  final CallsApiService _callsApiService = getIt<CallsApiService>();
  final SocketService _socketService = SocketService.instance;

  // The open call screen's data (to return to the call from Home)
  Map<String, dynamic>? _activeCallData;
  Map<String, dynamic>? get activeCallData => _activeCallData;

  /// Connect the socket (call history is loaded by the screens that show it, not before every call)
  Future<void> initialize() => _socketService.ensureConnected(maxRetries: 3);

  /// Start a new call session with an astrologer
  Future<CallSession> startCallSession(String astrologerId, CallType callType) async {
    if (!_socketService.isConnected) await _socketService.ensureConnected(maxRetries: 3);

    final userId = getIt<AuthService>().currentUser?.id;
    if (userId == null) throw Exception('User not logged in');

    final result = await _callsApiService.createCallSession(
      userId: userId,
      astrologerId: astrologerId,
      callType: callType == CallType.video ? 'video' : 'voice',
    );
    if (!result['success']) throw Exception(result['error'] ?? 'Failed to create call session');

    final session = result['session'] as CallSession;
    // Signalling listeners must exist before the astrologer can answer
    await getIt<WebRTCService>().initialize();
    await _socketService.initiateCallSession(
      sessionId: session.id,
      astrologerId: astrologerId,
      callType: callType.name,
    );
    return session;
  }

  /// Free in-app voice call between a booking's customer and its pandit/astrologer, started by either
  /// side; returns the call screen's data. No billing: the screen sees booking_id and shows it as free.
  Future<Map<String, dynamic>> startBookingCall(String bookingId) async {
    if (!_socketService.isConnected) await _socketService.ensureConnected(maxRetries: 3);
    final me = getIt<AuthService>().currentUser;
    if (me == null) throw Exception('User not logged in');
    final r = await BookingsApi.startCall(bookingId);
    final sid = '${r['session_id']}';
    final receiver = Map<String, dynamic>.from(r['receiver'] as Map);
    await getIt<WebRTCService>().initialize(); // signalling listeners before the other side can answer
    await _socketService.initiateCallSession(sessionId: sid, astrologerId: '${receiver['id']}', callType: 'voice');
    return {
      'session_id': sid,
      'call_type': 'voice',
      'receiver_id': receiver['id'],
      'receiver_name': receiver['name'],
      'receiver_profile_image': receiver['profile_image'],
      'caller_id': me.id,
      'caller_name': me.name,
      'booking_id': bookingId,
      'booking_service': (r['booking'] as Map?)?['service_name'],
    };
  }

  /// Set active call screen data
  void setCallScreenActive(Map<String, dynamic> callData) {
    _activeCallData = callData;
    notifyListeners();
  }

  /// Clear active call screen data
  void clearCallScreenActive() {
    _activeCallData = null;
    notifyListeners();
  }

  /// Check if there's an active call to return to
  bool get hasActiveCallToReturn => _activeCallData != null;

  /// Before logout: end the call that is still open
  Future<void> cleanup() async {
    final sid = (_activeCallData?['session_id'] ?? _activeCallData?['sessionId'])?.toString();
    if (sid != null) _socketService.emit('end_call', {'session_id': sid});
    clearCallScreenActive();
  }
}
