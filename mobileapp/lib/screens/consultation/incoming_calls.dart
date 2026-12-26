import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../services/api/error_reporting_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/call/call_service.dart';
import '../../services/notifications/notification_service.dart';
import '../../services/service_locator.dart';
import '../../services/socket/socket_service.dart';
import '../../services/webrtc/webrtc_service.dart' show WebRTCService, CallState;
import 'active_call.dart';

/// Incoming calls for a home screen: rings them (socket event or push) on the native call UI and opens the
/// call screen when answered there. Customer/astrologer Home and pandit Home both use it, so a free booking
/// call (bookings/booking_call.dart) rings everyone the same way as a paid call.
mixin IncomingCalls<T extends StatefulWidget> on State<T> {
  // Calls/chat requests already shown ('call:<id>' / 'chat:<id>'): the socket and the push both announce each one
  final Set<String> seenIncomingIds = {};
  // Session being handled by the Flutter UI (so CallKit's own "decline" on accept doesn't reject it)
  String? _activeIncomingSessionId;
  StreamSubscription<Map<String, dynamic>>? _incomingCallSub;
  StreamSubscription<Map<String, dynamic>>? _callRejectedSub;

  NotificationService get _notifications => getIt<NotificationService>();
  SocketService get _socket => getIt<SocketService>();

  /// Push + CallKit handlers; Home passes its chat/message ones too.
  Future<void> initCallNotifications({
    Function(Map<String, dynamic>)? onMessageNotification,
    Function(Map<String, dynamic>)? onNotificationTapped,
    Function(Map<String, dynamic>)? onIncomingChatNotification,
  }) async {
    try {
      await _notifications.initialize(
        // showIncomingCallDialog marks the session itself; marking it here first made the dialog think
        // the call was already shown, so nothing rang when the push beat the socket event
        onCallNotification: showIncomingCallDialog,
        // Answered / declined from the native CallKit UI (locked screen)
        onCallAnswered: handleCallKitAccepted,
        onCallDeclined: handleCallKitDeclined,
        onMessageNotification: onMessageNotification,
        onNotificationTapped: onNotificationTapped,
        onIncomingChatNotification: onIncomingChatNotification,
      );
    } catch (e) {
      debugPrint('❌ Failed to initialize notifications: $e');
    }
  }

  /// Socket listeners for incoming calls and for "your call was declined/missed/busy".
  void listenForCalls() {
    cancelCallListeners();
    _incomingCallSub = _socket.incomingCallStream.listen((data) {
      // Filter out incoming calls where we are the caller (support both snake_case and camelCase)
      final callerId = data['caller_id'] ?? data['callerId'];
      if (callerId != null && callerId == getIt<AuthService>().currentUser?.id) return;
      showIncomingCallDialog(data);
    });
    _callRejectedSub = _socket.callRejectedStream.listen((data) {
      if (!mounted) return;
      // The caller's only message about why the call didn't connect
      final busy = getIt<AuthService>().currentUser?.isCustomer == true
          ? 'The astrologer is busy on another call. Please try again in a few minutes.'
          : 'They are busy on another call. Please try again in a few minutes.';
      final text = switch (data['reason']) {
        'busy' => busy,
        'missed' => 'No answer. Please try again later.',
        _ => 'The call was declined.',
      };
      showAmToast(context, text, tone: AmTone.danger, duration: const Duration(seconds: 4));
    });
  }

  void cancelCallListeners() {
    _incomingCallSub?.cancel();
    _callRejectedSub?.cancel();
  }

  /// Handle when user accepts call from native CallKit UI (locked screen)
  void handleCallKitAccepted(Map<String, dynamic> data) async {
    final sid = data['session_id']?.toString() ?? '';
    // One call screen per call, even if CallKit reports the accept twice
    if (sid.isEmpty || !seenIncomingIds.add('accepted:$sid')) return;
    _activeIncomingSessionId = sid;

    // iPhone: keep the native call open while talking; with the screen locked the mic only works
    // while CallKit has an active call (the call screen ends it). Android: close its ringing UI.
    if (Platform.isIOS && sid.isNotEmpty) {
      await NotificationService.markCallConnected(callUuid(sid));
    } else {
      await _notifications.endCallKit(sessionId: sid);
    }

    // Normalize the call data to use snake_case consistently
    final normalizedData = <String, dynamic>{
      ...data,
      'session_id': data['session_id'] ?? '',
      'caller_id': data['caller_id'] ?? '',
      'caller_name': data['caller_name'] ?? 'Unknown Caller',
      'call_type': data['call_type'] ?? 'voice',
      'rate_per_minute': data['rate_per_minute'] ?? 0,
    };

    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (context) => ActiveCallScreen(callData: normalizedData, isIncoming: true)),
      );
    }
  }

  /// Handle when user declines call from native CallKit UI (locked screen)
  void handleCallKitDeclined(Map<String, dynamic> data) async {
    final sessionId = data['session_id']?.toString();

    // End this call's CallKit notification first (a next call already ringing survives)
    await _notifications.endCallKit(sessionId: sessionId);

    // Accepting closes CallKit's ringing UI, which reports a "decline": ignore it for the accepted call.
    // (Per call, so it can't stick and swallow the real decline of a later call.)
    if (sessionId != null && seenIncomingIds.contains('accepted:$sessionId')) return;

    // If this is the same session we're tracking (regardless of how it was set), don't reject
    if (sessionId != null && _activeIncomingSessionId != null && sessionId == _activeIncomingSessionId) return;

    // Only send reject if this session is NOT being handled by Flutter UI
    // This happens when app is in background/killed and user ACTUALLY declines from CallKit
    ErrorReportingService.callTrace('decline -> reject_call', 'session=$sessionId');
    if (sessionId != null && sessionId.isNotEmpty) {
      await _socket.rejectCallSession(sessionId, reason: 'declined');
    }
  }

  /// Incoming call reported by the socket (or the push while the app is open): ring it on the same
  /// native call screen the push uses, so every case looks and sounds the same.
  Future<void> showIncomingCallDialog(Map<String, dynamic> callData) async {
    final sid = callData['session_id']?.toString();
    // iPhone rings through its VoIP push / CallKit; never ring over a call already in progress
    if (Platform.isIOS || sid == null || !seenIncomingIds.add('call:$sid')) return;
    if (!const {CallState.idle, CallState.ended, CallState.rejected, CallState.failed}.contains(getIt<WebRTCService>().callState)) return;
    final ringing = await FlutterCallkitIncoming.activeCalls();
    if (ringing.any((c) => c.id.toLowerCase() == callUuid(sid).toLowerCase())) return; // push already rang it
    await _notifications.showCallNotification(
      callerId: callData['caller_id']?.toString() ?? '',
      callerName: callData['caller_name']?.toString() ?? 'Incoming Call',
      callType: callData['call_type']?.toString() ?? 'voice',
      sessionId: sid,
      extraData: callData,
    );
  }
}
