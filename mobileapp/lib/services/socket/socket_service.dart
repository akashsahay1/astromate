import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as socket_io;
import '../../models/chat.dart';
import '../../models/user.dart';
import '../../config/config.dart';
import '../service_locator.dart';
import '../local/local_storage_service.dart';
import '../network/dio_client.dart';

class SocketService extends ChangeNotifier {
  static SocketService? _instance;
  static SocketService get instance => _instance ??= SocketService._();
  
  SocketService._();

  socket_io.Socket? _socket;

  /// Astrologer id → 'online' | 'busy' | 'offline', pushed by the server the moment it changes
  /// (a full snapshot on connect, then one change at a time). Cards listen to this to update in place.
  static final ValueNotifier<Map<String, String>> liveStatus = ValueNotifier(const {});
  final LocalStorageService _localStorage = getIt<LocalStorageService>();
  
  // Connection state
  bool _isConnected = false;
  bool _isConnecting = false;
  String? _currentChatSessionId;
  User? _currentUser;
  
  // Stream controllers for real-time data
  final StreamController<ChatMessage> _messageStreamController =
      StreamController<ChatMessage>.broadcast();
  final StreamController<bool> _connectionStreamController =
      StreamController<bool>.broadcast();
  final StreamController<Map<String, dynamic>> _typingStreamController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _incomingCallStreamController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _incomingChatStreamController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _chatAcceptedStreamController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _chatRejectedStreamController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _chatEndedStreamController =
      StreamController<Map<String, dynamic>>.broadcast();

  // Call-related stream controllers (matching chat pattern)
  final StreamController<Map<String, dynamic>> _callAnsweredStreamController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _callRejectedStreamController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _callEndedStreamController =
      StreamController<Map<String, dynamic>>.broadcast();

  // Getters
  bool get isConnected => _isConnected;
  String? get currentChatSessionId => _currentChatSessionId;

