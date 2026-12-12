import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../models/chat.dart';
import '../../models/enums.dart';
import '../../services/chat/chat_service.dart';
import '../../services/call/call_service.dart';
import '../../services/socket/socket_service.dart';
import '../../services/billing/billing_service.dart';
import '../../services/wallet/wallet_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/chat_api_service.dart';
import '../../services/service_locator.dart';
import '../../common/utils/format.dart' show absoluteUrl;
import '../wallet/wallet.dart';

/// Up to two initials for an avatar without a photo ('?' if there is no name)
String initialsOf(String name) {
  final s = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join().toUpperCase();
  return s.isEmpty ? '?' : s;
}

class ChatScreen extends StatefulWidget {
  final ChatSession chatSession;

  const ChatScreen({
    super.key,
    required this.chatSession,
  });

  /// Sessions whose chat screen is open (or about to be). Several listeners react to the same
  /// "chat accepted" event; only the first [claim] may push the screen, or billing starts twice.
  static final Set<String> _open = {};
  static bool claim(String sessionId) => _open.add(sessionId);

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  bool _endedHandled = false; // chat_ended arrives more than once; also set when we end it ourselves
  final ChatService _chatService = ChatService.instance;
  final SocketService _socketService = SocketService.instance;
  final BillingService _billingService = BillingService.instance;
  final WalletService _walletService = WalletService.instance;
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _reportDetails = TextEditingController(); // the report sheet's
  final ScrollController _scrollController = ScrollController();
  final FocusNode _messageFocusNode = FocusNode();

  late AnimationController _typingAnimationController;
  bool _isTyping = false;
  bool _otherUserTyping = false;
  List<ChatMessage> _messages = [];
  StreamSubscription<Map<String, dynamic>>? _chatEndedSubscription;
  StreamSubscription<Map<String, dynamic>>? _typingSubscription;

  // Astrologer timer state
  late final bool _isAstrologer;
  Timer? _astrologerTimer;
  Duration _elapsedTime = Duration.zero;

  // Current user ID for message alignment
  late final String? _currentUserId;

  // Attachment state
  final ImagePicker _imagePicker = ImagePicker();
  bool _isUploadingAttachment = false;
  
  @override
  void initState() {
    super.initState();
    ChatScreen._open.add(widget.chatSession.id); // also when opened without claim()
    CallService.setScreenMode(awake: true); // don't lock while reading/typing in a paid chat
    _typingAnimationController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat();

    final me = getIt<AuthService>().currentUser;
    _isAstrologer = me?.role == UserRole.astrologer;
    _currentUserId = me?.id;

    _initializeChat();
    _setupListeners();
    _setupBillingListeners();
  }

  String _getFullImageUrl(String? imageUrl) => imageUrl == null || imageUrl.isEmpty ? '' : absoluteUrl(imageUrl);

