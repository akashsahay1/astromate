import 'dart:async';
import 'dart:io' show Platform;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../common/design/astro_design.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import 'customer_home_view.dart';
import 'customer_profile_view.dart';
import '../../common/widgets/delete_account.dart';
import '../profile/customer_edit_profile.dart';
import '../horoscope/horoscope.dart';
import '../notifications/notifications.dart';
import '../tools/free_kundli.dart';
import '../tools/kundli_milan.dart';
import '../tools/panchang.dart';
import '../tools/lo_shu_grid.dart';
import '../tools/lucky_number.dart';
import '../tools/lucky_mobile_number.dart';
import '../../models/booking.dart' show PujaService;
import '../../models/site_content.dart';
import '../../services/api/bookings_api_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/user_api_service.dart';
import '../../services/api/products_api_service.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/service_locator.dart';
import '../../models/user.dart' as app_user;
import '../../models/astrologer.dart';
import '../../models/product.dart';
import '../../common/utils/error_handler.dart';
import '../profile/profile.dart';
import '../astrologer/astrologer_details.dart';
import '../astrologer/astrologers_call.dart';
import '../astrologer/astrologers_chat.dart';
import '../astrologer/consultations.dart';
import '../shop/orders_list.dart';
import '../bookings/puja_services.dart';
import '../bookings/my_bookings.dart';
import '../bookings/assigned_bookings.dart' show AstrologerBookingsScreen;
import '../wallet/wallet.dart';
import '../consultation/history.dart';
import '../support/help.dart';
import '../shop/products_list.dart';
import '../shop/product_details.dart';
import '../shop/cart.dart';
import '../consultation/chat.dart';
import '../../services/cart/cart_service.dart';
import '../../services/chat/chat_service.dart';
import '../../services/socket/socket_service.dart';
import '../../services/webrtc/webrtc_service.dart' show WebRTCService, CallState;
import '../../services/wallet/wallet_service.dart';
import '../../services/notifications/notification_service.dart';
import '../../services/call/call_service.dart';
import '../../models/call.dart';
import '../consultation/incoming_call.dart';
import '../consultation/incoming_chat.dart';
import '../consultation/active_call.dart';
import '../../common/utils/format.dart' show rupees;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<HomeScreen> {
  late final AuthService _authService;
  late final UserApiService _userApiService;
  late final CartService _cartService;
  late final SocketService _socketService;
  late final WalletService _walletService;
  late final NotificationService _notificationService;
  late final CallService _callService;

  // Stream subscriptions for call events
  StreamSubscription<Map<String, dynamic>>? _incomingCallSubscription;
  StreamSubscription<Map<String, dynamic>>? _callRejectedSubscription;

  // Stream subscriptions for chat events
  StreamSubscription<Map<String, dynamic>>? _incomingChatSubscription;
  StreamSubscription<Map<String, dynamic>>? _chatAcceptedSubscription;
  StreamSubscription<Map<String, dynamic>>? _chatRejectedSubscription;

  app_user.User? _currentUser;
  List<Astrologer> _featuredAstrologers = [];
  // Home lists: null = not loaded yet (spinner, or Retry once [_homeLoadFailed]); a real empty list hides the section
  List<Product>? _featuredProducts;
  List<PujaService>? _plans, _pujas, _mantras;
  List<BlogPost>? _blogs;
  bool _homeLoadFailed = false;

  bool _isLoading = true;
  bool _isLoadingAstrologers = true;
  int _selectedBottomNavIndex = 0;

  // Track if IncomingCallScreen is showing (to prevent CallKit race condition)
  bool _isIncomingCallScreenShowing = false;

  // Track session ID being handled by Flutter UI (to prevent CallKit from rejecting it)
  // Calls/chat requests already shown ('call:<id>' / 'chat:<id>'): the socket and the push both announce each one
  final Set<String> _seenIncomingIds = {};
  String? _activeIncomingSessionId;

  bool _starting = false; // a Call/Chat start is in progress (see _once)
  Astrologer? _chatRequestedWith; // for the top-up amount if the server refuses the chat for low balance

  // Astrologer-specific data
  bool _isLoadingDashboard = true;
  bool _isOnlineToggleLoading = false;
  int _todaysConsultations = 0;
  int _totalConsultations = 0;
  double _todaysEarnings = 0.0;
  double _totalEarnings = 0.0;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _userApiService = getIt<UserApiService>();
    _cartService = getIt<CartService>();
    _socketService = getIt<SocketService>();
    _walletService = getIt<WalletService>();
    _notificationService = getIt<NotificationService>();
    _callService = getIt<CallService>();

    // Listen to cart changes to update cart icon badge
    _cartService.addListener(_onCartChanged);
    _walletService.addListener(_onWalletChanged);

    // Initialize notifications
    _initializeNotifications();


    _loadData();
  }

  @override
  void dispose() {
    // Cancel call stream subscriptions
    _incomingCallSubscription?.cancel();
    _callRejectedSubscription?.cancel();

    // Cancel chat stream subscriptions
    _incomingChatSubscription?.cancel();
    _chatAcceptedSubscription?.cancel();
    _chatRejectedSubscription?.cancel();

    _cartService.removeListener(_onCartChanged);
    _walletService.removeListener(_onWalletChanged);
    _socketService.off('chat_initiated');
    _socketService.off('chat_error');
    _socketService.disconnect();
    super.dispose();
  }

  void _onCartChanged() {
    if (mounted) {
      setState(() {}); // Rebuild to update cart icon badge
    }
  }

  /// Initialize notification service with handlers
  Future<void> _initializeNotifications() async {
    try {
      await _notificationService.initialize(
        // _showIncomingCallDialog marks the session itself; marking it here first made the dialog think
        // the call was already shown, so nothing rang when the push beat the socket event
        onCallNotification: _showIncomingCallDialog,
        // Answered / declined from the native CallKit UI (locked screen)
        onCallAnswered: _handleCallKitAccepted,
        onCallDeclined: _handleCallKitDeclined,
        onMessageNotification: _handleIncomingMessageNotification,
        onNotificationTapped: _handleNotificationTapped,
        onIncomingChatNotification: _showIncomingChatDialog,
      );
    } catch (e) {
      debugPrint('❌ Failed to initialize notifications: $e');
    }
  }

  /// Handle when user accepts call from native CallKit UI (locked screen)
  void _handleCallKitAccepted(Map<String, dynamic> data) async {
    final sid = data['session_id']?.toString() ?? '';
    // One call screen per call, even if CallKit reports the accept twice
    if (sid.isEmpty || !_seenIncomingIds.add('accepted:$sid')) return;
    _activeIncomingSessionId = sid;

    // iPhone: keep the native call open while talking; with the screen locked the mic only works
    // while CallKit has an active call (the call screen ends it). Android: close its ringing UI.
    if (Platform.isIOS && sid.isNotEmpty) {
      await NotificationService.markCallConnected(callUuid(sid));
    } else {
      await _notificationService.endCallKit(sessionId: sid);
    }

    // Normalize the call data to use snake_case consistently
    final normalizedData = <String, dynamic>{
      ...data,
      // Use snake_case only
      'session_id': data['session_id'] ?? '',
      'caller_id': data['caller_id'] ?? '',
      'caller_name': data['caller_name'] ?? 'Unknown Caller',
      'call_type': data['call_type'] ?? 'voice',
      'rate_per_minute': data['rate_per_minute'] ?? 0,
    };

    // Navigate to the active call screen. If the in-app ringing screen is open (answered from the
    // notification instead), replace it, or it reappears after the call and a tap there rejects.
    if (mounted) {
      final nav = Navigator.of(context);
      final open = _isIncomingCallScreenShowing ? nav.pushReplacement : nav.push;
      open(
        MaterialPageRoute(
          builder: (context) => ActiveCallScreen(
            callData: normalizedData,
            isIncoming: true,
          ),
        ),
      );
    }
  }

  /// Handle when user declines call from native CallKit UI (locked screen)
  void _handleCallKitDeclined(Map<String, dynamic> data) async {
    final sessionId = data['session_id']?.toString();

    // End this call's CallKit notification first (a next call already ringing survives)
    await _notificationService.endCallKit(sessionId: sessionId);

    // Accepting closes CallKit's ringing UI, which reports a "decline": ignore it for the accepted call.
    // (Per call, so it can't stick and swallow the real decline of a later call.)
    if (sessionId != null && _seenIncomingIds.contains('accepted:$sessionId')) return;

    // If this is the same session we're tracking (regardless of how it was set), don't reject
    if (sessionId != null && _activeIncomingSessionId != null && sessionId == _activeIncomingSessionId) return;

    // Also check the screen flag as backup
    if (_isIncomingCallScreenShowing) return;

    // Only send reject if this session is NOT being handled by Flutter UI
    // This happens when app is in background/killed and user ACTUALLY declines from CallKit
    if (sessionId != null && sessionId.isNotEmpty) {
      await _socketService.rejectCallSession(sessionId, reason: 'declined');
    }
  }

  Future<void> _loadData() async {
    // First load user data to determine user type
    await _loadUserData();
    // Socket.IO after the user is loaded
    _initializeSocketConnection();
    await _loadTabData();
    _checkAndShowProfileCompletePopup();
  }

  /// Type-specific home data: the astrologer dashboard, or the customer home lists.
  Future<void> _loadTabData() async {
    if (_currentUser?.isAstrologer == true) return _loadAstrologerDashboard();
    if (mounted) setState(() => _homeLoadFailed = false);
    await Future.wait([_loadFeaturedAstrologers(), _loadFeaturedProducts(), _loadSiteContent()]);
  }

  /// Pull-to-refresh: user (name, photo, approval) and wallet first, then the tab's data.
  Future<void> _onRefresh() async {
    await Future.wait([
      _loadUserData(),
      if (_currentUser?.isAstrologer != true) _walletService.loadWalletBalance().catchError((_) {}),
    ]);
    await _loadTabData();
  }

  Future<void> _loadUserData() async {
    try {
      // Refresh user data from server to get latest profile image, email, etc.
      await _authService.refreshCurrentUser();
    } catch (_) {
      // Fallback to cached user if refresh fails
    }
    if (!mounted) return;
    setState(() {
      _currentUser = _authService.currentUser;
      _isLoading = false;
    });
  }

  /// Check if profile was just completed and show success popup
  Future<void> _checkAndShowProfileCompletePopup() async {
    final prefs = await SharedPreferences.getInstance();
    final shouldShow = prefs.getBool('show_profile_complete_popup') ?? false;

    if (shouldShow && mounted) {
      // Clear the flag immediately so it doesn't show again
      await prefs.remove('show_profile_complete_popup');

      // Show the popup after a small delay for smooth transition
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) {
          _showProfileCompletePopup();
        }
      });
    }
  }

  /// Show simple profile complete success popup
  void _showProfileCompletePopup() {
    showAmDialog(
      context,
      icon: Icons.check_rounded,
      tone: AmTone.success,
      title: 'Profile complete',
      message: "You're all set to explore.",
      primary: 'Close',
    );
  }

  // Initialize Socket.IO connection for real-time features
  Future<void> _initializeSocketConnection() async {
    try {
      if (_currentUser != null) {
        await _socketService.connect();

        // Setup incoming call listeners
        _setupCallListeners();

      }
    } catch (e) {
      debugPrint('❌ Failed to initialize Socket.IO: $e');
    }
  }

  // Setup listeners for incoming calls, chats, and messages
  void _setupCallListeners() {
    // Cancel any existing call subscriptions first
    _incomingCallSubscription?.cancel();
    _callRejectedSubscription?.cancel();

    // Cancel any existing chat subscriptions first
    _incomingChatSubscription?.cancel();
    _chatAcceptedSubscription?.cancel();
    _chatRejectedSubscription?.cancel();

    // Listen for incoming calls via stream
    _incomingCallSubscription = _socketService.incomingCallStream.listen((data) {

      // Support both snake_case and camelCase for backward compatibility
      final callerId = data['caller_id'] ?? data['callerId'];
      final currentUserId = _currentUser?.id;

      // Filter out incoming calls where we are the caller
      if (callerId != null && callerId == currentUserId) return;

      _showIncomingCallDialog(data);
    });

    // Listen for call rejected via stream
    _callRejectedSubscription = _socketService.callRejectedStream.listen((data) {
      if (mounted) {
        // The caller's only message about why the call didn't connect
        final text = switch (data['reason']) {
          'busy' => 'The astrologer is busy on another call. Please try again in a few minutes.',
          'missed' => 'No answer. Please try again later.',
          _ => 'The call was declined.',
        };
        showAmToast(context, text, tone: AmTone.danger, duration: const Duration(seconds: 4));
      }
    });

    // Listen for incoming chat requests (for astrologers) via stream
    _incomingChatSubscription = _socketService.incomingChatStream.listen((data) {
      _showIncomingChatDialog(data);
    });

    // Listen for chat accepted (for customers) via stream
    _chatAcceptedSubscription = _socketService.chatAcceptedStream.listen((data) {
      // Customers only: the expert already opened the chat from the accept screen
      if (mounted && !(_currentUser?.isAstrologer ?? false)) {
        final sessionId = data['sessionId'] as String?;
        // Clear any existing snackbars before navigating
        ScaffoldMessenger.of(context).clearSnackBars();
        // Navigate to chat screen
        if (sessionId != null) {
          _navigateToChatScreen(sessionId);
        }
      }
    });

    // Listen for chat rejected (for customers) via stream
    _chatRejectedSubscription = _socketService.chatRejectedStream.listen((data) {
      if (mounted) {
        // Clear the "Waiting for..." snackbar first
        ScaffoldMessenger.of(context).clearSnackBars();

        final astrologerName = data['astrologerName'] ?? 'The astrologer';
        showAmToast(context, '$astrologerName declined your chat request', tone: AmTone.danger, duration: const Duration(seconds: 4));
      }
    });

    // Listen for chat initiated confirmation (for customers) - keep as raw listener since no stream exists
    // (home owns these two events; clear first so re-running setup never stacks duplicates)
    _socketService.off('chat_initiated');
    _socketService.off('chat_error');
    _socketService.on('chat_initiated', (data) {
      if (data is Map && mounted) {
        final chatData = Map<String, dynamic>.from(data);
        final status = chatData['status'];
        final sessionId = chatData['sessionId'] as String?;
        final astrologerName = chatData['astrologerName'] ?? 'The astrologer';

        if (status == 'ringing' || status == 'pending') {
          // New chat request - waiting for astrologer to accept
          showAmToast(context, 'Waiting for $astrologerName to accept…', tone: AmTone.warn, duration: const Duration(seconds: 30));
        } else if (status == 'active' && sessionId != null) {
          // Session already exists and is active - navigate directly to chat
          showAmToast(context, 'Resuming your chat…', tone: AmTone.success, duration: const Duration(seconds: 2));
          _navigateToChatScreen(sessionId);
        }
      }
    });

    // Listen for chat errors - keep as raw listener since no stream exists
    _socketService.on('chat_error', (data) {
      if (data is Map && mounted) {
        final a = _chatRequestedWith;
        _startFailed(data['error']?.toString(), 'chat', a == null ? 0 : _walletService.calculateMinimumChatAmount(a));
      }
    });
  }

  // Navigate to chat screen after chat is accepted
  /// Opens a chat by session id; if it can't be found or loaded, the Chat tab instead.
  void _navigateToChatScreen(String sessionId) async {
    try {
      final chatService = getIt<ChatService>();
      await chatService.initialize();
      await chatService.loadChatSessions();
      final session = chatService.chatSessions.where((s) => s.id == sessionId).firstOrNull;
      if (!mounted) return;
      if (session == null) {
        setState(() => _selectedBottomNavIndex = _chatTab);
      } else if (ChatScreen.claim(session.id)) {
        Navigator.of(context).push(MaterialPageRoute(builder: (context) => ChatScreen(chatSession: session)));
      }
    } catch (_) {
      if (!mounted) return;
      showAmToast(context, 'Could not open the chat. Please try again.', tone: AmTone.danger);
      setState(() => _selectedBottomNavIndex = _chatTab);
    }
  }

  // Show incoming chat request dialog for astrologers
  void _showIncomingChatDialog(Map<String, dynamic> chatData) {
    if (!mounted) return;
    // The socket sends camelCase (sessionId, userName…), the push snake_case (session_id, user_name…):
    // give the screen one shape
    final sid = (chatData['sessionId'] ?? chatData['session_id'])?.toString();
    // Socket event and push both arrive for the same chat request: show it once, and never again after it's handled
    if (sid == null || sid.isEmpty || !_seenIncomingIds.add('chat:$sid')) return;
    final data = {
      ...chatData,
      'sessionId': sid,
      'userId': chatData['userId'] ?? chatData['user_id'],
      'userName': chatData['userName'] ?? chatData['user_name'],
      'userAvatar': chatData['userAvatar'] ?? chatData['user_avatar'],
      'chatRate': chatData['chatRate'] ?? num.tryParse('${chatData['chat_rate']}'),
    };

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => IncomingChatScreen(chatData: data),
        fullscreenDialog: true,
      ),
    );
  }

  // Show incoming call screen
  void _showIncomingCallDialog(Map<String, dynamic> callData) {
    if (!mounted) return;
    final sid = callData['session_id']?.toString();
    // Socket event and push notification both arrive for the same call — show one screen.
    // Also never ring over a call that's already in progress.
    // Socket event and push both arrive for the same call: show it once, and never again after it's handled
    if (_isIncomingCallScreenShowing || sid == null || !_seenIncomingIds.add('call:$sid')) return;
    // One ring screen per call: iPhone always rings through the system call screen (Apple requires it),
    // and on Android this in-app screen is only for when the app is open; closed/background uses the system one.
    if (Platform.isIOS || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    if (!const {CallState.idle, CallState.ended, CallState.rejected, CallState.failed}.contains(getIt<WebRTCService>().callState)) return;

    // Set flags to prevent CallKit from rejecting
    _isIncomingCallScreenShowing = true;
    _activeIncomingSessionId = callData['session_id']?.toString();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => IncomingCallScreen(callData: callData),
        fullscreenDialog: true,
      ),
    ).then((_) {
      // Clear flags when IncomingCallScreen is closed
      _isIncomingCallScreenShowing = false;
      _activeIncomingSessionId = null;
    });
  }

  Future<void> _loadAstrologerDashboard() async {
    try {
      final result = await _userApiService.getAstrologerDashboard();
      if (!mounted) return;
      setState(() {
        if (result['success'] == true) {
          _todaysConsultations = result['today_consultations'] ?? 0;
          _totalConsultations = result['total_consultations'] ?? 0;
          _todaysEarnings = (result['today_earnings'] ?? 0.0).toDouble();
          _totalEarnings = (result['total_earnings'] ?? 0.0).toDouble();
        }
        _isLoadingDashboard = false;
      });
    } catch (_) {
      if (!mounted) return;
      // Fall back to user data if API fails
      setState(() {
        _totalConsultations = _currentUser?.totalConsultations ?? 0;
        _totalEarnings = _currentUser?.totalEarnings ?? 0.0;
        _todaysConsultations = 0;
        _todaysEarnings = 0.0;
        _isLoadingDashboard = false;
      });
    }
  }

  /// A failed load keeps the old list (null on first load) and sets [_homeLoadFailed]; sections then offer Retry.
  void _homeFailed(Object _) {
    if (mounted) setState(() => _homeLoadFailed = true);
  }

  Future<void> _loadFeaturedAstrologers() async {
    try {
      // All verified astrologers; the server puts the admin's featured one first, then online ones.
      // Home's big featured card picks the first ONLINE one (see CustomerHomeView._featured).
      final astrologersData = await _userApiService.getAvailableAstrologers(limit: 20, onlineOnly: false, featuredOnly: false);
      final astrologersList = astrologersData['astrologers'] as List<dynamic>;
      if (!mounted) return;
      setState(() => _featuredAstrologers = astrologersList.map((json) => Astrologer.fromJson(json)).toList());
    } catch (e) {
      _homeFailed(e);
    } finally {
      if (mounted) setState(() => _isLoadingAstrologers = false);
    }
  }

  /// Price plans, pujas, mantra jaap and blog posts for the home grids, loaded in parallel.
  Future<void> _loadSiteContent() => Future.wait([
    BookingsApi.services('consultation').then((l) => _set(() => _plans = l), onError: _homeFailed),
    BookingsApi.services('puja').then((l) => _set(() => _pujas = l), onError: _homeFailed),
    BookingsApi.services('mantra').then((l) => _set(() => _mantras = l), onError: _homeFailed),
    BookingsApi.blogPosts().then((l) => _set(() => _blogs = l), onError: _homeFailed),
  ]);

  Future<void> _loadFeaturedProducts() =>
      _userApiService.getFeaturedProducts(limit: 6).then((l) => _set(() => _featuredProducts = l), onError: _homeFailed);

  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: B.bg,
      body: _buildSelectedScreen(),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildSelectedScreen() {
    switch (_selectedBottomNavIndex) {
      case 0:
        return _currentUser?.isAstrologer == true
            ? _buildAstrologerHomeContent()
            : _buildHomeContent();
      case 1:
        return _currentUser?.isAstrologer == true
            ? const AstrologerConsultationsScreen()
            : _withReturnToCall(AstrologersCallScreen(
                userApiService: _userApiService,
                onAstrologerTap: _navigateToAstrologerDetails,
                onStartCall: _startCallWithAstrologer,
              ));
      case 2:
        return _currentUser?.isAstrologer == true
            ? const WalletScreen()
            : _withReturnToCall(AstrologersChatScreen(
                userApiService: _userApiService,
                onAstrologerTap: _navigateToAstrologerDetails,
                onStartChat: _startChatWithAstrologer,
              ));
      case 3:
        return _currentUser?.isAstrologer == true
            ? _buildProfileScreen()
            : const WalletScreen();
      case 4:
        return _buildCustomerProfile(); // client design account tab
      default:
        return _currentUser?.isAstrologer == true
            ? _buildAstrologerHomeContent()
            : _buildHomeContent();
    }
  }

  Widget _buildHomeContent() {
    // Client design (customer_home_view.dart); behaviour stays in this State
    return CustomerHomeView(
      userName: _currentUser?.name ?? 'there',
      userImage: (_authService.currentUser ?? _currentUser)?.profilePicture, // live: picks up a photo changed in Profile
      walletBalance: _walletService.loaded ? _walletService.currentBalance : (_currentUser?.walletBalance ?? 0),
      astrologers: _featuredAstrologers,
      products: _featuredProducts,
      loadFailed: _homeLoadFailed,
      plans: _plans,
      pujas: _pujas,
      mantras: _mantras,
      blogs: _blogs,
      loadingAstrologers: _isLoadingAstrologers,
      cartCount: _cartService.totalItems,
      onRefresh: _onRefresh,
      onCall: _startCallWithAstrologer,
      onOpenAstrologer: _navigateToAstrologerDetails,
      onCallList: () => setState(() => _selectedBottomNavIndex = 1),
      onChatList: () => setState(() => _selectedBottomNavIndex = 2),
      onWallet: () => _openWallet(),
      onAddMoney: () => _openWallet(addMoney: true),
      onBannerTap: _openBannerTarget,
      onStore: _viewAllProducts,
      onGemstones: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductsListScreen(initialSearch: 'gem'))),
      onCart: _openCart,
      onProfile: () => setState(() => _selectedBottomNavIndex = 4),
      onSupport: _openHelp,
      onHoroscope: _viewFullHoroscope,
      onProduct: _viewProduct,
      onTool: _openTool,
      onPuja: (type) => Navigator.push(context, MaterialPageRoute(builder: (_) => PujaServicesScreen(initialType: type))),
    );
  }

  /// Call / Chat tab with a "Return to Call" button while a call is running (history lives in Profile → History).
  Widget _withReturnToCall(Widget body) => Scaffold(
    body: body,
    floatingActionButton: ListenableBuilder(
      listenable: _callService,
      builder: (context, _) => _callService.hasActiveCallToReturn
          ? FloatingActionButton.extended(
              onPressed: _returnToActiveCall,
              icon: const Icon(Icons.phone, color: Colors.white),
              label: const Text('Return to Call', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              backgroundColor: B.success,
            )
          : const SizedBox.shrink(),
    ),
  );

  Widget _buildCustomerProfile() {
    return CustomerProfileView(
      user: _currentUser,
      walletBalance: _walletService.loaded ? _walletService.currentBalance : (_currentUser?.walletBalance ?? 0),
      onWallet: () => _openWallet(),
      onEditProfile: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerEditProfileScreen()));
        if (mounted) await _loadUserData();
      },
      onOrders: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OrdersListScreen())),
      onHistory: _viewConsultationHistory,
      onBookings: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyBookingsScreen())),
      onDeleteAccount: () => confirmAndDeleteAccount(context),
      onLogout: _handleLogout,
    );
  }

  /// Astrologer Profile tab: summary card + grouped actions.
  Widget _buildProfileScreen() {
    Future<void> editProfile() async {
      await Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen()));
      // Always refresh user data when returning from profile screen
      if (mounted) await _loadUserData();
    }

    final contact = _currentUser?.email?.isNotEmpty == true ? _currentUser!.email! : (_currentUser?.phone ?? '');
    return Scaffold(
      backgroundColor: B.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            const Text('Profile', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: B.ink)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: B.card(B.rCard),
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(color: B.yellow, shape: BoxShape.circle),
                    child: ClipOval(child: _buildProfileImage()),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_currentUser?.name ?? 'User',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        if (contact.isNotEmpty)
                          Text(contact, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: B.mute)),
                        if (_currentUser?.createdAt != null) ...[
                          const SizedBox(height: 6),
                          AmBadge('Member for ${DateTime.now().difference(_currentUser!.createdAt).inDays} days', tone: AmTone.warn),
                        ],
                      ],
                    ),
                  ),
                  IconButton(tooltip: 'Edit profile', icon: const Icon(Icons.edit_outlined, color: B.ink), onPressed: editProfile),
                ],
              ),
            ),
            const SizedBox(height: 18),
            AmGroup(children: [
              AmRow(icon: Icons.person_outline, title: 'Edit profile', subtitle: 'Update your personal information', onTap: editProfile),
              AmRow(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Wallet',
                subtitle: 'Manage your wallet and transactions',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const WalletScreen())),
              ),
              // Only customers buy products
              if (_currentUser?.isCustomer == true)
                AmRow(
                  icon: Icons.shopping_bag_outlined,
                  title: 'My orders',
                  subtitle: 'View your order history',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const OrdersListScreen())),
                ),
              AmRow(icon: Icons.history, title: 'History', subtitle: 'View your past consultations', onTap: _viewConsultationHistory),
            ]),
            const SizedBox(height: 18),
            AmGroup(children: [
              AmRow(icon: Icons.logout, iconTone: AmTone.danger, title: 'Log out', onTap: _handleLogout),
              AmRow(
                icon: Icons.delete_forever_outlined,
                iconTone: AmTone.danger,
                title: 'Delete account',
                subtitle: 'Permanently remove your account',
                onTap: () => confirmAndDeleteAccount(context),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNavigationBar() {
    // Client design: floating yellow pill; tab order/indices unchanged so existing navigation keeps working
    final items = _currentUser?.isAstrologer == true
        ? const [
            AstroNavItem('Home', Icons.home_outlined),
            AstroNavItem('Consultations', Icons.chat_bubble_outline),
            AstroNavItem('Wallet', Icons.account_balance_wallet_outlined),
            AstroNavItem('Profile', Icons.person_outline),
          ]
        : const [
            AstroNavItem('Home', Icons.home_outlined),
            AstroNavItem('Call', Icons.call_outlined),
            AstroNavItem('Chat', Icons.chat_bubble_outline),
            AstroNavItem('Wallet', Icons.account_balance_wallet_outlined),
            AstroNavItem('Profile', Icons.person_outline),
          ];
    return AstroPillNav(
      items: items,
      currentIndex: _selectedBottomNavIndex,
      onTap: (index) => setState(() => _selectedBottomNavIndex = index),
    );
  }

  // Action handlers
  Future<void> _openTool(String tool) async {
    final Widget screen = switch (tool) {
      'kundli' => const FreeKundliScreen(),
      'milan' => const KundliMilanScreen(),
      'panchang' => const PanchangScreen(),
      'loshu' => const LoShuGridScreen(),
      'mobile' => const LuckyMobileNumberScreen(),
      _ => const LuckyNumberScreen(),
    };
    final result = await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    // Free Kundli's "Talk to an astrologer" returns 'consult' → open the chat list
    if (result == 'consult' && mounted) setState(() => _selectedBottomNavIndex = 2);
  }

  void _openNotifications() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }

  void _openHelp() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const HelpScreen()),
    );
  }

  void _openCart() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const CartScreen()),
    );
  }

  Future<void> _viewFullHoroscope() async {
    final result = await Navigator.push(context, MaterialPageRoute(builder: (_) => const HoroscopeScreen()));
    // "Ask an astrologer" returns 'consult' → open the chat list
    if (result == 'consult' && mounted) setState(() => _selectedBottomNavIndex = 2);
  }

  void _viewConsultationHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const HistoryScreen()),
    );
  }

  /// Confirm, then log out (customer and astrologer profile tabs).
  Future<void> _handleLogout() async {
    final ok = await amConfirm(context, title: 'Log out?', message: 'You can log in again to come back.', confirm: 'Log out', icon: Icons.logout_rounded);
    if (!ok) return;
    try {
      await _authService.signOut();
      if (mounted) Navigator.of(context).pushNamedAndRemoveUntil('/welcome', (route) => false);
    } catch (_) {
      if (mounted) showAmToast(context, 'Could not log out. Please try again.', tone: AmTone.danger);
    }
  }

  /// Runs one Call/Chat start at a time: taps while one is in progress (sheets, API call) are ignored.
  Future<void> _once(Future<void> Function() start) async {
    if (_starting) return;
    _starting = true;
    try {
      await start();
    } finally {
      _starting = false;
    }
  }

  /// Checks shared by Call and Chat: a real name, the astrologer online, the wallet loaded.
  Future<bool> _canStart(Astrologer astrologer) async {
    if (_currentUser?.name == 'Guest' && !await _showUpdateNameDialog()) return false;
    if (!mounted) return false;
    if (!astrologer.isOnline || !astrologer.isAvailable) {
      showAmToast(context, '${astrologer.displayName} is currently ${!astrologer.isOnline ? 'offline' : 'unavailable'}. Try again later.', tone: AmTone.warn);
      return false;
    }
    try {
      await _walletService.initialize();
    } catch (_) {
      // the balance check then uses the last known balance
    }
    return mounted;
  }

  /// Not enough balance: offer to top up the shortfall. Returns whether the start can go ahead.
  Future<bool> _hasBalance(bool enough, String message, double minimum) async {
    if (enough) return true;
    if (await _showInsufficientBalanceDialog(message) == true && mounted) {
      final short = (minimum - _walletService.currentBalance).ceilToDouble();
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => WalletScreen(topUpAmount: short > 0 ? short : null)));
    }
    return false;
  }

  /// The server refused a start. Its low-balance error (its minimum can differ from the app's estimate)
  /// opens the top-up flow; anything else is a plain toast.
  Future<void> _startFailed(String? server, String what, double minimum) async {
    final msg = (server ?? '').trim();
    if (msg.toLowerCase().contains('insufficient')) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      await _hasBalance(false, msg, minimum);
      return;
    }
    showAmToast(context, msg.isNotEmpty ? msg : "Couldn't start the $what. Please try again.", tone: AmTone.danger);
  }

  void _startChatWithAstrologer(Astrologer astrologer) => _once(() async {
    if (!await _canStart(astrologer)) return;
    final ok = await _hasBalance(
      _walletService.hasSufficientBalanceForChat(astrologer),
      _walletService.getInsufficientChatBalanceMessage(astrologer),
      _walletService.calculateMinimumChatAmount(astrologer),
    );
    if (!ok) return;
    try {
      if (!_socketService.isConnected) await _socketService.connect();
      if (!mounted) return;
      showAmToast(context, 'Requesting chat with ${astrologer.displayName}…', duration: const Duration(seconds: 5));
      // The astrologer gets incoming_chat; chat_accepted / chat_rejected come back (see _setupCallListeners)
      _chatRequestedWith = astrologer;
      _socketService.emit('initiate_chat', {'astrologerId': astrologer.id});
    } catch (_) {
      if (mounted) showAmToast(context, 'Could not start the chat. Please try again.', tone: AmTone.danger);
    }
  });

  void _startCallWithAstrologer(Astrologer astrologer) => _once(() async {
    if (!await _canStart(astrologer)) return;
    final callType = await _showCallTypeDialog();
    if (callType == null) return; // cancelled
    final callTypeStr = callType == CallType.video ? 'video' : 'voice';
    final ok = await _hasBalance(
      _walletService.hasSufficientBalanceForCall(astrologer, callTypeStr),
      _walletService.getInsufficientCallBalanceMessage(astrologer, callTypeStr),
      _walletService.calculateMinimumCallAmount(astrologer, callTypeStr),
    );
    if (!ok || !mounted || _currentUser == null) return;
    showAmToast(context, 'Connecting to ${astrologer.displayName}…', duration: const Duration(seconds: 1));
    try {
      // REST session + socket event through CallService, so the backend session and push are created
      final session = await _callService.startCallSession(astrologer.id, callType);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => ActiveCallScreen(
            callData: {
              'session_id': session.id,
              'call_type': callTypeStr,
              'receiver_id': astrologer.id,
              'receiver_name': astrologer.displayName,
              'receiver_profile_image': astrologer.profileImage,
              'caller_id': _currentUser?.id,
              'caller_name': _currentUser?.name ?? 'You',
              'astrologer': astrologer.toJson(),
            },
            isIncoming: false,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      // the services wrap the server's message as Exception('<message>'); ErrorHandler unwraps it
      final server = ErrorHandler.handleError(e, context: 'call').userMessage;
      _startFailed(server, 'call', _walletService.calculateMinimumCallAmount(astrologer, callTypeStr));
    }
  });

  void _returnToActiveCall() {
    final activeCallData = _callService.activeCallData;
    if (activeCallData != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) =>
              ActiveCallScreen(callData: activeCallData, isIncoming: false),
        ),
      );
    }
  }

  /// Guests add a real name before their first call or chat.
  Future<bool> _showUpdateNameDialog() async {
    var name = ''; // no controller: the sheet's closing animation would still use it after a dispose
    final formKey = GlobalKey<FormState>();

    final result = await showAmSheet<bool>(
      context,
      title: 'Add your name',
      child: (dialogContext) => Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Enter your name to continue.', style: TextStyle(fontSize: 14, color: B.mute)),
            const SizedBox(height: 16),
            AmField(
              label: 'Your name',
              onChanged: (v) => name = v,
              autofocus: true,
              hint: 'Full name',
              textCapitalization: TextCapitalization.words,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Name is required';
                }
                if (value.trim().length < 2) {
                  return 'Name must be at least 2 characters';
                }
                if (value.trim().toLowerCase() == 'guest') {
                  return 'Please enter your real name';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            AmButton(
              'Save',
              onPressed: () async {
                if (!formKey.currentState!.validate()) {
                  return;
                }

                final newName = name.trim();
                final navigator = Navigator.of(dialogContext);

                try {
                  // Update name via auth service
                  await _authService.updateUserProfile({'full_name': newName});
                  await _authService.refreshCurrentUser();

                  if (!mounted) return;
                  setState(() => _currentUser = _authService.currentUser);
                  showAmToast(context, 'Name updated to $newName', tone: AmTone.success);
                  navigator.pop(true);
                } catch (_) {
                  if (mounted) showAmToast(context, 'Could not update your name. Please try again.', tone: AmTone.danger);
                }
              },
            ),
            const SizedBox(height: 6),
            AmButton('Cancel', kind: AmButtonKind.text, onPressed: () => Navigator.of(dialogContext).pop(false)),
          ],
        ),
      ),
    );

    return result ?? false;
  }

  Future<CallType?> _showCallTypeDialog() async {
    return showAmSheet<CallType>(
      context,
      title: 'Voice or video call?',
      child: (ctx) => AmGroup(children: [
        AmRow(icon: Icons.phone_rounded, title: 'Voice call', subtitle: 'Talk on the phone', onTap: () => Navigator.of(ctx).pop(CallType.voice)),
        AmRow(icon: Icons.videocam_rounded, title: 'Video call', subtitle: 'See each other face to face', onTap: () => Navigator.of(ctx).pop(CallType.video)),
      ]),
    );
  }

  // Show dialog for insufficient wallet balance
  Future<bool?> _showInsufficientBalanceDialog(String message) async {
    return showAmDialog(
      context,
      icon: Icons.account_balance_wallet_rounded,
      tone: AmTone.warn,
      title: 'Low balance',
      message: message,
      primary: 'Add money',
      secondary: 'Cancel',
    );
  }


  /// Wallet push; on return the home rebuilds with the new balance (which also refetches the banner).
  void _onWalletChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openWallet({bool addMoney = false}) async {
    // topUpAmount opens Add money straight away (500 = its usual prefill)
    await Navigator.push(context, MaterialPageRoute(builder: (_) => WalletScreen(topUpAmount: addMoney ? 500 : null)));
    if (mounted) setState(() {});
  }

  /// Home banner tap: admin target {type:'screen', screen, id?} or {type:'url', url}.
  Future<void> _openBannerTarget(Map<String, dynamic> t) async {
    if (t['type'] == 'url') {
      final uri = Uri.tryParse('${t['url'] ?? ''}');
      if (uri != null && uri.hasScheme) await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    final id = t['id']?.toString();
    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    Future<void> service(String type) async {
      final list = await BookingsApi.services(type).catchError((_) => <PujaService>[]);
      if (!mounted) return;
      final s = list.where((x) => x.id == id).firstOrNull;
      push(s != null ? PujaDetailScreen(service: s) : PujaServicesScreen(initialType: type));
    }

    switch (t['screen']) {
      case 'wallet':
        await _openWallet();
      case 'wallet_add_money':
        await _openWallet(addMoney: true);
      case 'free_kundli':
        await _openTool('kundli');
      case 'kundli_milan':
        await _openTool('milan');
      case 'lucky_number':
        await _openTool('lucky');
      case 'lucky_mobile':
        await _openTool('mobile');
      case 'lo_shu':
        await _openTool('loshu');
      case 'panchang':
        await _openTool('panchang');
      case 'horoscope':
        await _viewFullHoroscope();
      case 'call_list':
        setState(() => _selectedBottomNavIndex = 1);
      case 'chat_list':
        setState(() => _selectedBottomNavIndex = 2);
      case 'shop':
        _viewAllProducts();
      case 'product':
        final r = id == null ? null : await getIt<ProductsApiService>().getProduct(id);
        if (!mounted) return;
        r?['success'] == true ? _viewProduct(r!['product'] as Product) : _viewAllProducts();
      case 'puja':
        await service('puja');
      case 'mantra':
        await service('mantra');
      case 'puja_list':
        push(const PujaServicesScreen(initialType: 'puja'));
      case 'astrologer':
        if (id != null) push(AstrologerDetailsScreen(astrologerId: id));
      case 'bookings':
        push(const MyBookingsScreen());
      case 'notifications':
        _openNotifications();
    }
  }

  void _viewAllProducts() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ProductsListScreen()),
    );
  }

  void _viewProduct(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProductDetailsScreen(product: product),
      ),
    );
  }

  /// Own photo (profilePicture is already a full URL), or the initial on pale yellow.
  Widget _buildProfileImage() {
    final url = _currentUser?.profilePicture;
    final name = _currentUser?.name ?? '';
    final fallback = Container(
      color: B.yellow50,
      alignment: Alignment.center,
      child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'U',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: B.warnInk)),
    );
    if (url == null || url.isEmpty) return fallback;
    return Image.network(
      url,
      width: 70,
      height: 70,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : Container(
              color: B.yellow50,
              alignment: Alignment.center,
              child: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: B.warnInk)),
            ),
    );
  }

  Widget _buildAstrologerHomeContent() {
    return Scaffold(
      backgroundColor: B.bg,
      drawer: _buildAstrologerDrawer(),
      body: _isLoadingDashboard
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : RefreshIndicator(
              onRefresh: _onRefresh,
              color: B.red,
              child: SafeArea(
                bottom: false,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    _buildWelcomeSection(),
                    const SizedBox(height: 14),
                    _buildOnlineStatusSection(),
                    const SizedBox(height: 14),
                    _buildStatsSection(),
                    const SizedBox(height: 22),
                    _buildQuickActionsSection(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildAstrologerDrawer() {
    void go(VoidCallback f) {
      Navigator.pop(context);
      f();
    }

    final contact = _currentUser?.email?.isNotEmpty == true ? _currentUser!.email! : (_currentUser?.phone ?? '');
    return Drawer(
      backgroundColor: B.bg,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: B.yellow,
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 24, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(color: B.surface, shape: BoxShape.circle),
                  child: ClipOval(child: _buildProfileImage()),
                ),
                const SizedBox(height: 12),
                Text(_currentUser?.name ?? 'Astrologer',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: B.ink)),
                if (contact.isNotEmpty)
                  Text(contact, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: B.ink2)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          AmRow(icon: Icons.home_outlined, title: 'Home', onTap: () => Navigator.pop(context)),
          AmRow(icon: Icons.chat_bubble_outline, title: 'Consultations', onTap: () => go(() => setState(() => _selectedBottomNavIndex = 1))),
          AmRow(icon: Icons.account_balance_wallet_outlined, title: 'Wallet', onTap: () => go(() => setState(() => _selectedBottomNavIndex = 2))),
          AmRow(icon: Icons.help_outline, title: 'Help', onTap: () => go(_openHelp)),
        ],
      ),
    );
  }

  // Astrologer Dashboard Components
  Widget _buildWelcomeSection() {
    final h = DateTime.now().hour;
    final greeting = h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
    final online = _currentUser?.isOnline == true;
    return Row(
      children: [
        Builder(
          builder: (ctx) => Semantics(
            button: true,
            label: 'Menu',
            child: GestureDetector(
              onTap: () => Scaffold.of(ctx).openDrawer(),
              child: Stack(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(color: B.yellow, shape: BoxShape.circle),
                    child: ClipOval(child: _buildProfileImage()),
                  ),
                  if (online)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(color: B.success, shape: BoxShape.circle, border: Border.all(color: B.bg, width: 2)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting, style: const TextStyle(fontSize: 12, color: B.mute)),
              Text(_currentUser?.name ?? 'Astrologer',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: B.ink)),
            ],
          ),
        ),
        _roundIcon(Icons.help_outline, 'Help', _openHelp),
        const SizedBox(width: 8),
        _roundIcon(Icons.notifications_outlined, 'Notifications', _openNotifications),
      ],
    );
  }

  Widget _roundIcon(IconData icon, String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: Material(
      color: B.surface,
      shape: const CircleBorder(),
      elevation: 0,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: B.sh1),
          child: Icon(icon, size: 20, color: B.ink),
        ),
      ),
    ),
  );

  /// Yellow card: online switch first thing on screen
  Widget _buildOnlineStatusSection() {
    final online = _currentUser?.isOnline == true;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: B.yellow, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: online ? B.success : B.faint,
              shape: BoxShape.circle,
              boxShadow: online ? [BoxShadow(color: B.success.withValues(alpha: 0.18), spreadRadius: 6)] : null,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(online ? 'You are online' : 'You are offline',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
                Text(online ? 'Customers can call and chat with you' : 'Go online to receive consultations',
                    style: TextStyle(fontSize: 12, color: B.ink.withValues(alpha: 0.75))),
              ],
            ),
          ),
          _isOnlineToggleLoading
              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: B.ink))
              : Switch(
                  value: online,
                  onChanged: (value) => _toggleOnlineStatus(),
                  activeThumbColor: Colors.white,
                  activeTrackColor: B.success,
                  inactiveThumbColor: Colors.white,
                  inactiveTrackColor: B.ink.withValues(alpha: 0.25),
                  trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                ),
        ],
      ),
    );
  }

  Widget _buildStatsSection() {
    final wallet = _walletService.loaded ? _walletService.currentBalance : (_currentUser?.walletBalance ?? 0);
    final rating = _currentUser?.rating;
    final stats = [
      ('Today', rupees(_todaysEarnings)),
      ('Sessions today', '$_todaysConsultations'),
      ('Rating', rating != null && rating > 0 ? '${rating.toStringAsFixed(1)} ★' : 'New'),
      ('Total earnings', rupees(_totalEarnings)),
      ('Wallet', rupees(wallet)),
      ('All sessions', '$_totalConsultations'),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 2.3 / (MediaQuery.textScalerOf(context).scale(100) / 100),
      children: [for (final (label, value) in stats) _buildStatCard(label, value)],
    );
  }

  Widget _buildStatCard(String label, String value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: B.card(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: B.mute)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: B.ink)),
        ),
      ],
    ),
  );

  Widget _buildQuickActionsSection() {
    return AmGroup(
      header: 'Quick actions',
      children: [
        AmRow(
          icon: AmTopic.chat.$1,
          iconTone: AmTopic.chat.$2,
          title: 'Consultations',
          subtitle: 'Manage your consultations',
          onTap: () => setState(() => _selectedBottomNavIndex = 1),
        ),
        AmRow(
          icon: AmTopic.bookings.$1,
          iconTone: AmTopic.bookings.$2,
          title: 'Bookings',
          subtitle: 'Price plan consultations assigned to you',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AstrologerBookingsScreen()),
          ),
        ),
        AmRow(
          icon: AmTopic.wallet.$1,
          iconTone: AmTopic.wallet.$2,
          title: 'Wallet',
          subtitle: 'Check your wallet and earnings',
          onTap: () => setState(() => _selectedBottomNavIndex = 2),
        ),
        AmRow(
          icon: Icons.person_outline,
          title: 'Edit profile',
          subtitle: 'Update your profile',
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen()));
            if (mounted) await _loadUserData();
          },
        ),
      ],
    );
  }

  Future<void> _toggleOnlineStatus() async {
    if (_authService.authToken == null) return;

    setState(() {
      _isOnlineToggleLoading = true;
    });

    try {
      final currentStatus = _currentUser?.isOnline ?? false;
      final newStatus = !currentStatus;

      // API call to toggle online status in database
      final result = await _userApiService.updateAstrologerOnlineStatus(newStatus);
      if (!mounted) return;
      setState(() => _isOnlineToggleLoading = false);
      if (result['success'] == true) {
        _currentUser = _currentUser?.copyWith(isOnline: newStatus);
        // Also update AuthService so it persists across screen navigation
        _authService.updateOnlineStatus(newStatus);
        showAmToast(context, newStatus ? 'You are now online' : 'You are now offline', tone: AmTone.success);
      } else {
        showAmToast(context, result['message'] ?? 'Could not update your status. Please try again.', tone: AmTone.danger);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isOnlineToggleLoading = false);
      showAmToast(context, 'Could not update your status. Please try again.', tone: AmTone.danger);
    }
  }

  void _navigateToAstrologerDetails(Astrologer astrologer) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AstrologerDetailsScreen(astrologer: astrologer),
      ),
    );
  }

  /// Handle incoming message notifications
  void _handleIncomingMessageNotification(Map<String, dynamic> data) {
    if (!mounted) return;

    // Show snackbar for new message when app is in foreground
    showAmToast(context, 'New message from ${data['sender_name'] ?? 'someone'}',
        actionLabel: 'View', onAction: () => setState(() => _selectedBottomNavIndex = _chatTab));
  }

  /// Chat tab index: 1 for astrologers (their tab 2 is Wallet), 2 for customers
  int get _chatTab => _currentUser?.isAstrologer == true ? 1 : 2;

  void _handleNotificationTapped(Map<String, dynamic> data) {
    if (!mounted) return;

    final type = data['type'] as String?;

    switch (type) {
      case 'incoming_call':
        _showIncomingCallDialog(data);
        break;
      case 'new_message':
      case 'chat_accepted':
        // Open that conversation; without a session id fall back to the Chat tab
        final sessionId = data['session_id']?.toString();
        if (sessionId != null && sessionId.isNotEmpty) {
          _navigateToChatScreen(sessionId);
        } else {
          setState(() => _selectedBottomNavIndex = _chatTab);
        }
        break;
      case 'call_ended':
      case 'call_missed':
        Navigator.of(context).push(MaterialPageRoute(builder: (context) => const HistoryScreen()));
        break;
    }
  }
}
