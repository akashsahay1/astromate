import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../common/constants/dimensions.dart';
import '../../common/utils/error_handler.dart';
import '../../models/chat.dart';
import '../../models/call.dart';
import '../../models/enums.dart';
import '../../services/chat/chat_service.dart';
import '../../services/socket/socket_service.dart';
import '../../services/billing/billing_service.dart';
import '../../services/wallet/wallet_service.dart';
import '../../services/call/call_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/chat_api_service.dart';
import '../../services/service_locator.dart';
import '../../config/config.dart';
import 'active_call.dart';

class ChatScreen extends StatefulWidget {
  final ChatSession chatSession;

  const ChatScreen({
    super.key,
    required this.chatSession,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final ChatService _chatService = ChatService.instance;
  final SocketService _socketService = SocketService.instance;
  final BillingService _billingService = BillingService.instance;
  final WalletService _walletService = WalletService.instance;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _messageFocusNode = FocusNode();

  late AnimationController _typingAnimationController;
  bool _isTyping = false;
  bool _otherUserTyping = false;
  List<ChatMessage> _messages = [];
  StreamSubscription<Map<String, dynamic>>? _chatEndedSubscription;
  StreamSubscription<Map<String, dynamic>>? _typingSubscription;

  // Astrologer timer state
  bool _isAstrologer = false;
  Timer? _astrologerTimer;
  Duration _elapsedTime = Duration.zero;
  DateTime? _sessionStartTime;

  // Current user ID for message alignment
  String? _currentUserId;

  // Attachment state
  final ImagePicker _imagePicker = ImagePicker();
  bool _isUploadingAttachment = false;
  
  @override
  void initState() {
    super.initState();
    _typingAnimationController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat();

    // Detect if current user is astrologer
    _detectUserType();

    _initializeChat();
    _setupListeners();
    _setupBillingListeners();
  }

  void _detectUserType() {
    try {
      final authService = getIt<AuthService>();
      // Use role from auth service - more reliable than ID comparison
      _isAstrologer = authService.currentUser?.role == UserRole.astrologer;
      // Store current user ID for message alignment
      _currentUserId = authService.currentUser?.id;
      debugPrint('💬 Chat screen - isAstrologer: $_isAstrologer (role: ${authService.currentUser?.role}, userId: $_currentUserId)');
    } catch (e) {
      debugPrint('❌ Error detecting user type: $e');
      _isAstrologer = false;
    }
  }

  /// Constructs full image URL from relative path
  /// Works on Android, iOS, local testing, and production
  String _getFullImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return '';

    // If already a full URL, return as is
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }

    // Construct full URL using server base URL
    final baseUrl = Config.socketUrlSync;
    // Ensure no double slashes
    if (imageUrl.startsWith('/')) {
      return '$baseUrl$imageUrl';
    }
    return '$baseUrl/$imageUrl';
  }

  @override
  void dispose() {
    _typingSubscription?.cancel();
    _chatEndedSubscription?.cancel();
    // Leaving the screen any way other than "End chat" (back gesture, app nav) must not keep billing
    if (!_isAstrologer && _billingService.isSessionActive) {
      _billingService.stopBilling();
      _chatService.endChatSession(widget.chatSession.id).catchError((_) {});
    }
    _astrologerTimer?.cancel();
    _typingAnimationController.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    _messageFocusNode.dispose();
    _chatService.leaveChatSession();
    _billingService.removeListener(_onBillingStateChanged);
    super.dispose();
  }

