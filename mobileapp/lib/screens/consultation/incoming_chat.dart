import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../models/chat.dart';
import '../../models/astrologer.dart';
import '../../models/user.dart';
import '../../models/enums.dart';
import '../../services/socket/socket_service.dart';
import '../../services/audio/ringtone_service.dart';
import '../../services/service_locator.dart';
import 'chat.dart';

class IncomingChatScreen extends StatefulWidget {
  final Map<String, dynamic> chatData;

  const IncomingChatScreen({
    super.key,
    required this.chatData,
  });

  @override
  State<IncomingChatScreen> createState() => _IncomingChatScreenState();
}

class _IncomingChatScreenState extends State<IncomingChatScreen> {
  late final SocketService _socketService;
  late final RingtoneService _ringtoneService;

  bool _isAccepting = false;
  bool _isRejecting = false;

  // Display-only countdown matching the 60 s auto-reject below
  int _secondsLeft = 60;
  Timer? _countdown;

  @override
  void initState() {
    super.initState();
    _socketService = getIt<SocketService>();
    _ringtoneService = getIt<RingtoneService>();

    // Debug the chatData we received
    debugPrint('💬 IncomingChatScreen chatData: ${widget.chatData}');

    // Provide haptic feedback
    HapticFeedback.heavyImpact();

    // Start ringtone
    _ringtoneService.startRingtone();

    _countdown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _secondsLeft <= 0) return t.cancel();
      setState(() => _secondsLeft--);
    });

    // Setup chat timeout (auto-reject after 60 seconds)
    Future.delayed(const Duration(seconds: 60), () {
      if (mounted && !_isAccepting && !_isRejecting) {
        _rejectChat();
      }
    });
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _ringtoneService.stopRingtone();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatRate = widget.chatData['chatRate'] ?? 0;
    final name = widget.chatData['userName']?.toString() ?? 'Customer';
    final question = (widget.chatData['question'] ?? widget.chatData['message'])?.toString();
    final busy = _isAccepting || _isRejecting;
    final mm = (_secondsLeft ~/ 60).toString();
    final ss = (_secondsLeft % 60).toString().padLeft(2, '0');

    return Scaffold(
      backgroundColor: B.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AmBadge('New chat request · $mm:$ss', tone: AmTone.warn),
                  const SizedBox(height: 14),
                  _buildAvatar(name),
                  const SizedBox(height: 10),
                  Text(name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: B.ink)),
                  const SizedBox(height: 2),
                  const Text('wants to start a chat', style: TextStyle(fontSize: 13, color: B.mute)),
                  if (question != null && question.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    AmNote('"$question"', icon: Icons.chat_bubble_outline, tone: AmTone.neutral),
                  ],
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: AmButton('Decline', kind: AmButtonKind.outline, loading: _isRejecting, onPressed: busy ? null : _rejectChat),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AmButton('Accept · ₹$chatRate/min', loading: _isAccepting, onPressed: busy ? null : _acceptChat),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(String name) {
    final avatar = widget.chatData['userAvatar'];
    return SizedBox(
      width: 72,
      height: 72,
      child: ClipOval(
        child: avatar != null
            ? Image.network(
                avatar,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => _buildDefaultAvatar(name),
              )
            : _buildDefaultAvatar(name),
      ),
    );
  }

  Widget _buildDefaultAvatar(String name) {
    final initials = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join().toUpperCase();
    return Container(
      color: B.yellow100,
      alignment: Alignment.center,
      child: Text(initials.isEmpty ? '?' : initials, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: B.warnInk)),
    );
  }

  void _rejectChat() async {
    if (_isRejecting || _isAccepting) return;

    setState(() {
      _isRejecting = true;
    });

    try {
      // Stop ringtone
      _ringtoneService.stopRingtone();

      // Provide haptic feedback
      HapticFeedback.mediumImpact();

      // Send reject chat event
      _socketService.emit('reject_chat', {
        'sessionId': widget.chatData['sessionId'],
        'reason': 'busy',
      });

      // Close the screen
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      debugPrint('Failed to reject chat: $e');
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  void _acceptChat() async {
    if (_isAccepting || _isRejecting) return;

    setState(() {
      _isAccepting = true;
    });

    try {
      // Stop ringtone
      _ringtoneService.stopRingtone();

      // Provide haptic feedback
      HapticFeedback.mediumImpact();

      final sessionId = widget.chatData['sessionId']?.toString() ?? '';
      debugPrint('💬 Accepting chat session: $sessionId');

      // Send accept chat event via socket
      _socketService.emit('accept_chat', {
        'sessionId': sessionId,
      });

      // Create ChatSession from chatData we already have
      final session = _createSessionFromChatData();

      // Navigate to chat screen with the session
      if (mounted) {
        if (ChatScreen.claim(session.id)) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (context) => ChatScreen(chatSession: session),
            ),
          );
        } else {
          Navigator.of(context).pop(); // chat already open: never stack a second one
        }
      }
    } catch (e) {
      debugPrint('❌ Failed to accept chat: $e');
      setState(() {
        _isAccepting = false;
      });

      if (mounted) {
        showAmToast(context, 'Could not accept the chat. Please try again.', tone: AmTone.danger);
      }
    }
  }

  /// Create a ChatSession from the chatData received in notification
  ChatSession _createSessionFromChatData() {
    final data = widget.chatData;
    final sessionId = data['sessionId']?.toString() ?? '';
    final chatRate = (data['chatRate'] as num?)?.toDouble() ?? 0.0;
    final now = DateTime.now();

    // Create User from chatData (the customer who initiated the chat)
    final user = User(
      id: data['userId']?.toString() ?? '',
      name: data['userName']?.toString() ?? 'Customer',
      email: null,
      phone: null,
      role: UserRole.customer,
      accountStatus: AccountStatus.active,
      verificationStatus: VerificationStatus.verified,
      authType: AuthType.email,
      createdAt: now,
      updatedAt: now,
    );

    // Create Astrologer from chatData (the current user - astrologer)
    final astrologer = Astrologer(
      id: data['astrologerId']?.toString() ?? '',
      fullName: data['astrologerName']?.toString() ?? 'Astrologer',
      emailAddress: '',
      phoneNumber: '',
      chatRate: chatRate,
      callRate: chatRate,
      videoRate: chatRate,
      isOnline: true,
      isAvailable: true,
      experienceYears: 0,
      rating: 0.0,
      totalReviews: 0,
      totalConsultations: 0,
      languages: const [],
      skills: const [],
      qualifications: const [],
      accountStatus: 'active',
      verificationStatus: VerificationStatus.verified,
      createdAt: now,
      updatedAt: now,
    );

    return ChatSession(
      id: sessionId,
      user: user,
      astrologer: astrologer,
      status: ChatStatus.active,
      ratePerMinute: chatRate,
      startTime: now,
      durationMinutes: 0,
      totalAmount: 0.0,
      unreadCount: 0,
      messages: const [],
      createdAt: now,
      updatedAt: now,
    );
  }
}