  @override
  void dispose() {
    ChatScreen._open.remove(widget.chatSession.id);
    CallService.setScreenMode();
    _typingSubscription?.cancel();
    _chatEndedSubscription?.cancel();
    // Leaving the screen any way other than "End chat" (back gesture, app nav) must not keep billing.
    // stopBilling() also cancels a start still in flight; end the chat even if billing never started
    // (also when the astrologer leaves: the customer must not wait, or pay, for nobody).
    if (!_isAstrologer) _billingService.stopBilling();
    if (!_endedHandled) _chatService.endChatSession(widget.chatSession.id).catchError((_) {});
    if (_billingService.onLowBalance == _showLowBalanceWarning) _billingService.onLowBalance = null;
    if (_billingService.onInsufficientBalance == _handleInsufficientBalance) _billingService.onInsufficientBalance = null;
    _astrologerTimer?.cancel();
    _typingAnimationController.dispose();
    _messageController.dispose();
    _reportDetails.dispose();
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
      if (!mounted) return;
      setState(() => _messages = List.of(_chatService.getMessagesForSession(widget.chatSession.id)));
      
      // Start billing for chat session
      await _startChatBilling();
      
      // Scroll to bottom
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToBottom();
      });
      
    } catch (e) {
      debugPrint('Failed to join chat: $e');
      if (mounted) {
        showAmToast(context, 'Could not open the chat. Check your connection and try again.', tone: AmTone.danger);
      }
    }
  }

  void _setupListeners() {
    // Listen to chat service updates (single source of truth for messages)
    _chatService.addListener(_onChatServiceUpdate);

    // Listen to typing indicators
    _typingSubscription = _socketService.typingStream.listen((data) {
      if (data['chatSessionId'] == widget.chatSession.id && mounted) {
        // The server sends our own typing back to us too
        if (data['userId']?.toString() != _currentUserId) {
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
    // The server sends "chat_ended" to the chat room and to each user: handle it once
    if (_endedHandled) return;
    _endedHandled = true;

    // Stop billing (customer) and the running timer (expert)
    _billingService.stopBilling();
    _astrologerTimer?.cancel();

    // Show dialog with session summary
    final durationMinutes = data['durationMinutes'] ?? 0;
    final totalAmount = data['totalAmount'] ?? 0;

    if (!mounted) return;
    // Close the chat right away, then show the summary on the screen underneath. Waiting for
    // "OK" first left the ended chat open on the customer's phone.
    final nav = Navigator.of(context);
    _closeThisScreen();
    showAmDialog(
      nav.context,
      icon: Icons.chat_bubble_outline_rounded,
      title: 'Chat ended',
      message: 'The other person ended this chat.',
      body: AmGroup(children: [
        AmRow(title: 'Duration', value: '$durationMinutes min'),
        AmRow(title: 'Total', value: '₹$totalAmount'),
      ]),
    );
  }

  void _onChatServiceUpdate() {
    if (mounted) {
      // Copy: the service grows its own list in place, so comparing against it never saw a change
      final updated = _chatService.getMessagesForSession(widget.chatSession.id);
      if (updated.length != _messages.length || (updated.isNotEmpty && updated.last.id != _messages.last.id)) {
        setState(() => _messages = List.of(updated));
        _scrollToBottom();
      }
    }
  }

  void _setupBillingListeners() {
    _billingService.addListener(_onBillingStateChanged);
    if (_isAstrologer) return;
    _billingService.onLowBalance = _showLowBalanceWarning;
    _billingService.onInsufficientBalance = _handleInsufficientBalance;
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
        // Too low a balance reports itself through onInsufficientBalance; a start cancelled because
        // the chat closed meanwhile is fine (stopBilling in dispose cancelled it)
        await _billingService.startChatBilling(
          sessionId: widget.chatSession.id,
          astrologer: widget.chatSession.astrologer,
          userId: widget.chatSession.user.id,
        );
      }
    } catch (e) {
      // Never let a chat run unbilled (same rule as calls)
      debugPrint('Failed to start chat billing: $e');
      _handleInsufficientBalance('Could not start the chat. Please try again.');
    }
  }

  void _startAstrologerTimer() {
    final start = DateTime.now();
    _astrologerTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) setState(() => _elapsedTime = DateTime.now().difference(start));
    });
  }

  void _showLowBalanceWarning(int remainingMinutes) async {
    if (!mounted) return;
    final add = await showAmDialog(context,
        title: 'Balance running low',
        message: 'About $remainingMinutes min left. Add money to keep chatting; the chat stays open.',
        icon: Icons.account_balance_wallet_outlined, tone: AmTone.warn,
        primary: 'Add money', secondary: 'Later');
    if (add == true && mounted) {
      // Pushed on top, so the chat (and its billing) keeps running underneath
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => WalletScreen(topUpAmount: widget.chatSession.ratePerMinute * 10)));
    }
  }

  void _handleInsufficientBalance([String message = 'Balance too low. The chat will end shortly.']) {
    if (!mounted || _endedHandled) return;
    showAmToast(context, message, tone: AmTone.danger, duration: const Duration(seconds: 3));
    // dispose() ends the chat on the server (billing has stopped, so it can't be skipped any more)
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) _closeThisScreen();
    });
  }

  /// Close this chat even when the wallet, an image or a sheet is open on top of it
  /// (a plain pop() closed that instead and left the ended chat open).
  void _closeThisScreen() {
    final nav = Navigator.of(context);
    final me = ModalRoute.of(context);
    nav.popUntil((r) => r == me || r.isFirst);
    if (me != null && me.isCurrent && nav.canPop()) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    // Show billing info for customers (when billing active) or astrologers (when timer running)
    final showBillingInfo = _isAstrologer ? _astrologerTimer != null : _billingService.isSessionActive;

    // A running chat must not end by an accidental back swipe (either side): ask first (End chat
    // confirms and pops). A customer whose billing hasn't started may just leave (dispose ends it).
    return PopScope(
      canPop: _endedHandled || (!_isAstrologer && !_billingService.isSessionActive),
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _endChat(); },
      child: Scaffold(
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
    // Running time (and, for the customer, cost) stay visible in the header. The astrologer's share
    // depends on their commission, which the app doesn't know: no amount for them.
    final badge = _isAstrologer
        ? formatDuration(_elapsedTime)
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
        onPressed: () => Navigator.of(context).maybePop(),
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
            ? netImage(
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
    return Container(
      width: 38,
      height: 38,
      decoration: const BoxDecoration(color: B.yellow100, shape: BoxShape.circle),
      child: Center(
        child: Text(initialsOf(name), style: const TextStyle(fontSize: 13, color: B.warnInk, fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _buildMessageList() {
    if (_messages.isEmpty) {
      return _buildEmptyState();
    }

    // reverse: the list grows from the bottom, so the newest message stays in view even when it
    // arrives mid-layout or a photo above it finishes loading
    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.all(16),
      itemCount: _messages.length,
      itemBuilder: (context, i) {
        final index = _messages.length - 1 - i;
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
        text: 'Send a message to ${_isAstrologer ? widget.chatSession.user.name : widget.chatSession.astrologer.displayName}',
      ),
    );
  }

  Widget _buildDateSeparator(DateTime date) {
    final now = DateTime.now();
    final dateText = DateUtils.isSameDay(date, now)
        ? 'Today'
        : DateUtils.isSameDay(date, now.subtract(const Duration(days: 1)))
            ? 'Yesterday'
            : '${date.day}/${date.month}/${date.year}';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 24),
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
    final photo = message.type == MessageType.image && message.hasImage; // no bubble frame around photos
    final meta = isFromUser && !photo ? Colors.white.withValues(alpha: 0.75) : B.mute;
    return Align(
      alignment: isFromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        padding: photo ? EdgeInsets.zero : const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: photo ? null : BoxDecoration(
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
                      ? ChatPhoto(_getFullImageUrl(message.imageUrl))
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
      // Keyed: the "typing…" bubble above it is also a Container, and without a key Flutter reused this
      // box for the bubble and rebuilt the text field, so the other side typing closed your keyboard
      key: const ValueKey('chat-message-input'),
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
        padding: const EdgeInsets.all(24),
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
      final images = source == ImageSource.gallery
          ? await _imagePicker.pickMultiImage(maxWidth: 1024, maxHeight: 1024, imageQuality: 80, limit: 10)
          : [?await _imagePicker.pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 80)];
      for (final image in images) {
        if (!mounted || !await _uploadAndSendImage(File(image.path))) break;
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
      if (mounted) {
        showAmToast(context, 'Could not open the photo. Please try again.', tone: AmTone.danger);
      }
    }
  }

  /// false when it failed (the caller stops sending the rest).
  Future<bool> _uploadAndSendImage(File imageFile) async {
    setState(() => _isUploadingAttachment = true);

    try {
      // Upload image via API
      final chatApiService = getIt<ChatApiService>();
      final result = await chatApiService.uploadAttachment(
        file: imageFile,
        sessionId: widget.chatSession.id,
      );

      if (result['success']) {
        final imageUrl = result['image_url'] as String;
        // Send the image message via socket to notify other party
        await _chatService.sendImageMessage(widget.chatSession.id, imageUrl);
        return true;
      } else {
        throw Exception(result['error'] ?? 'Failed to upload image');
      }
    } catch (e) {
      debugPrint('Error uploading image: $e');
      if (mounted) {
        showAmToast(context, 'Could not send the photo. Check your connection and try again.', tone: AmTone.danger);
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _isUploadingAttachment = false);
      }
    }
  }

  bool _shouldShowDateSeparator(int index) {
    if (index == 0) return true;
    
    return !DateUtils.isSameDay(_messages[index].timestamp, _messages[index - 1].timestamp);
  }

  void _onMessageChanged(String text) {
    final isCurrentlyTyping = text.isNotEmpty;
    if (isCurrentlyTyping != _isTyping) {
      _isTyping = isCurrentlyTyping;
      _chatService.sendTyping(widget.chatSession.id, _isTyping);
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    _messageController.clear();
    try {
      await _chatService.sendMessage(widget.chatSession.id, text);
    } catch (e) {
      // Offline: give the text back instead of losing it silently
      if (!mounted) return;
      if (_messageController.text.isEmpty) _messageController.text = text;
      showAmToast(context, 'Message not sent. Check your connection and try again.', tone: AmTone.danger);
      return;
    }
    if (!mounted) return;
    _isTyping = false;
    _chatService.sendTyping(widget.chatSession.id, false);
    
    _scrollToBottom();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0, // reversed list: 0 is the newest message
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _showMoreOptions() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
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
    _endedHandled = true; // our own end comes back as chat_ended: no "Chat ended" dialog for us

    // Show loading indicator
    if (mounted) {
      showAmToast(context, 'Ending chat…', duration: const Duration(seconds: 1));
    }

    try {
      // End on the server first: stopping billing first and then failing (offline) left the chat
      // running for free
      await _chatService.endChatSession(widget.chatSession.id);
      await _billingService.stopBilling();
      _astrologerTimer?.cancel();
      if (mounted) _closeThisScreen();
    } catch (e) {
      debugPrint('Error ending chat: $e');
      _endedHandled = false;
      if (mounted) {
        showAmToast(context, 'Could not end the chat. Check your connection and try again.', tone: AmTone.danger);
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
    final details = _reportDetails..clear();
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
    final text = details.text.trim();
    if (send != true || !mounted) return;
    try {
      final message = await getIt<ChatApiService>().reportChat(widget.chatSession.id, reason: reason, details: text);
      if (!mounted) return;
      showAmToast(context, message ?? 'Report sent', tone: AmTone.success);
    } catch (_) {
      if (!mounted) return;
      showAmToast(context, 'Could not send the report. Check your connection and try again.', tone: AmTone.danger);
    }
  }
}

/// A chat photo: shown whole (not cropped) up to 200×200; tap opens it full screen with pinch-zoom.
/// Used by the live chat and the read-only chat history.
class ChatPhoto extends StatelessWidget {
  const ChatPhoto(this.url, {super.key});
  final String url;

  @override
  Widget build(BuildContext context) {
    final fullImageUrl = url;
    return GestureDetector(
      onTap: () => openFull(context, fullImageUrl),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 200,
            maxHeight: 200,
          ),
          child: netImage(
            fullImageUrl,
            fit: BoxFit.cover,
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

  static void openFull(BuildContext context, String imageUrl) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: B.night,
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
              child: netImage(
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
}
