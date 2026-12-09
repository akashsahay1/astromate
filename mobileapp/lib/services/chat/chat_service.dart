import 'package:flutter/foundation.dart';
import '../../models/chat.dart';
import '../api/chat_api_service.dart';
import '../auth/auth_service.dart';
import '../socket/socket_service.dart';
import '../service_locator.dart';

class ChatService extends ChangeNotifier {
  static ChatService? _instance;
  static ChatService get instance => _instance ??= ChatService._();

  ChatService._();

  final ChatApiService _chatApiService = getIt<ChatApiService>();
  final SocketService _socketService = SocketService.instance;

  // Current chat sessions and messages
  List<ChatSession> _chatSessions = [];
  final Map<String, List<ChatMessage>> _messagesBySession = {};

  // Getters
  List<ChatSession> get chatSessions => List.unmodifiable(_chatSessions);

  List<ChatMessage> getMessagesForSession(String sessionId) {
    return _messagesBySession[sessionId] ?? [];
  }

  String? get _userId => getIt<AuthService>().currentUser?.id;
  String get _userType => getIt<AuthService>().currentUser?.role.name ?? 'customer';

  /// Connect and start listening. Sessions are loaded by [loadChatSessions] (the caller does that next).
  Future<void> initialize() async {
    await _socketService.ensureConnected(maxRetries: 3);
    _setupSocketListeners();
  }

  /// Setup socket event listeners
  bool _listening = false;
  void _setupSocketListeners() {
    // initialize() runs more than once (e.g. every chat navigation from home); stacking these
    // subscriptions is what showed each message 2, 3, 4... times
    if (_listening) return;
    _listening = true;

    // The server doesn't replay messages sent while we were disconnected: fetch the open chat again
    _socketService.connectionStream.listen((connected) {
      final sid = _socketService.currentChatSessionId;
      if (connected && sid != null) loadMessagesForSession(sid);
    });

    _socketService.messageStream.listen(_handleNewMessage);
  }

  /// Handle new incoming message
  void _handleNewMessage(ChatMessage message) {
    final list = _messagesBySession.putIfAbsent(message.chatSessionId, () => []);
    // same message can arrive via socket while the history fetch is in flight
    if (list.any((m) => m.id == message.id)) return;
    list.add(message);
    // Always refresh: an open chat may not be in the loaded session list (expert opened it from the accept screen)
    notifyListeners();
  }

  /// Load chat sessions from API
  Future<void> loadChatSessions() async {
    final userId = _userId;
    _chatSessions = [];
    if (userId != null) {
      final result = await _chatApiService.getChatSessions(userId: userId, userType: _userType);
      if (result['success']) {
        _chatSessions = result['chat_sessions'];
      } else {
        debugPrint('Failed to load chat sessions: ${result['error']}');
      }
    }
    notifyListeners();
  }

  /// Start a new chat session with an astrologer
  /// This initiates a chat request that the astrologer must accept
  Future<ChatSession> startChatSession(String astrologerId) async {
    if (!_socketService.isConnected) await _socketService.ensureConnected(maxRetries: 3);

    final userId = _userId;
    if (userId == null) throw Exception('User not logged in');

    // First, create the session via API (validates wallet balance, astrologer availability, etc.)
    final result = await _chatApiService.createChatSession(userId: userId, astrologerId: astrologerId);
    if (!result['success']) throw Exception(result['error'] ?? 'Failed to create chat session');

    final session = result['session'] as ChatSession;
    _chatSessions.insert(0, session);
    // Emit initiate_chat via socket to notify astrologer (like calls do)
    await _socketService.initiateChatSession(astrologerId);
    notifyListeners();
    return session;
  }

  /// Send a message in the current chat session
  Future<void> sendMessage(String sessionId, String content) async {
    if (content.trim().isEmpty) return;
    await _socketService.sendMessage(sessionId, content);
  }

  /// Send an image message in the current chat session
  Future<void> sendImageMessage(String sessionId, String imageUrl) =>
      _socketService.sendMessage(sessionId, '', messageType: 'image', imageUrl: imageUrl);

  /// Join a chat session (join socket room and load its messages)
  Future<void> joinChatSession(String sessionId, {ChatSession? session}) async {
    // Every way into a chat (accept screen, home, notification) must hear new messages, not
    // only the paths that ran initialize(); this is a no-op once listening.
    _setupSocketListeners();

    if (session != null && !_chatSessions.any((s) => s.id == sessionId)) {
      _chatSessions.insert(0, session);
    }

    await _socketService.joinChatSession(sessionId);

    // Always reload: messages sent while this chat was closed aren't in the cached list
    await loadMessagesForSession(sessionId);
  }

  /// Leave the current chat session
  Future<void> leaveChatSession() => _socketService.leaveChatSession();

  /// End a chat session
  Future<void> endChatSession(String sessionId) async {
    await _socketService.endChatSession(sessionId);
    if (_socketService.currentChatSessionId == sessionId) await leaveChatSession();
  }

  /// Load messages for a specific session
  Future<void> loadMessagesForSession(String sessionId) async {
    final result = await _chatApiService.getMessages(sessionId: sessionId, userId: _userId, userType: _userType);
    if (result['success']) {
      // keep any live socket messages that arrived while history was loading
      final history = List<ChatMessage>.from(result['messages']);
      final ids = history.map((m) => m.id).toSet();
      final live = (_messagesBySession[sessionId] ?? []).where((m) => !ids.contains(m.id));
      _messagesBySession[sessionId] = [...history, ...live];
    } else {
      debugPrint('Failed to load messages: ${result['error']}');
      _messagesBySession.putIfAbsent(sessionId, () => []); // keep what's shown
    }
    notifyListeners();
  }

  /// Send typing indicator
  Future<void> sendTyping(String sessionId, bool isTyping) => _socketService.sendTyping(sessionId, isTyping);
}