  /// Ensure socket is connected, with retry logic
  /// Throws exception if connection fails after retries
  Future<void> ensureConnected({int maxRetries = 3, Duration timeout = const Duration(seconds: 10)}) async {
    if (_isConnected) return;

    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        if (!_isConnecting) {
          await connect();
        }

        // Wait for connection with timeout
        await waitForConnection(timeout: timeout);

        if (_isConnected) return;
      } catch (e) {
        if (attempt == maxRetries) {
          throw Exception('Failed to connect to server after $maxRetries attempts');
        }
        // Wait before retry
        await Future.delayed(Duration(seconds: attempt));
      }
    }

    throw Exception('Failed to establish socket connection');
  }

  /// Wait for socket connection with timeout
  Future<void> waitForConnection({Duration timeout = const Duration(seconds: 10)}) async {
    if (_isConnected) return;

    final completer = Completer<void>();
    Timer? timeoutTimer;
    StreamSubscription<bool>? subscription;

    timeoutTimer = Timer(timeout, () {
      if (!completer.isCompleted) {
        subscription?.cancel();
        completer.completeError(TimeoutException('Socket connection timed out'));
      }
    });

    subscription = connectionStream.listen((connected) {
      if (connected && !completer.isCompleted) {
        timeoutTimer?.cancel();
        subscription?.cancel();
        completer.complete();
      }
    });

    // Check if already connected
    if (_isConnected && !completer.isCompleted) {
      timeoutTimer.cancel();
      subscription.cancel();
      return;
    }

    return completer.future;
  }
  
  // Streams
  Stream<ChatMessage> get messageStream => _messageStreamController.stream;
  Stream<bool> get connectionStream => _connectionStreamController.stream;
  Stream<Map<String, dynamic>> get typingStream => _typingStreamController.stream;
  Stream<Map<String, dynamic>> get incomingCallStream => _incomingCallStreamController.stream;
  Stream<Map<String, dynamic>> get incomingChatStream => _incomingChatStreamController.stream;
  Stream<Map<String, dynamic>> get chatAcceptedStream => _chatAcceptedStreamController.stream;
  Stream<Map<String, dynamic>> get chatRejectedStream => _chatRejectedStreamController.stream;
  Stream<Map<String, dynamic>> get chatEndedStream => _chatEndedStreamController.stream;

  // Call streams (matching chat pattern)
  Stream<Map<String, dynamic>> get callAnsweredStream => _callAnsweredStreamController.stream;
  Stream<Map<String, dynamic>> get callRejectedStream => _callRejectedStreamController.stream;
  Stream<Map<String, dynamic>> get callEndedStream => _callEndedStreamController.stream;

  /// Initialize socket connection
  Future<void> connect({String? serverUrl}) async {
    if (_isConnected || _isConnecting) return;
    
    _isConnecting = true;
    notifyListeners();
    
    try {
      // Get auth token and user info
      final authToken = await _localStorage.getAuthToken();
      final userMap = _localStorage.getUserMap();
      if (userMap != null) {
        _currentUser = User.fromJson(userMap);
      }
      
      if (authToken == null || _currentUser == null) {
        throw Exception('User not authenticated');
      }
      
      // Socket.IO server URL (use provided or from config)
      final socketUrl = serverUrl ?? await Config.socketUrl;


      // Fresh socket every time: the io() cache would otherwise hand back the old Manager and we'd stack
      // a second set of handlers on it (duplicate messages, duplicate incoming-call screens).
      _socket?.dispose();
      _socket = socket_io.io(socketUrl,
        socket_io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .enableForceNew()
          .enableAutoConnect()
          // read the token on every (re)connect so a refreshed token is used, not the one from first connect
          .setAuthFn((cb) async => cb({'token': await _localStorage.getAuthToken() ?? authToken}))
          .build()
      );
      
      // Setup event listeners
      _setupEventListeners();
      
    } catch (e) {
      _isConnecting = false;
      notifyListeners();
      rethrow;
    }
  }

  /// Setup socket event listeners
  void _setupEventListeners() {
    if (_socket == null) return;
    
    // Connection events
    // The server joins our user room from the token at connect (no separate "authenticate" step)
    _socket!.onConnect((_) {
      _isConnected = true;
      _isConnecting = false;
      _connectionStreamController.add(true);

      // After a network drop the server forgets our rooms — rejoin the open chat
      if (_currentChatSessionId != null) {
        _socket!.emit('join_chat_session', {'sessionId': _currentChatSessionId});
      }

      notifyListeners();
    });

    _socket!.onDisconnect((_) {
      _isConnected = false;
      _isConnecting = false;
      _connectionStreamController.add(false);
      notifyListeners();
    });

    _socket!.onConnectError((error) {
      debugPrint('Socket connection error: $error');
      _isConnected = false;
      _isConnecting = false;
      _connectionStreamController.add(false);
      notifyListeners();
    });
    
    _socket!.on('authentication_error', (data) {
      // User not found / deleted / token dead: log out
      final errorMsg = data?.toString().toLowerCase() ?? '';
      if (errorMsg.contains('not found') ||
          errorMsg.contains('invalid') ||
          errorMsg.contains('expired') ||
          errorMsg.contains('deleted')) {
        if (DioClient.onAuthFailure != null) {
          DioClient.onAuthFailure!('Socket authentication failed');
        }
      }
    });

    // Force logout event - triggered when admin deletes the user
    _socket!.on('force_logout', (data) {
      final reason = data?['reason']?.toString() ?? 'Account deleted';
      if (DioClient.onAuthFailure != null) {
        DioClient.onAuthFailure!(reason);
      }
    });

    // Chat events (no payloads in logs: they carry message text)
    _socket!.on('new_message', (data) {
      try {
        _messageStreamController.add(ChatMessage.fromJson(data));
      } catch (e) {
        debugPrint('Failed to parse message: $e');
      }
    });
    // The sender's own message comes back in 'message'
    _socket!.on('message_sent', (data) {
      try {
        if (data['message'] != null) _messageStreamController.add(ChatMessage.fromJson(data['message']));
      } catch (e) {
        debugPrint('Failed to parse sent message: $e');
      }
    });
    _socket!.on('typing_start', (data) => _typingStreamController.add({...data, 'isTyping': true}));
    _socket!.on('typing_stop', (data) => _typingStreamController.add({...data, 'isTyping': false}));

    void forward(String event, StreamController<Map<String, dynamic>> to) => _socket!.on(event, (data) {
          if (data is Map) to.add(Map<String, dynamic>.from(data));
        });
    forward('incoming_call', _incomingCallStreamController);
    forward('incoming_chat', _incomingChatStreamController);
    forward('chat_accepted', _chatAcceptedStreamController);
    forward('chat_rejected', _chatRejectedStreamController);
    forward('chat_ended', _chatEndedStreamController);
    forward('call_answered', _callAnsweredStreamController);
    forward('call_rejected', _callRejectedStreamController);
    forward('call_ended', _callEndedStreamController);
    _socket!.on('astrologer_statuses', (data) {
      if (data is Map) liveStatus.value = data.map((k, v) => MapEntry('$k', '$v'));
    });
    _socket!.on('astrologer_status', (data) {
      if (data is Map && data['astrologer_id'] != null) {
        liveStatus.value = {...liveStatus.value, '${data['astrologer_id']}': '${data['status']}'};
      }
    });

    // Re-attach listeners other services registered via on(), so they survive logout/login and new sockets
    _externalListeners.forEach((event, callbacks) {
      for (final cb in callbacks) {
        _socket!.on(event, cb);
      }
    });
  }

  /// User actions that must not silently wait for a reconnect: throws when offline so the UI can say so.
  void _emitOrThrow(String event, Map<String, dynamic> data) {
    if (!_isConnected || _socket == null) throw Exception('Socket not connected');
    _socket!.emit(event, data);
  }

  /// Join a chat session room
  Future<void> joinChatSession(String chatSessionId) async {
    _emitOrThrow('join_chat_session', {'sessionId': chatSessionId});
    _currentChatSessionId = chatSessionId;
  }

  /// Leave current chat session room
  Future<void> leaveChatSession() async {
    if (_currentChatSessionId == null) return;
    emit('leave_chat_session', {'sessionId': _currentChatSessionId});
    _currentChatSessionId = null;
  }

  /// Send a text (or, with [imageUrl], an image) message
  Future<void> sendMessage(String chatSessionId, String content, {String messageType = 'text', String? imageUrl}) async {
    _emitOrThrow('send_message', {
      'sessionId': chatSessionId,
      'content': content,
      'messageType': messageType,
      'imageUrl': ?imageUrl,
    });
  }

  /// Send typing indicator (best effort)
  Future<void> sendTyping(String chatSessionId, bool isTyping) async {
    if (_isConnected) emit(isTyping ? 'typing_start' : 'typing_stop', {'sessionId': chatSessionId});
  }

  /// End a chat session
  Future<void> endChatSession(String chatSessionId) async {
    _emitOrThrow('end_chat_session', {'chatSessionId': chatSessionId, 'userId': _currentUser!.id});
  }

  /// Initiate a chat session with an astrologer
  Future<void> initiateChatSession(String astrologerId) async {
    _emitOrThrow('initiate_chat', {'astrologerId': astrologerId});
  }

  /// Initiate a call session with an astrologer
  Future<void> initiateCallSession({
    required String sessionId,
    required String astrologerId,
    required String callType,
  }) async {
    _emitOrThrow('initiate_call', {
      'session_id': sessionId,
      'astrologer_id': astrologerId,
      'caller_id': _currentUser!.id,
      'caller_name': _currentUser!.name,
      'caller_type': 'customer',
      'call_type': callType,
    });
  }

  /// Reject an incoming call. Buffered while reconnecting, so the caller still learns of it.
  Future<void> rejectCallSession(String sessionId, {String reason = 'busy'}) async {
    emit('reject_call', {'session_id': sessionId, 'reason': reason});
  }

  /// Disconnect socket
  Future<void> disconnect() async {
    await leaveChatSession();
    
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    
    _isConnected = false;
    _isConnecting = false;
    _currentChatSessionId = null;
    _currentUser = null;
    
    notifyListeners();
  }

  /// Cleanup resources
  @override
  void dispose() {
    disconnect();
    _messageStreamController.close();
    _connectionStreamController.close();
    _typingStreamController.close();
    _incomingCallStreamController.close();
    _incomingChatStreamController.close();
    _chatAcceptedStreamController.close();
    _chatRejectedStreamController.close();
    _chatEndedStreamController.close();
    // Call stream controllers
    _callAnsweredStreamController.close();
    _callRejectedStreamController.close();
    _callEndedStreamController.close();
    super.dispose();
  }

  /// Emit socket event (for use by other services)
  /// While reconnecting, socket.io buffers the event and sends it on connect; dropping it here lost
  /// answer_call / end_call / accept_chat whenever the connection blinked (e.g. answering from CallKit).
  void emit(String event, dynamic data) => _socket?.emit(event, data);

  final Map<String, List<Function(dynamic)>> _externalListeners = {};

  /// Listen to socket event (for use by other services). Survives reconnects and new sockets.
  void on(String event, Function(dynamic) callback) {
    _externalListeners.putIfAbsent(event, () => []).add(callback);
    _socket?.on(event, callback);
  }

  /// Remove a listener registered via on() (all of them for [event] if no callback given).
  /// Only those: SocketService's own handlers for the same event stay.
  void off(String event, [Function(dynamic)? callback]) {
    final removed = callback == null ? (_externalListeners.remove(event) ?? []) : [callback];
    if (callback != null) _externalListeners[event]?.remove(callback);
    for (final cb in removed) {
      _socket?.off(event, cb);
    }
  }
}