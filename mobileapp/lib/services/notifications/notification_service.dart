import 'dart:convert';
import 'package:dio/dio.dart';
import 'dart:io';
import '../api/error_reporting_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:uuid/uuid.dart';
import '../../common/design/brand.dart';
import '../api/user_api_service.dart';
import '../local/local_storage_service.dart';
import '../service_locator.dart';
import '../auth/auth_service.dart';
import '../call/call_service.dart' show callBanner, callUuid;
import 'notification_router.dart';
import '../../screens/bookings/assigned_bookings.dart' show BookingPrompter;

/// Service for handling both Firebase push notifications and local notifications
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  // getter, not a field: FirebaseMessaging.instance throws when Firebase isn't configured
  FirebaseMessaging get _firebaseMessaging => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();
  final Uuid _uuid = const Uuid();

  String? _fcmToken;
  bool _listening = false; // CallKit/FCM listeners registered (see initialize)
  Function(Map<String, dynamic>)? _onCallNotification;
  Function(Map<String, dynamic>)? _onCallAnswered;
  Function(Map<String, dynamic>)? _onCallDeclined;
  Function(Map<String, dynamic>)? _onMessageNotification;
  Function(Map<String, dynamic>)? _onNotificationTapped;
  Function(Map<String, dynamic>)? _onIncomingChatNotification;

  /// Set by the call screen while a call is live: the user hung up from the native call UI.
  static VoidCallback? onNativeHangUp;

  /// iPhone call kept open in CallKit while talking (see [markCallConnected]). Only an "ended"
  /// event for this call is a real hang-up; the "ended" that our own endAllCalls() fires (e.g.
  /// Android closing its ringing screen on answer) must not end the call.
  static String? _connectedCallUuid;
  static Future<void> markCallConnected(String uuid) async {
    _connectedCallUuid = uuid;
    await FlutterCallkitIncoming.setCallConnected(uuid);
  }

  /// Android: report the live call to the system (ongoing-call notification + phone-call foreground service).
  /// Without it Android cuts the mic and then the connection once the screen locks, and the server ends
  /// the call. Ended with the call by [endCallKit].
  static Future<void> markAndroidCallOngoing(String sessionId, String name, {required bool video}) async {
    final params = CallKitParams(
      id: callUuid(sessionId),
      nameCaller: name,
      appName: 'Astromate',
      handle: name,
      type: video ? 1 : 0,
      extra: {'session_id': sessionId},
      android: const AndroidParams(isShowCallID: false),
    );
    await FlutterCallkitIncoming.startCall(params);
    await FlutterCallkitIncoming.setCallConnected(params.id);
  }

  /// Initialize the notification service
  Future<void> initialize({
    Function(Map<String, dynamic>)? onCallNotification,
    Function(Map<String, dynamic>)? onCallAnswered,
    Function(Map<String, dynamic>)? onCallDeclined,
    Function(Map<String, dynamic>)? onMessageNotification,
    Function(Map<String, dynamic>)? onNotificationTapped,
    Function(Map<String, dynamic>)? onIncomingChatNotification,
  }) async {
    // initialize() is also called without callbacks (AuthService, to get the token): keep Home's
    _onCallNotification = onCallNotification ?? _onCallNotification;
    _onCallAnswered = onCallAnswered ?? _onCallAnswered;
    _onCallDeclined = onCallDeclined ?? _onCallDeclined;
    _onMessageNotification = onMessageNotification ?? _onMessageNotification;
    _onNotificationTapped = onNotificationTapped ?? _onNotificationTapped;
    _onIncomingChatNotification = onIncomingChatNotification ?? _onIncomingChatNotification;

    // Listeners are registered once. initialize() runs again at every login and every Home start;
    // registering again made every CallKit accept and every push fire twice (two call screens).
    // Later calls only refresh the callbacks above and re-send the push token (the new user needs it).
    if (_listening) {
      if (Firebase.apps.isNotEmpty) await _getFCMToken();
      return;
    }
    _listening = true;

    await _initializeLocalNotifications();
    await _initializeCallKit();
    await _resumeAcceptedCall();
    await _askFullScreenCallPermission();
    // Push needs Firebase; skip it (local notifications + CallKit still work) until it's configured
    if (Firebase.apps.isEmpty) {
      debugPrint('Firebase not configured — push notifications disabled');
      return;
    }
    await _initializeFirebaseMessaging();
    await _requestPermissions();
    await _getFCMToken();
    _setupMessageHandlers();
  }

  /// Initialize CallKit for native incoming call UI
  Future<void> _initializeCallKit() async {
    try {
      // Listen for CallKit events
      FlutterCallkitIncoming.onEvent.listen((CallEvent? event) {
        if (event == null) return;
        ErrorReportingService.callTrace('callkit_event ${event.runtimeType}', WidgetsBinding.instance.lifecycleState.toString());
        switch (event) {
          case CallEventActionCallAccept(:final callKitParams):
            _handleCallKitAccept(callKitParams.toJson());
          case CallEventActionCallDecline(:final callKitParams):
            _handleCallKitDecline(callKitParams.toJson());
          case CallEventActionCallEnded(:final callKitParams):
            if (_connectedCallUuid != null && callKitParams.id.toLowerCase() == _connectedCallUuid!.toLowerCase()) {
              _connectedCallUuid = null;
              onNativeHangUp?.call(); // red button on the iPhone lock-screen call UI
            }
          default:
            break;
        }
      });
    } catch (e) {
      debugPrint('Failed to initialize CallKit: $e');
    }
  }

  /// App was closed and the call was answered from the lock screen: the Accept event fired before
  /// anything listened, so pick the accepted call up from CallKit's own list (raw maps: the plugin's
  /// Dart model drops the accepted flag; Android calls it isAccepted, iOS accepted).
  Future<void> _resumeAcceptedCall() async {
    try {
      final calls = await const MethodChannel('flutter_callkit_incoming').invokeMethod('activeCalls');
      if (calls is! List) return;
      for (final c in calls) {
        final m = Map<String, dynamic>.from(c as Map);
        if (m['isAccepted'] == true || m['accepted'] == true) {
          _handleCallKitAccept(m);
          return;
        }
      }
    } catch (e) {
      debugPrint('Could not check accepted calls: $e');
    }
  }

  /// Android 14+ only lets an app wake the screen with a full-screen call if the user allows it.
  /// Astrologers receive calls, so send them to that setting (once a day while it's off); otherwise
  /// calls are just a banner.
  Future<void> _askFullScreenCallPermission() async {
    if (!Platform.isAndroid || getIt<AuthService>().currentUser?.isAstrologer != true) return;
    try {
      // Full-screen calls: without it a locked phone never wakes for a call.
      // Display over other apps: without it, a call while using another app is only a small banner.
      final fullScreen = await FlutterCallkitIncoming.canUseFullScreenIntent();
      final overlay = await Permission.systemAlertWindow.isGranted;
      if (fullScreen && overlay) return;
      // Ask again (once a day) until both are allowed
      final prefs = await SharedPreferences.getInstance();
      final today = DateTime.now().toIso8601String().substring(0, 10);
      if (prefs.getString('asked_call_permissions_day') == today) return;
      await prefs.setString('asked_call_permissions_day', today);
      if (!fullScreen) await FlutterCallkitIncoming.requestFullIntentPermission();
      if (!overlay) await Permission.systemAlertWindow.request();
    } catch (e) {
      debugPrint('Full-screen call permission check failed: $e');
    }
  }

  /// The call data CallKit carries: our 'extra' map, or the body itself if it has the session id
  static Map<String, dynamic>? _callDataOf(Map<String, dynamic>? body) {
    if (body == null) return null;
    final extra = body['extra'];
    if (extra is Map && extra.isNotEmpty) return Map<String, dynamic>.from(extra);
    if (body['session_id'] != null || body['sessionId'] != null) return Map<String, dynamic>.from(body);
    return null;
  }

  void _handleCallKitAccept(Map<String, dynamic>? body) {
    final callData = _callDataOf(body);
    if (callData != null) _onCallAnswered?.call(callData);
  }

  void _handleCallKitDecline(Map<String, dynamic>? body) {
    final callData = _callDataOf(body);
    if (callData != null) _onCallDeclined?.call(callData);
  }

  /// Initialize local notifications
  Future<void> _initializeLocalNotifications() async {
    const AndroidInitializationSettings androidSettings = AndroidInitializationSettings('@drawable/ic_notification');
    
    const DarwinInitializationSettings iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
      macOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) async {
        if (response.payload != null && response.payload!.isNotEmpty) {
          final data = Map<String, dynamic>.from(jsonDecode(response.payload!) as Map);
          openTapped(data);
        }
      },
    );

    // Channels the server pushes to must exist, or Android files the push under a silent fallback.
    // A channel's importance is fixed once created, hence the new 'alerts' id (old 'general' was quiet).
    final android = _localNotifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(const AndroidNotificationChannel('alerts', 'Alerts',
        description: 'Bookings, orders, reviews, payments and account updates', importance: Importance.high));
    await android?.createNotificationChannel(const AndroidNotificationChannel('chat_requests', 'Chat requests',
        description: 'New chat requests from customers', importance: Importance.max));
  }

  /// Initialize Firebase Messaging
  Future<void> _initializeFirebaseMessaging() async {
    // Configure Firebase Messaging settings
    await _firebaseMessaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  /// Request notification permissions
  Future<void> _requestPermissions() async {
    await Permission.notification.request();
    await _firebaseMessaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );
  }

  /// Get FCM token for push notifications
  Future<void> _getFCMToken() async {
    try {
      // iOS: the APNs token must exist first, and can take a moment
      if (Platform.isIOS && await _firebaseMessaging.getAPNSToken() == null) {
        await Future.delayed(const Duration(seconds: 2));
        if (await _firebaseMessaging.getAPNSToken() == null) debugPrint('APNs token not available: no push on this iPhone yet');
      }

      _fcmToken = await _firebaseMessaging.getToken();
      if (_fcmToken != null) await _updateTokenOnServer(_fcmToken!);
    } catch (e) {
      debugPrint('Failed to get FCM token: $e');
    }
  }

  /// Setup message handlers for different app states
  /// One tap path for a push and for a row in the notifications list: the router opens booking / order /
  /// wallet screens; calls and chats fall back to the home screen's handler.
  void openTapped(Map<String, dynamic> data) {
    if (!openFromNotification(data)) _onNotificationTapped?.call(data);
  }

  /// Unread in-app notifications, shown on the bell badge.
  static final unread = ValueNotifier<int>(0);

  static Future<void> refreshUnread() async {
    try {
      final body = (await getIt<Dio>().get('/notifications', queryParameters: {'unread_only': true, 'limit': 1})).data;
      if (body['success'] == true) unread.value = (body['data']?['unread_count'] as num?)?.toInt() ?? 0;
    } catch (_) {} // badge is a hint; the list itself still loads on tap
  }

  void _setupMessageHandlers() {
    _firebaseMessaging.onTokenRefresh.listen((token) {
      _fcmToken = token;
      _updateTokenOnServer(token);
    });

    // Handle messages when app is in foreground
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      handleMessage(message, isBackground: false);
      refreshUnread(); // server stores the notification before pushing, so the count is already right
      if (message.data['type'] == 'booking_update' && message.data['for'] == 'expert') BookingPrompter.ping.value++;
    });

    // Handle messages when app is in background but not terminated
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      handleMessage(message, isBackground: true);
    });

    // The notification that launched the app
    FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? message) {
      if (message != null) handleMessage(message, isBackground: true);
    });
  }

  /// Handle incoming Firebase messages
  void handleMessage(RemoteMessage message, {required bool isBackground}) {
    final data = message.data;
    final notificationType = data['type'] ?? '';

    // isBackground = the user TAPPED a notification the OS already showed: open the right place,
    // don't show it a second time. (Incoming call/chat keep their own handling below.)
    if (isBackground && notificationType != 'incoming_call' && notificationType != 'incoming_chat') {
      openTapped(data);
      return;
    }

    switch (notificationType) {
      case 'incoming_call':
        _handleIncomingCallNotification(data, isBackground);
      case 'incoming_chat':
        // Only the in-app chat request screen: the app is open (or the user just tapped the system
        // notification, which the OS already showed), so a local notification would be a duplicate.
        _onIncomingChatNotification?.call(data);
      case 'new_message':
        _onMessageNotification?.call(data);
      case 'call_ended':
        _localNotifications.cancel(id: 1);
      case 'call_missed':
        _handleMissedCallNotification(data);
      default:
        // Bookings, orders, products, wallet, payouts…: Android only shows these when the app is in
        // the background, so show them ourselves while it is open (iPhone shows them already, see
        // setForegroundNotificationPresentationOptions).
        final n = message.notification;
        if (Platform.isAndroid && n?.title != null) showGeneralNotification(title: n!.title!, body: n.body ?? '', payload: data);
    }
  }

  /// Handle incoming call notifications
  void _handleIncomingCallNotification(Map<String, dynamic> data, bool isBackground) async {
    // Tapped an incoming-call push: main.dart's background handler already rang it when it arrived.
    // Ringing again could raise the call screen for a call that is long over.
    if (isBackground) return;
    // One ring screen and one ringtone for every case: always the native call screen (same id as the
    // push/socket, so a call reported twice still rings once)
    ErrorReportingService.callTrace('push incoming_call', 'background=$isBackground session=${data['session_id']}');
    {
      await showCallNotification(
        callerId: data['caller_id'] ?? '',
        callerName: data['caller_name'] ?? 'Incoming Call',
        callType: data['call_type'] ?? 'voice',
        sessionId: data['session_id'] ?? '',
        extraData: data, // Pass all data including astrologer info
      );
    }

    // Always notify the call notification handler to track the session
    // This is needed to prevent CallKit decline from rejecting handled calls
    _onCallNotification?.call(data);
  }

  /// Handle missed call notifications
  void _handleMissedCallNotification(Map<String, dynamic> data) async {
    // Caller hung up / nobody answered: stop the ringing CallKit screen too
    ErrorReportingService.callTrace('missed push -> endAllCalls', 'session=${data['session_id']}');
    await FlutterCallkitIncoming.endAllCalls();
    await showGeneralNotification(
      title: 'Missed Call',
      body: 'You missed a call from ${data['caller_name'] ?? 'Unknown'}',
      payload: data,
    );
  }

  /// Show incoming call notification with native CallKit UI
  /// This will ring like a real phone call even when screen is locked
  Future<void> showCallNotification({
    required String callerId,
    required String callerName,
    required String callType,
    required String sessionId,
    Map<String, dynamic>? extraData,
  }) async {
    // Same id as the server/VoIP push uses, so a call reported twice shows once
    final callKitId = sessionId.isNotEmpty ? callUuid(sessionId) : _uuid.v4();

    // Prepare extra data to pass through CallKit
    final Map<String, dynamic> extra = {
      'type': 'incoming_call',
      'caller_id': callerId,
      'caller_name': callerName,
      'call_type': callType,
      'session_id': sessionId,
      ...?extraData,
    };

    // Configure CallKit parameters
    final params = CallKitParams(
      id: callKitId,
      nameCaller: callerName,
      appName: 'Astromate',
      avatar: null, // Can set avatar URL here
      handle: callBanner(callType, extraData?['booking_service']), // banner text (was the internal user id)
      type: callType.toLowerCase() == 'video' ? 1 : 0, // 0 = audio, 1 = video
      missedCallNotification: const NotificationParams(
        showNotification: true,
        isShowCallback: false,
        subtitle: 'Missed call',
        callbackText: 'Call back',
      ),
      duration: 45000, // Ring for 45 seconds
      extra: extra,
      headers: <String, dynamic>{},
      android: AndroidParams(
        textAccept: 'Answer',
        textDecline: 'Decline',
        isCustomNotification: false,
        isShowLogo: false, // the ring screen shows an 'Astromate · Voice call' line instead
        ringtonePath: 'system_ringtone_default',
        // the ring screen itself is Arvind ji's white design (packages/flutter_callkit_incoming activity layout)
        backgroundColor: '#FFFFFF',
        backgroundUrl: null,
        actionColor: _hex(B.success),
        textColor: '#171717',
        incomingCallNotificationChannelName: 'Incoming Calls',
        missedCallNotificationChannelName: 'Missed Calls',
        isShowCallID: false,
        isShowFullLockedScreen: true,
      ),
      ios: const IOSParams(
        iconName: 'CallKitLogo',
        handleType: 'generic',
        supportsVideo: true,
        maximumCallGroups: 1,
        maximumCallsPerCallGroup: 1,
        audioSessionMode: 'default',
        audioSessionActive: true,
        audioSessionPreferredSampleRate: 44100.0,
        audioSessionPreferredIOBufferDuration: 0.005,
        supportsDTMF: false,
        supportsHolding: false,
        supportsGrouping: false,
        supportsUngrouping: false,
        ringtonePath: 'system_ringtone_default',
      ),
    );

    // Show native incoming call UI
    await FlutterCallkitIncoming.showCallkitIncoming(params);
  }

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  /// End the native call screen (call ends or is rejected). With [sessionId] only that call (its id is
  /// [callUuid], also for calls rung by a VoIP push), so a next call already ringing survives; else all.
  Future<void> endCallKit({String? sessionId}) async {
    ErrorReportingService.callTrace('endCallKit', 'session=$sessionId');
    _connectedCallUuid = null; // we are ending it ourselves: not a hang-up from the native UI
    if (sessionId != null && sessionId.isNotEmpty) {
      await FlutterCallkitIncoming.endCall(callUuid(sessionId));
    } else {
      await FlutterCallkitIncoming.endAllCalls();
    }
  }

  /// iPhone PushKit token (for ringing when the app is closed); null elsewhere or not ready yet.
  Future<String?> voipToken() async {
    if (!Platform.isIOS) return null;
    try {
      final t = await FlutterCallkitIncoming.getDevicePushTokenVoIP();
      return t is String && t.isNotEmpty ? t : null;
    } catch (_) {
      return null;
    }
  }

  /// Show general notification
  Future<void> showGeneralNotification({
    required String title,
    required String body,
    Map<String, dynamic>? payload,
  }) async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'alerts',
      'Alerts',
      channelDescription: 'Bookings, orders, reviews, payments and account updates',
      importance: Importance.high,
      priority: Priority.high,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails();

    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payloadString = payload != null ? jsonEncode(payload) : null;

    await _localNotifications.show(
      id: 1000 + DateTime.now().millisecondsSinceEpoch % 100000, // own id: one alert doesn't replace another
      title: title,
      body: body,
      notificationDetails: notificationDetails,
      payload: payloadString,
    );
  }

  /// Get the current FCM token
  String? get fcmToken => _fcmToken;

  /// Update FCM token on server
  Future<void> _updateTokenOnServer(String token) async {
    try {
      final userApiService = getIt<UserApiService>();
      final localStorage = getIt<LocalStorageService>();
      
      if (await localStorage.getAuthToken() == null) return;
      await userApiService.updateFcmToken(fcmToken: token, voipToken: await voipToken());
    } catch (e) {
      debugPrint('Failed to update FCM token on server: $e');
      // Don't throw error - FCM token update is not critical
    }
  }
}

// Note: Background message handler is defined in main.dart to avoid duplicate definitions