  Future<void> _initializeChat() async {
    try {
      // Join the chat session (pass the session in case it's not in local list)
      await _chatService.joinChatSession(widget.chatSession.id, session: widget.chatSession);
      
      // Load messages
      _messages = _chatService.getMessagesForSession(widget.chatSession.id);
      setState(() {});
      
      // Start billing for chat session
      await _startChatBilling();
      
      // Scroll to bottom
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToBottom();
      });
      
    } catch (e) {
      if (mounted) {
        showAmToast(context, 'Failed to join chat: $e', tone: AmTone.danger);
      }
    }
  }

  void _setupListeners() {
    // Listen to chat service updates (single source of truth for messages)
    _chatService.addListener(_onChatServiceUpdate);

    // Listen to typing indicators
    _typingSubscription = _socketService.typingStream.listen((data) {
      if (data['chatSessionId'] == widget.chatSession.id && mounted) {
        // Check if the typing user is different from current user
        final typingUserId = data['userId']?.toString();
        final currentUserId = _isAstrologer ? widget.chatSession.astrologer.id : widget.chatSession.user.id;
        if (typingUserId != currentUserId) {
          setState(() {
            _otherUserTyping = data['isTyping'] ?? false;
          });
        }
      }
    });

    // Listen for chat ended event (when astrologer or other party ends the chat)
    _chatEndedSubscription = _socketService.chatEndedStream.listen((data) {
      final sessionId = data['sessionId']?.toString();
      if (sessionId == widget.chatSession.id && mounted) {
        _handleChatEndedByOther(data);
      }
    });
  }

  void _handleChatEndedByOther(Map<String, dynamic> data) {
    debugPrint('🔚 Chat ended by other party: $data');

    // Stop billing
    _billingService.stopBilling();

    // Show dialog with session summary
    final durationMinutes = data['durationMinutes'] ?? 0;
    final totalAmount = data['totalAmount'] ?? 0;

    if (mounted) {
      showAmDialog(
        context,
        dismissible: false,
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Chat ended',
        message: 'This chat session has ended.',
        body: AmGroup(children: [
          AmRow(title: 'Duration', value: '$durationMinutes min'),
          AmRow(title: 'Total', value: '₹$totalAmount'),
        ]),
      ).then((ok) {
        // Go back from chat screen
        if (ok == true && mounted) Navigator.pop(context);
      });
    }
  }

  void _onChatServiceUpdate() {
    if (mounted) {
      final updatedMessages = _chatService.getMessagesForSession(widget.chatSession.id);
      if (updatedMessages.length != _messages.length) {
        setState(() {
          _messages = updatedMessages;
        });
        _scrollToBottom();
      }
    }
  }

  void _setupBillingListeners() {
    // Listen to billing service state changes
    _billingService.addListener(_onBillingStateChanged);
    
    // Set up billing callbacks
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
        debugPrint('💰 Chat billing completed: ${summary.formattedAmount} for ${summary.formattedDuration}');
      }
    });
  }

  void _onBillingStateChanged() {
    if (mounted) {
      setState(() {
        // Trigger rebuild to update billing UI
      });
    }
  }

  Future<void> _startChatBilling() async {
    try {
      if (_isAstrologer) {
        // For astrologers, just start a local timer
        _startAstrologerTimer();
      } else {
        // For customers, use billing service
        final success = await _billingService.startChatBilling(
          sessionId: widget.chatSession.id,
          astrologer: widget.chatSession.astrologer,
          userId: widget.chatSession.user.id,
        );

        if (!success) {
          _handleInsufficientBalance();
        }
      }
    } catch (e) {
      debugPrint('❌ Failed to start chat billing: $e');
    }
  }

  void _startAstrologerTimer() {
    _sessionStartTime = DateTime.now();
    _astrologerTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _elapsedTime = DateTime.now().difference(_sessionStartTime!);
        });
      }
    });
    debugPrint('⏱️ Astrologer timer started');
  }

  String _formatElapsedTime() {
    final minutes = _elapsedTime.inMinutes;
    final seconds = _elapsedTime.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  double _calculateEarnings() {
    final minutes = _elapsedTime.inMinutes + (_elapsedTime.inSeconds % 60 > 0 ? 1 : 0);
    return minutes * widget.chatSession.ratePerMinute;
  }

  void _showLowBalanceWarning(int remainingMinutes) {
    if (mounted) {
      showAmToast(context, 'Low balance: $remainingMinutes minutes left', tone: AmTone.warn, duration: const Duration(seconds: 5));
    }
  }

  void _handleInsufficientBalance() {
    if (mounted) {
      showAmToast(context, 'Balance too low. The chat will end shortly.', tone: AmTone.danger, duration: const Duration(seconds: 3));
      
      // End chat after a short delay
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Show billing info for customers (when billing active) or astrologers (when timer running)
    final showBillingInfo = _isAstrologer ? _astrologerTimer != null : _billingService.isSessionActive;

    return Scaffold(
      backgroundColor: B.bg,
      appBar: _buildAppBar(showBillingInfo),
      body: Column(
        children: [
          if (showBillingInfo) _buildBillingInfo(),
          Expanded(child: _buildMessageList()),
          if (_otherUserTyping) _buildTypingIndicator(),
          _buildMessageInput(),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(bool showBilling) {
    // Show the other person's info (astrologer for customer, customer for astrologer)
    final otherPersonName = _isAstrologer
        ? widget.chatSession.user.name
        : widget.chatSession.astrologer.displayName;
    final otherPersonImage = _isAstrologer
        ? widget.chatSession.user.profilePicture
        : widget.chatSession.astrologer.profileImage;
    final isOtherPersonOnline = _isAstrologer
        ? true // Customers are considered online if they're in chat
        : widget.chatSession.astrologer.isOnline;
    final status = _otherUserTyping ? 'typing…' : (isOtherPersonOnline ? 'Online' : 'Offline');
    final statusColor = _otherUserTyping || isOtherPersonOnline ? B.success : B.mute;
    // Running time and cost stay visible in the header
    final badge = _isAstrologer
        ? '${_formatElapsedTime()} · ₹${_calculateEarnings().toStringAsFixed(0)}'
        : '${_billingService.getFormattedElapsedTime()} · ${_billingService.getFormattedTotalBilled()}';

    return AppBar(
      backgroundColor: B.surface,
      surfaceTintColor: B.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      shape: const Border(bottom: BorderSide(color: B.line)),
      leading: IconButton(tooltip: 'Back',
        icon: const Icon(Icons.arrow_back, color: B.ink),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Row(
        children: [
          _buildChatPartnerAvatar(otherPersonName, otherPersonImage),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(otherPersonName, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink)),
                Text(status, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: statusColor)),
              ],
            ),
          ),
          if (showBilling) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: B.yellow100, borderRadius: BorderRadius.circular(99)),
              child: Text(badge,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: B.warnInk, fontFeatures: [FontFeature.tabularFigures()])),
            ),
          ],
        ],
      ),
      actions: [
        IconButton(tooltip: 'Call',
          icon: const Icon(Icons.call_outlined, color: B.ink, size: 22),
          onPressed: _startCall,
        ),
        IconButton(tooltip: 'More options',
          icon: const Icon(Icons.more_vert, color: B.ink),
          onPressed: _showMoreOptions,
        ),
      ],
    );
  }

  Widget _buildChatPartnerAvatar(String name, String? imageUrl) {
    final fullImageUrl = _getFullImageUrl(imageUrl);
    final hasImage = fullImageUrl.isNotEmpty;

    return SizedBox(
      width: 38,
      height: 38,
      child: ClipOval(
        child: hasImage
            ? Image.network(
                fullImageUrl,
                width: 38,
                height: 38,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return _buildFallbackAvatar(name);
                },
              )
            : _buildFallbackAvatar(name),
      ),
    );
  }

  Widget _buildFallbackAvatar(String name) {
    final initials = name.isNotEmpty
        ? name.split(' ').map((n) => n.isNotEmpty ? n[0] : '').take(2).join().toUpperCase()
        : 'U';

    return Container(
      width: 38,
      height: 38,
      decoration: const BoxDecoration(color: B.yellow100, shape: BoxShape.circle),
      child: Center(
        child: Text(initials, style: const TextStyle(fontSize: 13, color: B.warnInk, fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _buildMessageList() {
    if (_messages.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(Dimensions.paddingMd),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final message = _messages[index];
        // Check if message is from current user by comparing senderId
        // This works correctly for both customers and astrologers
        final isMyMessage = _currentUserId != null && message.senderId == _currentUserId;
        final showDateSeparator = _shouldShowDateSeparator(index);

        return Column(
          children: [
            if (showDateSeparator) _buildDateSeparator(message.timestamp),
            _buildMessageBubble(message, isMyMessage),
          ],
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: AmEmpty(
        icon: Icons.chat_bubble_outline,
        title: 'Start the conversation',
        text: 'Send a message to ${widget.chatSession.astrologer.displayName}',
      ),
    );
  }

  Widget _buildDateSeparator(DateTime date) {
    final now = DateTime.now();
    final isToday = date.day == now.day && 
        date.month == now.month && 
        date.year == now.year;
    final isYesterday = date.day == now.day - 1 && 
        date.month == now.month && 
        date.year == now.year;
    
    String dateText;
    if (isToday) {
      dateText = 'Today';
    } else if (isYesterday) {
      dateText = 'Yesterday';
    } else {
      dateText = '${date.day}/${date.month}/${date.year}';
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: Dimensions.spacingLg),
      child: Row(
        children: [
          Expanded(child: Divider(color: B.line)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: B.fill,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              dateText,
              style: TextStyle(fontSize: 12, color: B.mute, fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(child: Divider(color: B.line)),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage message, bool isFromUser) {
    final meta = isFromUser ? Colors.white.withValues(alpha: 0.75) : B.mute;
    return Align(
      alignment: isFromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: BoxDecoration(
          color: isFromUser ? B.red : B.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isFromUser ? 16 : 5),
            bottomRight: Radius.circular(isFromUser ? 5 : 16),
          ),
          boxShadow: isFromUser ? null : B.sh1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: message.type == MessageType.system
                  ? _buildSystemMessage(message)
                  : message.type == MessageType.image && message.hasImage
                      ? _buildImageMessage(message, isFromUser)
                      : _buildTextMessage(message, isFromUser),
            ),
            const SizedBox(height: 2),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(message.formattedTime, style: TextStyle(fontSize: 10, color: meta)),
              if (isFromUser) ...[const SizedBox(width: 4), _buildMessageStatus(message)],
            ]),
          ],
        ),
      ),
    );
  }

  Widget _buildTextMessage(ChatMessage message, bool isFromUser) {
    return Text(
      message.content,
      style: TextStyle(fontSize: 14, color: isFromUser ? Colors.white : B.ink, height: 1.4),
    );
  }

  Widget _buildImageMessage(ChatMessage message, bool isFromUser) {
    final fullImageUrl = _getFullImageUrl(message.imageUrl);
    return GestureDetector(
      onTap: () => _showFullScreenImage(fullImageUrl),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 200,
            maxHeight: 200,
          ),
          child: Image.network(
            fullImageUrl,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Container(
                width: 150,
                height: 150,
                color: B.fill,
                child: Center(
                  child: CircularProgressIndicator(
                    value: loadingProgress.expectedTotalBytes != null
                        ? loadingProgress.cumulativeBytesLoaded /
                            loadingProgress.expectedTotalBytes!
                        : null,
                    strokeWidth: 2,
                  ),
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return Container(
                width: 150,
                height: 100,
                decoration: BoxDecoration(
                  color: B.fill,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.broken_image,
                      color: B.faint,
                      size: 32,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Image not available',
                      style: TextStyle(fontSize: 12, color: B.faint),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _showFullScreenImage(String imageUrl) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(tooltip: 'Close', 
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: Center(
            child: InteractiveViewer(
              panEnabled: true,
              minScale: 0.5,
              maxScale: 4,
              child: Image.network(
                imageUrl,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.broken_image, color: Colors.white, size: 48),
                        SizedBox(height: 8),
                        Text(
                          'Failed to load image',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSystemMessage(ChatMessage message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: B.mute.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        message.content,
        style: TextStyle(fontSize: 12, color: B.mute, fontStyle: FontStyle.italic),
      ),
    );
  }

  Widget _buildMessageStatus(ChatMessage message) {
    return Icon(
      message.isRead ? Icons.done_all : Icons.done,
      size: 14,
      color: Colors.white.withValues(alpha: message.isRead ? 1 : 0.75),
    );
  }

  Widget _buildTypingIndicator() {
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: B.surface,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomRight: Radius.circular(16),
            bottomLeft: Radius.circular(5),
          ),
          boxShadow: B.sh1,
        ),
        child: _buildTypingDots(),
      ),
    );
  }

  Widget _buildTypingDots() {
    return AnimatedBuilder(
      animation: _typingAnimationController,
      builder: (context, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final delay = index * 0.2;
            final opacity = ((_typingAnimationController.value + delay) % 1.0 * 2 - 1).abs();
            
            return Container(
              margin: EdgeInsets.only(right: index < 2 ? 4 : 0),
              child: Opacity(
                opacity: 0.3 + opacity * 0.7,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: B.mute,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }

  Widget _buildMessageInput() {
    OutlineInputBorder border(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: BorderSide(color: c, width: w));
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: const BoxDecoration(
        color: B.surface,
        border: Border(top: BorderSide(color: B.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // Attachment button
            IconButton(tooltip: 'Attach file',
              onPressed: _isUploadingAttachment ? null : _showAttachmentOptions,
              icon: _isUploadingAttachment
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: B.red),
                    )
                  : const Icon(Icons.attach_file, color: B.mute, size: 22),
            ),
            Expanded(
              child: TextField(
                controller: _messageController,
                focusNode: _messageFocusNode,
                cursorColor: B.red,
                style: const TextStyle(fontSize: 14.5, color: B.ink),
                decoration: InputDecoration(
                  hintText: 'Type a message',
                  hintStyle: const TextStyle(color: B.faint),
                  isDense: true,
                  border: border(B.line),
                  enabledBorder: border(B.line),
                  focusedBorder: border(B.ink, 1.5),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  filled: true,
                  fillColor: B.surface,
                ),
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                onChanged: _onMessageChanged,
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: B.red,
              shape: const CircleBorder(),
              child: IconButton(tooltip: 'Send',
                onPressed: _sendMessage,
                icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAttachmentOptions() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(Dimensions.paddingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: B.red.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.camera_alt, color: B.red),
              ),
              title: const Text('Camera'),
              subtitle: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: B.success.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.photo_library, color: B.success),
              ),
              title: const Text('Gallery'),
              subtitle: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 80,
      );

      if (image != null) {
        await _uploadAndSendImage(File(image.path));
      }
    } catch (e) {
      debugPrint('❌ Error picking image: $e');
      if (mounted) {
        showAmToast(context, 'Failed to pick image: $e', tone: AmTone.danger);
      }
    }
  }

  Future<void> _uploadAndSendImage(File imageFile) async {
    setState(() => _isUploadingAttachment = true);

    try {
      debugPrint('📎 Uploading image: ${imageFile.path}');

      // Upload image via API
      final chatApiService = getIt<ChatApiService>();
      final result = await chatApiService.uploadAttachment(
        file: imageFile,
        sessionId: widget.chatSession.id,
      );

      if (result['success']) {
        final imageUrl = result['image_url'] as String;
        debugPrint('✅ Image uploaded: $imageUrl');

        // Send the image message via socket to notify other party
        await _chatService.sendImageMessage(widget.chatSession.id, imageUrl);

        if (mounted) {
          showAmToast(context, 'Image sent', tone: AmTone.success, duration: const Duration(seconds: 2));
        }
      } else {
        throw Exception(result['error'] ?? 'Failed to upload image');
      }
    } catch (e) {
      debugPrint('❌ Error uploading image: $e');
      if (mounted) {
        showAmToast(context, 'Failed to upload image: $e', tone: AmTone.danger);
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingAttachment = false);
      }
    }
  }

  bool _shouldShowDateSeparator(int index) {
    if (index == 0) return true;
    
    final currentMessage = _messages[index];
    final previousMessage = _messages[index - 1];
    
    final currentDate = currentMessage.timestamp;
    final previousDate = previousMessage.timestamp;
    
    return currentDate.day != previousDate.day ||
           currentDate.month != previousDate.month ||
           currentDate.year != previousDate.year;
  }

  void _onMessageChanged(String text) {
    final isCurrentlyTyping = text.isNotEmpty;
    if (isCurrentlyTyping != _isTyping) {
      _isTyping = isCurrentlyTyping;
      _chatService.sendTyping(widget.chatSession.id, _isTyping);
    }
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    _chatService.sendMessage(widget.chatSession.id, text);
    _messageController.clear();
    _isTyping = false;
    _chatService.sendTyping(widget.chatSession.id, false);
    
    _scrollToBottom();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _startCall() async {
    var loading = false;
    try {
      // Show loading indicator
      if (mounted) {
        showAmLoading(context, 'Starting call…');
        loading = true;
      }

      // Create a NEW call session via CallService instead of reusing chat session ID
      final callService = CallService.instance;
      final callSession = await callService.startCallSession(
        widget.chatSession.astrologer.id,
        CallType.voice,
      );

      // Dismiss loading indicator
      if (mounted && loading) {
        hideAmLoading(context);
        loading = false;
      }

      // Prepare call data with the NEW call session ID
      final callData = {
        'session_id': callSession.id, // Use the NEW call session ID
        'receiver_id': widget.chatSession.astrologer.id, // WebRTC target — the call never connected without it
        'receiver_name': widget.chatSession.astrologer.displayName,
        'astrologer_id': widget.chatSession.astrologer.id,
        'astrologer_name': widget.chatSession.astrologer.displayName,
        'astrologer_image': widget.chatSession.astrologer.profileImage,
        'customer_id': widget.chatSession.user.id,
        'customer_name': widget.chatSession.user.name,
        'call_type': 'voice',
        'rate_per_minute': callSession.ratePerMinute,
        'created_at': callSession.createdAt.toIso8601String(),
      };

      // Navigate to the active call screen
      if (mounted) {
        final result = await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => ActiveCallScreen(
              callData: callData,
              isIncoming: false,
            ),
          ),
        );

        // Handle call completion if needed
        if (result != null) {
          debugPrint('Call completed with result: $result');
        }
      }
    } catch (e) {
      // Dismiss loading indicator if still showing
      if (mounted && loading) {
        hideAmLoading(context);
        loading = false;
      }

      debugPrint('Error starting voice call: $e');
      if (mounted) {
        final appError = ErrorHandler.handleError(e, context: 'call');
        ErrorHandler.logError(appError);
        ErrorHandler.showError(context, appError);
      }
    }
  }

  void _showMoreOptions() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(Dimensions.paddingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.call_end, color: B.red),
              title: const Text('End Chat'),
              onTap: () {
                Navigator.pop(context);
                _endChat();
              },
            ),
            ListTile(
              leading: const Icon(Icons.report, color: B.warnInk),
              title: const Text('Report Issue'),
              onTap: () {
                Navigator.pop(context);
                _reportIssue();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBillingInfo() {
    // Time + cost live in the header badge; this line carries the rate and balance / partner.
    final rate = '₹${widget.chatSession.ratePerMinute.toInt()}/min';
    final text = _isAstrologer
        ? 'Chat with ${widget.chatSession.user.name} · $rate'
        : 'Chat started · $rate · Balance ${_walletService.formattedBalance}';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11.5,
          color: !_isAstrologer && _billingService.isLowBalance ? B.red : B.mute,
          fontWeight: !_isAstrologer && _billingService.isLowBalance ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
  }

  void _endChat() async {
    final ok = await amConfirm(context, title: 'End chat?', message: 'This will end the chat session.', confirm: 'End chat', destructive: true);
    if (!ok) return;

    // Show loading indicator
    if (mounted) {
      showAmToast(context, 'Ending chat…', duration: const Duration(seconds: 1));
    }

    try {
      // Stop billing
      await _billingService.stopBilling();
      // Stop astrologer timer if running
      _astrologerTimer?.cancel();
      // End chat session via socket and wait for it
      await _chatService.endChatSession(widget.chatSession.id);

      debugPrint('✅ Chat session ended successfully');

      // Navigate back
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      debugPrint('❌ Error ending chat: $e');
      if (mounted) {
        showAmToast(context, 'Could not end chat: $e', tone: AmTone.danger);
      }
    }
  }

  /// Report this chat (App Store / Play requirement for user-to-user messaging). POST /chat/{id}/report.
  Future<void> _reportIssue() async {
    const reasons = {
      'abusive': 'Abusive or threatening',
      'inappropriate': 'Inappropriate content',
      'spam': 'Spam or advertising',
      'fraud': 'Fraud or asking for money outside the app',
      'other': 'Something else',
    };
    String reason = 'abusive';
    final details = TextEditingController();
    final send = await showAmSheet<bool>(
      context,
      title: 'Report this chat',
      child: (c) => StatefulBuilder(
        builder: (c, setSheet) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Our team reviews every report within 24 hours. The recent messages are shared with the report.',
              style: TextStyle(fontSize: 13, color: B.mute)),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: reason,
            onChanged: (v) => setSheet(() => reason = v ?? reason),
            child: Column(children: [
              for (final e in reasons.entries)
                RadioListTile<String>(value: e.key, title: Text(e.value), dense: true, contentPadding: EdgeInsets.zero, activeColor: B.red),
            ]),
          ),
          const SizedBox(height: 4),
          AmField(label: 'Details (optional)', controller: details, maxLines: 3, maxLength: 1000, hint: 'Tell us what happened'),
          const SizedBox(height: 12),
          AmButton('Send report', onPressed: () => Navigator.pop(c, true)),
          const SizedBox(height: 6),
          AmButton('Cancel', kind: AmButtonKind.text, onPressed: () => Navigator.pop(c, false)),
        ]),
      ),
    );
    if (send != true || !mounted) return;
    try {
      final res = await http.post(
        Uri.parse('${await Config.baseUrl}/chat/${widget.chatSession.id}/report'),
        headers: {'Authorization': 'Bearer ${getIt<AuthService>().authToken}', 'Content-Type': 'application/json'},
        body: json.encode({'reason': reason, 'details': details.text.trim()}),
      ).timeout(const Duration(seconds: 15));
      final body = json.decode(res.body);
      if (!mounted) return;
      final ok = res.statusCode == 200;
      showAmToast(context, ok ? (body['message'] ?? 'Report sent') : (body['message'] ?? 'Could not send the report'), tone: ok ? AmTone.success : AmTone.danger);
    } catch (_) {
      if (!mounted) return;
      showAmToast(context, 'Could not send the report. Check your connection and try again.', tone: AmTone.danger);
    }
  }
}