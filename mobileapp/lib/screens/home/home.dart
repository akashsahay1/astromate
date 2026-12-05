import '../profile/profile_completion_wizard.dart';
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
import '../../models/enums.dart';
import '../../config/config.dart';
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
  StreamSubscription<Map<String, dynamic>>? _callAnsweredSubscription;
  StreamSubscription<Map<String, dynamic>>? _callRejectedSubscription;
  StreamSubscription<Map<String, dynamic>>? _callEndedSubscription;

  // Stream subscriptions for chat events
  StreamSubscription<Map<String, dynamic>>? _incomingChatSubscription;
  StreamSubscription<Map<String, dynamic>>? _chatAcceptedSubscription;
  StreamSubscription<Map<String, dynamic>>? _chatRejectedSubscription;

  app_user.User? _currentUser;
  List<Astrologer> _featuredAstrologers = [];
  List<Product> _featuredProducts = [];
  // Home site-content sections (null = loading; a failed load becomes empty and the section hides)
  List<PujaService>? _plans, _pujas, _mantras;
  List<BlogPost>? _blogs;

  bool _isLoading = true;
  bool _isLoadingAstrologers = true;
  int _selectedBottomNavIndex = 0;

  // Track if IncomingCallScreen is showing (to prevent CallKit race condition)
  bool _isIncomingCallScreenShowing = false;

  // Track session ID being handled by Flutter UI (to prevent CallKit from rejecting it)
  String? _activeIncomingSessionId;

  // Track if a call is being accepted (to prevent declined callback from rejecting)
  bool _isAcceptingCall = false;

  // Astrologer-specific data
  bool _isLoadingDashboard = true;
  bool _isOnlineToggleLoading = false;
  int _todaysConsultations = 0;
  int _totalConsultations = 0;
  double _todaysEarnings = 0.0;
  double _totalEarnings = 0.0;

  // Track if pending verification dialog has been shown this session
  bool _hasPendingVerificationDialogShown = false;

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
    _callAnsweredSubscription?.cancel();
    _callRejectedSubscription?.cancel();
    _callEndedSubscription?.cancel();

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
        onCallNotification: (data) {
          debugPrint('📞 Call notification received: $data');
          // Set session ID IMMEDIATELY to prevent CallKit race condition
          _activeIncomingSessionId = data['session_id']?.toString();
          debugPrint('📞 Tracking incoming session: $_activeIncomingSessionId');
          _handleIncomingCallNotification(data);
        },
        onCallAnswered: (data) {
          // User answered call from native CallKit UI (locked screen)
          debugPrint('📞 Call answered via CallKit: $data');
          _handleCallKitAccepted(data);
        },
        onCallDeclined: (data) {
          // User declined call from native CallKit UI (locked screen)
          debugPrint('📞 Call declined via CallKit: $data');
          _handleCallKitDeclined(data);
        },
        onMessageNotification: (data) {
          debugPrint('💬 Message notification received: $data');
          _handleIncomingMessageNotification(data);
        },
        onNotificationTapped: (data) {
          debugPrint('👆 Notification tapped: $data');
          _handleNotificationTapped(data);
        },
        onIncomingChatNotification: (data) {
          debugPrint('💬 Incoming chat notification received via FCM: $data');
          _showIncomingChatDialog(data);
        },
      );

      debugPrint('✅ Notification service initialized successfully');
    } catch (e) {
      debugPrint('❌ Failed to initialize notifications: $e');
    }
  }

  /// Handle when user accepts call from native CallKit UI (locked screen)
  void _handleCallKitAccepted(Map<String, dynamic> data) async {
    debugPrint('📞 CallKit accepted - raw data: $data');

    // Mark that we're accepting a call (prevents declined callback from rejecting)
    _isAcceptingCall = true;
    _activeIncomingSessionId = data['session_id']?.toString();
    debugPrint('📞 Marked call as being accepted: $_activeIncomingSessionId');

    // iPhone: keep the native call open while talking; with the screen locked the mic only works
    // while CallKit has an active call (the call screen ends it). Android: close its ringing UI.
    final sid = data['session_id']?.toString() ?? '';
    if (Platform.isIOS && sid.isNotEmpty) {
      await NotificationService.markCallConnected(callUuid(sid));
    } else {
      await _notificationService.endCallKit();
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

    debugPrint('📞 CallKit accepted - normalized data: $normalizedData');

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
    debugPrint('📞 CallKit declined callback received');
    debugPrint('📞 Session from callback: $sessionId');
    debugPrint('📞 Active incoming session: $_activeIncomingSessionId');
    debugPrint('📞 IncomingCallScreen showing: $_isIncomingCallScreenShowing');
    debugPrint('📞 Is accepting call: $_isAcceptingCall');

    // End the CallKit notification first
    await _notificationService.endCallKit();

    // If we're in the process of accepting the call, ignore the decline callback
    // This happens because endCallKit() triggers the declined callback
    if (_isAcceptingCall) {
      debugPrint('⚠️ Call is being accepted - ignoring CallKit decline callback');
      _isAcceptingCall = false; // Reset the flag
      return;
    }

    // If this is the same session we're tracking (regardless of how it was set), don't reject
    if (sessionId != null && _activeIncomingSessionId != null && sessionId == _activeIncomingSessionId) {
      debugPrint('⚠️ Session $sessionId matches active session - ignoring CallKit decline');
      return;
    }

    // Also check the screen flag as backup
    if (_isIncomingCallScreenShowing) {
      debugPrint('⚠️ IncomingCallScreen is showing - ignoring CallKit decline');
      return;
    }

    // Only send reject if this session is NOT being handled by Flutter UI
    // This happens when app is in background/killed and user ACTUALLY declines from CallKit
    if (sessionId != null && sessionId.isNotEmpty) {
      debugPrint('📞 Sending reject_call from CallKit decline - user explicitly declined');
      await _socketService.rejectCallSession(sessionId, reason: 'declined');
    }
  }

  Future<void> _loadData() async {
    try {
      // First load user data to determine user type
      await _loadUserData();

      debugPrint(
        '📱 User loaded: ${_currentUser?.name}, isAstrologer: ${_currentUser?.isAstrologer}',
      );

      // Initialize Socket.IO connection after user is loaded
      _initializeSocketConnection();

      // Initialize wallet service for all users (but don't load balance for display)
      // await _walletService.initialize(); // Removed to prevent 404 errors on home screen

      // Then load type-specific data
      if (_currentUser?.isAstrologer == true) {
        await _loadAstrologerDashboard();
      } else {
        await Future.wait([
          _loadFeaturedAstrologers(),
          _loadFeaturedProducts(),
          _loadSiteContent(),
        ]);
      }

      // Check if we need to show profile complete popup
      _checkAndShowProfileCompletePopup();
    } catch (e) {
      debugPrint('❌ Error in _loadData: $e');
      // Ensure loading states are turned off even if there's an error
      setState(() {
        _isLoading = false;
        _isLoadingDashboard = false;
        _isLoadingAstrologers = false;
      });
    }
  }

  Future<void> _onRefresh() async {
    try {
      // Reload user-specific data based on user type
      if (_currentUser?.isAstrologer == true) {
        await _loadAstrologerDashboard();
      } else {
        // Reload all customer data in parallel
        await Future.wait([
          _loadFeaturedAstrologers(),
          _loadFeaturedProducts(),
          _loadSiteContent(),
        ]);
      }
    } catch (e) {
      debugPrint('❌ Error refreshing data: $e');
    }
  }

  Future<void> _loadUserData() async {
    try {
      // Refresh user data from server to get latest profile image, email, etc.
      await _authService.refreshCurrentUser();
      _currentUser = _authService.currentUser;
      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      // Fallback to cached user if refresh fails
      _currentUser = _authService.currentUser;
      setState(() {
        _isLoading = false;
      });
    }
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

  // Method to refresh user data - can be called when returning from profile screen
  Future<void> refreshUserData() async {
    await _loadUserData();
  }

  // Initialize Socket.IO connection for real-time features
  Future<void> _initializeSocketConnection() async {
    try {
      if (_currentUser != null) {
        debugPrint('🔌 Initializing Socket.IO connection...');
        await _socketService.connect();

        // Setup incoming call listeners
        _setupCallListeners();

        debugPrint('✅ Socket.IO connection initialized');
      }
    } catch (e) {
      debugPrint('❌ Failed to initialize Socket.IO: $e');
    }
  }

  // Setup listeners for incoming calls, chats, and messages
  void _setupCallListeners() {
    // Cancel any existing call subscriptions first
    _incomingCallSubscription?.cancel();
    _callAnsweredSubscription?.cancel();
    _callRejectedSubscription?.cancel();
    _callEndedSubscription?.cancel();

    // Cancel any existing chat subscriptions first
    _incomingChatSubscription?.cancel();
    _chatAcceptedSubscription?.cancel();
    _chatRejectedSubscription?.cancel();

    // Listen for incoming calls via stream
    _incomingCallSubscription = _socketService.incomingCallStream.listen((data) {
      debugPrint('📞 Incoming call from stream: $data');

      // Support both snake_case and camelCase for backward compatibility
      final callerId = data['caller_id'] ?? data['callerId'];
      final currentUserId = _currentUser?.id;

      // Filter out incoming calls where we are the caller
      if (callerId != null && callerId == currentUserId) {
        debugPrint('📞 Ignoring incoming_call - we are the caller');
        return;
      }

      _showIncomingCallDialog(data);
    });

    // Listen for call answered via stream
    _callAnsweredSubscription = _socketService.callAnsweredStream.listen((data) {
      debugPrint('✅ Call answered from stream: $data');
      // The CallService handles the state updates
    });

    // Listen for call rejected via stream
    _callRejectedSubscription = _socketService.callRejectedStream.listen((data) {
      debugPrint('❌ Call rejected from stream: $data');
      if (mounted) {
        final reason = data['reason'] ?? 'Call rejected';
        showAmToast(context, 'Call rejected: $reason', tone: AmTone.danger);
      }
    });

    // Listen for call ended via stream
    _callEndedSubscription = _socketService.callEndedStream.listen((data) {
      debugPrint('📴 Call ended from stream: $data');
    });

    // Listen for incoming chat requests (for astrologers) via stream
    _incomingChatSubscription = _socketService.incomingChatStream.listen((data) {
      debugPrint('💬 Incoming chat request from stream: $data');
      _showIncomingChatDialog(data);
    });

    // Listen for chat accepted (for customers) via stream
    _chatAcceptedSubscription = _socketService.chatAcceptedStream.listen((data) {
      debugPrint('✅ Chat accepted from stream: $data');
      // Customers only: the expert already opened the chat from the accept screen
      if (mounted && !(_currentUser?.isAstrologer ?? false)) {
        final sessionId = data['sessionId'] as String?;
        // Clear any existing snackbars before navigating
        ScaffoldMessenger.of(context).clearSnackBars();
        // Navigate to chat screen
        if (sessionId != null) {
          _navigateToChatScreen(sessionId, data);
        }
      }
    });

    // Listen for chat rejected (for customers) via stream
    _chatRejectedSubscription = _socketService.chatRejectedStream.listen((data) {
      debugPrint('❌ Chat rejected from stream: $data');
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
      debugPrint('💬 Chat initiated: $data');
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
          _navigateToChatScreen(sessionId, chatData);
        }
      }
    });

    // Listen for chat errors - keep as raw listener since no stream exists
    _socketService.on('chat_error', (data) {
      debugPrint('❌ Chat error: $data');
      if (data is Map && mounted) {
        final error = data['error'] ?? 'Failed to start chat';
        showAmToast(context, error.toString(), tone: AmTone.danger);
      }
    });
  }

  // Navigate to chat screen after chat is accepted
  void _navigateToChatScreen(String sessionId, Map<String, dynamic> data) async {
    try {
      debugPrint('💬 Navigating to chat: sessionId=$sessionId');
      final chatService = getIt<ChatService>();
      await chatService.initialize();

      // Load the session
      await chatService.loadChatSessions();

      // Find the session and navigate
      final sessions = chatService.chatSessions;
      debugPrint('💬 Loaded ${sessions.length} sessions, looking for: $sessionId');
      for (final s in sessions) {
        debugPrint('💬   Session: id=${s.id}, status=${s.status}');
      }

      final session = sessions.firstWhere(
        (s) => s.id == sessionId,
        orElse: () => throw Exception('Session not found: $sessionId'),
      );

      if (mounted && ChatScreen.claim(session.id)) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => ChatScreen(chatSession: session),
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Failed to navigate to chat: $e');
    }
  }

  // Show incoming chat request dialog for astrologers
  void _showIncomingChatDialog(Map<String, dynamic> chatData) {
    if (!mounted) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => IncomingChatScreen(chatData: chatData),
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
    if (_isIncomingCallScreenShowing || sid == null || sid == _activeIncomingSessionId) return;
    if (!const {CallState.idle, CallState.ended, CallState.rejected, CallState.failed}.contains(getIt<WebRTCService>().callState)) return;

    // Set flags to prevent CallKit from rejecting
    _isIncomingCallScreenShowing = true;
    _activeIncomingSessionId = callData['session_id']?.toString();
    debugPrint('📞 Showing IncomingCallScreen for session: $_activeIncomingSessionId');

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => IncomingCallScreen(callData: callData),
        fullscreenDialog: true,
      ),
    ).then((_) {
      // Clear flags when IncomingCallScreen is closed
      debugPrint('📞 IncomingCallScreen closed, clearing session: $_activeIncomingSessionId');
      _isIncomingCallScreenShowing = false;
      _activeIncomingSessionId = null;
    });
  }

  // Method to refresh astrologer dashboard data
  Future<void> _loadAstrologerDashboard() async {
    debugPrint('📱 Loading astrologer dashboard...');

    try {
      // pick up admin approval / rejection without a re-login
      final fresh = await _authService.refreshCurrentUser();
      if (fresh != null && mounted) setState(() => _currentUser = fresh);
      final result = await _userApiService.getAstrologerDashboard();

      if (result['success'] == true) {
        setState(() {
          _todaysConsultations = result['today_consultations'] ?? 0;
          _totalConsultations = result['total_consultations'] ?? 0;
          _todaysEarnings = (result['today_earnings'] ?? 0.0).toDouble();
          _totalEarnings = (result['total_earnings'] ?? 0.0).toDouble();
          _isLoadingDashboard = false;
        });

        debugPrint('📱 Dashboard loaded: $_todaysConsultations today, $_totalConsultations total, ₹$_todaysEarnings today, ₹$_totalEarnings total');

        // Show pending verification dialog if profile is complete but not yet approved
        _showPendingVerificationDialog();
      } else {
        debugPrint('⚠️ Dashboard API returned success=false');
        setState(() {
          _isLoadingDashboard = false;
        });

        // Show pending verification dialog even on API failure
        _showPendingVerificationDialog();
      }
    } catch (e) {
      debugPrint('❌ Failed to load dashboard: $e');
      // Fall back to user data if API fails
      setState(() {
        _totalConsultations = _currentUser?.totalConsultations ?? 0;
        _totalEarnings = _currentUser?.totalEarnings ?? 0.0;
        _todaysConsultations = 0;
        _todaysEarnings = 0.0;
        _isLoadingDashboard = false;
      });

      // Show pending verification dialog even on error
      _showPendingVerificationDialog();
    }
  }

  Future<void> _loadFeaturedAstrologers() async {
    try {
      // All verified astrologers; the server puts the admin's featured one first, then online ones.
      // Home's big featured card picks the first ONLINE one (see CustomerHomeView._featured).
      final astrologersData = await _userApiService.getAvailableAstrologers(
        limit: 20,
        onlineOnly: false,
        featuredOnly: false,
      );

      final astrologersList = astrologersData['astrologers'] as List<dynamic>;

      setState(() {
        _featuredAstrologers = astrologersList
            .map((json) => Astrologer.fromJson(json))
            .toList();
        _isLoadingAstrologers = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingAstrologers = false;
      });
    }
  }

  /// Price plans, pujas, mantra jaap and blog posts for the home grids, loaded in parallel.
  Future<void> _loadSiteContent() async {
    Future<List<T>> safe<T>(Future<List<T>> f) => f.catchError((_) => <T>[]);
    final r = await Future.wait([
      safe(BookingsApi.services('consultation')),
      safe(BookingsApi.services('puja')),
      safe(BookingsApi.services('mantra')),
      safe(BookingsApi.blogPosts()),
    ]);
    if (!mounted) return;
    setState(() {
      _plans = r[0] as List<PujaService>;
      _pujas = r[1] as List<PujaService>;
      _mantras = r[2] as List<PujaService>;
      _blogs = r[3] as List<BlogPost>;
    });
  }

  Future<void> _loadFeaturedProducts() async {
    try {
      final products = await _userApiService.getFeaturedProducts(limit: 6);

      setState(() {
        _featuredProducts = products;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: AD.white,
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
            ? _buildConsultationsScreen()
            : _buildCallScreen();
      case 2:
        return _currentUser?.isAstrologer == true
            ? const WalletScreen()
            : _buildChatScreen();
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

  Widget _buildCallScreen() {
    return Scaffold(
      body: AstrologersCallScreen(
        userApiService: _userApiService,
        onAstrologerTap: _navigateToAstrologerDetails,
        onStartCall: _startCallWithAstrologer,
      ),
      floatingActionButton: ListenableBuilder(
        listenable: _callService,
        builder: (context, _) {
          if (_callService.hasActiveCallToReturn) {
            // Show "Return to Call" button when there's an active call
            return FloatingActionButton.extended(
              onPressed: _returnToActiveCall,
              icon: const Icon(Icons.phone, color: Colors.white),
              label: Text('Return to Call', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              backgroundColor: B.success,
            );
          } else {
            // Show "Call History" button when no active call
            return FloatingActionButton.extended(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) =>
                        const HistoryScreen(initialTabIndex: 1),
                  ),
                ); // Index 1 = Calls tab
              },
              icon: const Icon(Icons.history, color: Colors.white),
              label: Text('Call History', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              backgroundColor: B.red,
            );
          }
        },
      ),
    );
  }

  Widget _buildChatScreen() {
    return Scaffold(
      body: AstrologersChatScreen(
        userApiService: _userApiService,
        onAstrologerTap: _navigateToAstrologerDetails,
        onStartChat: _startChatWithAstrologer,
      ),
      floatingActionButton: ListenableBuilder(
        listenable: _callService,
        builder: (context, _) {
          if (_callService.hasActiveCallToReturn) {
            // Show "Return to Call" button when there's an active call
            return FloatingActionButton.extended(
              onPressed: _returnToActiveCall,
              icon: const Icon(Icons.phone, color: Colors.white),
              label: Text('Return to Call', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              backgroundColor: B.success,
            );
          } else {
            // Show "My Chats" button when no active call
            return FloatingActionButton.extended(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) =>
                        const HistoryScreen(initialTabIndex: 2),
                  ),
                ); // Index 2 = Chats tab
              },
              icon: const Icon(Icons.chat_bubble_outline, color: Colors.white),
              label: Text('My Chats', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              backgroundColor: B.red,
            );
          }
        },
      ),
    );
  }

  Widget _buildCustomerProfile() {
    return CustomerProfileView(
      user: _currentUser,
      walletBalance: _walletService.loaded ? _walletService.currentBalance : (_currentUser?.walletBalance ?? 0),
      onAddFund: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
      onEditProfile: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerEditProfileScreen()));
        if (mounted) await refreshUserData();
      },
      onOrders: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OrdersListScreen())),
      onHistory: _viewConsultationHistory,
      onBookings: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyBookingsScreen())),
      onDeleteAccount: () => confirmAndDeleteAccount(context),
      onLogout: () async {
        // Design: confirm before logging out
        final ok = await amConfirm(context, title: 'Log out?', message: 'You can log in again to come back.', confirm: 'Log out', icon: Icons.logout_rounded);
        if (ok) _handleLogout();
      },
    );
  }

  /// Astrologer Profile tab: summary card + grouped actions.
  Widget _buildProfileScreen() {
    Future<void> editProfile() async {
      await Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen()));
      // Always refresh user data when returning from profile screen
      if (mounted) await refreshUserData();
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
              decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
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

  Future<void> _handleLogout() async {
    try {
      await _authService.signOut();
      if (mounted) {
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil('/onboarding', (route) => false);
      }
    } catch (e) {
      // Handle logout error silently
    }
  }

  void _startChatWithAstrologer(Astrologer astrologer) async {
    // Check if user needs to update their name from "Guest"
    if (_currentUser?.name == 'Guest') {
      final updated = await _showUpdateNameDialog();
      if (!updated) return; // User cancelled or didn't update
    }

    // Check if astrologer is online and available for chats
    if (!astrologer.isOnline || !astrologer.isAvailable) {
      if (mounted) {
        showAmToast(context, '${astrologer.displayName} is currently ${!astrologer.isOnline ? 'offline' : 'unavailable'}. Try again later.', tone: AmTone.warn, duration: const Duration(seconds: 3));
      }
      return;
    }

    // Initialize wallet service if needed for chat balance check
    try {
      await _walletService.initialize();
    } catch (e) {
      debugPrint('⚠️ Wallet service initialization failed: $e');
      // Continue anyway, user might not need wallet features
    }

    // Check wallet balance for chat
    final hasSufficientBalance = _walletService.hasSufficientBalanceForChat(
      astrologer,
    );

    if (!hasSufficientBalance) {
      final message = _walletService.getInsufficientChatBalanceMessage(
        astrologer,
      );

      // Show insufficient balance dialog with recharge option
      final shouldRecharge = await _showInsufficientBalanceDialog(message);
      if (shouldRecharge == true && mounted) {
        // Navigate to wallet screen for recharge
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (context) => WalletScreen(topUpAmount: (_walletService.calculateMinimumChatAmount(astrologer) - _walletService.currentBalance).ceilToDouble())));
      }
      return;
    }

    try {
      // Initialize socket service if needed
      if (!_socketService.isConnected) {
        await _socketService.connect();
      }

      // Show waiting indicator
      if (mounted) {
        showAmToast(context, 'Requesting chat with ${astrologer.displayName}…', duration: const Duration(seconds: 5));
      }

      // Send chat initiation request via socket
      // The astrologer will receive an incoming_chat event
      // We'll receive chat_accepted or chat_rejected events (handled in _setupCallListeners)
      _socketService.emit('initiate_chat', {
        'astrologerId': astrologer.id,
      });

      debugPrint('💬 Chat request sent to ${astrologer.fullName} (${astrologer.id})');
    } catch (e) {
      if (mounted) {
        showAmToast(context, 'Failed to start chat: $e', tone: AmTone.danger);
      }
    }
  }

  void _startCallWithAstrologer(Astrologer astrologer) async {
    // Check if user needs to update their name from "Guest"
    if (_currentUser?.name == 'Guest') {
      final updated = await _showUpdateNameDialog();
      if (!updated) return; // User cancelled or didn't update
    }

    // Check if astrologer is online and available for calls
    if (!astrologer.isOnline || !astrologer.isAvailable) {
      if (mounted) {
        showAmToast(context, '${astrologer.displayName} is currently ${!astrologer.isOnline ? 'offline' : 'unavailable'}. Try again later.', tone: AmTone.warn, duration: const Duration(seconds: 3));
      }
      return;
    }

    try {
      // Show call type selection dialog
      final callType = await _showCallTypeDialog();
      if (callType == null) return; // User cancelled

      // Initialize wallet service if needed for call balance check
      try {
        await _walletService.initialize();
      } catch (e) {
        debugPrint('⚠️ Wallet service initialization failed: $e');
        // Continue anyway, user might not need wallet features
      }

      // Check wallet balance for selected call type
      final callTypeStr = callType == CallType.video ? 'video' : 'voice';
      final hasSufficientBalance = _walletService.hasSufficientBalanceForCall(
        astrologer,
        callTypeStr,
      );

      if (!hasSufficientBalance) {
        final message = _walletService.getInsufficientCallBalanceMessage(
          astrologer,
          callTypeStr,
        );

        // Show insufficient balance dialog with recharge option
        final shouldRecharge = await _showInsufficientBalanceDialog(message);
        if (shouldRecharge == true && mounted) {
          // Navigate to wallet screen for recharge
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (context) => WalletScreen(topUpAmount: (_walletService.calculateMinimumCallAmount(astrologer, callTypeStr) - _walletService.currentBalance).ceilToDouble())));
        }
        return;
      }

      // Show brief loading message
      if (mounted) {
        showAmToast(context, 'Connecting to ${astrologer.displayName}…', duration: const Duration(seconds: 1));
      }

      // Basic validation - user should always be available at this point
      if (_currentUser == null) {
        throw Exception('User not authenticated. Please log in again.');
      }

      // Debug log the caller information
      debugPrint('📞 Initiating call with caller info:');
      debugPrint('   - userId: ${_currentUser!.id}');
      debugPrint('   - callerName: "${_currentUser!.name}"');
      debugPrint('   - astrologerId: ${astrologer.id}');
      debugPrint('   - callType: ${callType.name}');

      // Create call session via REST API and emit socket event through CallService
      // This ensures proper backend session creation and notification delivery
      final session = await _callService.startCallSession(astrologer.id, callType);

      debugPrint(
        '📞 Call session created with ${astrologer.fullName}, sessionId: ${session.id}',
      );

      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => ActiveCallScreen(
              callData: {
                'session_id': session.id,
                'call_type': callType == CallType.video ? 'video' : 'voice',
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
      }
    } catch (e) {
      debugPrint('❌ Failed to start call: $e');

      if (mounted) {
        showAmToast(context, 'Failed to start call: ${e.toString().replaceAll('Exception: ', '')}', tone: AmTone.danger, duration: const Duration(seconds: 3));
      }
    }
  }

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

  // Show dialog to select call type (voice or video)
  Future<bool> _showUpdateNameDialog() async {
    final nameController = TextEditingController();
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
              controller: nameController,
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

                final newName = nameController.text.trim();
                final navigator = Navigator.of(dialogContext);

                try {
                  // Update name via auth service
                  await _authService.updateUserProfile({'full_name': newName});
                  await _authService.refreshCurrentUser();

                  // Update local user state
                  setState(() {
                    _currentUser = _authService.currentUser;
                  });

                  if (mounted) {
                    showAmToast(context, 'Name updated to $newName', tone: AmTone.success);
                  }

                  navigator.pop(true);
                } catch (e) {
                  if (mounted) {
                    showAmToast(context, 'Could not update name: ${e.toString()}', tone: AmTone.danger);
                  }
                }
              },
            ),
            const SizedBox(height: 6),
            AmButton('Cancel', kind: AmButtonKind.text, onPressed: () => Navigator.of(dialogContext).pop(false)),
          ],
        ),
      ),
    );

    nameController.dispose();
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

  Widget _buildProfileImage() {
    // Use profile picture from user model (which now prioritizes social_profile_image)
    if (_currentUser?.profilePicture?.isNotEmpty == true) {
      debugPrint(
        '🖼️ Home: Loading profile image: ${_currentUser!.profilePicture}',
      );

      String imageUrl = _currentUser!.profilePicture!;

      // Handle server image URLs - construct full URL if needed for non-HTTP URLs
      if (!imageUrl.startsWith('http')) {
        final baseUrl = Config.baseUrlSync.replaceAll('/api', '');
        if (!imageUrl.startsWith('/')) {
          imageUrl = '/$imageUrl';
        }
        imageUrl = baseUrl + imageUrl;
        debugPrint('🔗 Home: Constructed image URL: $imageUrl');
      }

      return Image.network(
        imageUrl,
        width: 70,
        height: 70,
        fit: BoxFit.cover,
        headers: imageUrl.startsWith('http') ? null : {'Accept': 'image/*'},
        errorBuilder: (context, error, stackTrace) {
          debugPrint('❌ Home: Failed to load profile image: $error');
          return _buildFallbackAvatar();
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) {
            return child;
          }
          return _buildLoadingAvatar();
        },
      );
    }

    // No profile image available - show fallback avatar
    debugPrint('📷 Home: No profile image, showing fallback');
    return _buildFallbackAvatar();
  }

  Widget _buildFallbackAvatar() {
    return Container(
      width: 70,
      height: 70,
      color: Colors.white.withValues(alpha: 0.2),
      child: Center(
        child: Text(
          _currentUser?.name != null && _currentUser!.name.isNotEmpty
              ? _currentUser!.name.substring(0, 1).toUpperCase()
              : 'U',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildLoadingAvatar() {
    return Container(
      width: 70,
      height: 70,
      color: Colors.white.withValues(alpha: 0.2),
      child: const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      ),
    );
  }

  // Astrologer-specific screens

  /// Show pending verification dialog for astrologers who have completed their profile
  /// but are waiting for admin approval
  void _showPendingVerificationDialog() {
    if (_hasPendingVerificationDialogShown) return;
    if (_currentUser == null) return;
    if (!_currentUser!.isAstrologer) return;
    if (!_currentUser!.isProfileComplete) return;
    if (_currentUser!.isAdminVerified) return;

    _hasPendingVerificationDialogShown = true;

    // Show the dialog after the widget is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      showAmDialog(
        context,
        dismissible: false,
        icon: Icons.hourglass_top_rounded,
        tone: AmTone.warn,
        title: 'Verification pending',
        message: "Our team is reviewing your profile. We'll let you know once it's approved.",
        body: const AmNote('You can still update your profile while you wait.', icon: Icons.edit_note, tone: AmTone.neutral),
        primary: 'Continue',
      );
    });
  }

  /// Awaiting approval: profile submitted, admin hasn't verified yet
  Widget _buildPendingApprovalBanner() => const Padding(
    padding: EdgeInsets.only(bottom: 14),
    child: AmNote(
      'Awaiting approval. Our team is reviewing your profile. You can go online and take consultations once approved. Pull down to refresh.',
      icon: Icons.hourglass_top_rounded,
    ),
  );

  /// Rejected profile: reviewer's reason quoted, button opens the wizard
  Widget _buildRejectionBanner() => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: AmNote(
      '',
      icon: Icons.error_outline,
      tone: AmTone.danger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Changes needed', style: TextStyle(fontWeight: FontWeight.w700, color: B.red700)),
          const SizedBox(height: 2),
          Text('"${_currentUser?.rejectionReason ?? 'No reason provided'}"',
              style: const TextStyle(fontSize: 13, color: B.red700, height: 1.4)),
          const SizedBox(height: 10),
          AmButton('Update profile',
              small: true,
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileCompletionWizard()))),
        ],
      ),
    ),
  );

  Widget _buildProfileCompletionBanner() => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: AmNote(
      '',
      icon: Icons.person_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Complete your profile', style: TextStyle(fontWeight: FontWeight.w700, color: B.warnInk)),
          const SizedBox(height: 2),
          const Text('Add your professional details to get approved and start consultations',
              style: TextStyle(fontSize: 13, color: B.warnInk, height: 1.4)),
          const SizedBox(height: 10),
          // There is no '/profile' route; the wizard walks the astrologer through every missing step
          AmButton('Complete profile',
              small: true,
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileCompletionWizard()))),
        ],
      ),
    ),
  );

  Widget _buildAstrologerHomeContent() {
    return Scaffold(
      backgroundColor: B.bg,
      drawer: _buildAstrologerDrawer(),
      body: _isLoadingDashboard
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : RefreshIndicator(
              onRefresh: _loadAstrologerDashboard,
              color: B.red,
              child: SafeArea(
                bottom: false,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    _buildWelcomeSection(),
                    const SizedBox(height: 14),
                    if (_currentUser != null && !_currentUser!.isProfileComplete) _buildProfileCompletionBanner(),
                    if (_currentUser != null &&
                        _currentUser!.isProfileComplete &&
                        _currentUser!.verificationStatus == VerificationStatus.pending)
                      _buildPendingApprovalBanner(),
                    if (_currentUser != null &&
                        _currentUser!.verificationStatus == VerificationStatus.rejected &&
                        _currentUser!.rejectionReason != null)
                      _buildRejectionBanner(),
                    _buildOnlineStatusSection(),
                    const SizedBox(height: 14),
                    _buildStatsSection(),
                    const SizedBox(height: 22),
                    _buildQuickActionsSection(),
                    const SizedBox(height: 22),
                    _buildRecentActivitySection(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildConsultationsScreen() {
    return const AstrologerConsultationsScreen();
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
      ('Today', '₹${_todaysEarnings.toStringAsFixed(0)}'),
      ('Sessions today', '$_todaysConsultations'),
      ('Rating', rating != null && rating > 0 ? '${rating.toStringAsFixed(1)} ★' : 'New'),
      ('Total earnings', '₹${_totalEarnings.toStringAsFixed(0)}'),
      ('Wallet', '₹${wallet.toStringAsFixed(0)}'),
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
    decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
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
          icon: Icons.chat_bubble_outline,
          iconTone: AmTone.danger,
          title: 'Consultations',
          subtitle: 'Manage your consultations',
          onTap: () => setState(() => _selectedBottomNavIndex = 1),
        ),
        AmRow(
          icon: Icons.event_note_outlined,
          iconTone: AmTone.warn,
          title: 'Bookings',
          subtitle: 'Price plan consultations assigned to you',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => AstrologerBookingsScreen(name: _currentUser?.publicName ?? _currentUser?.name ?? '')),
          ),
        ),
        AmRow(
          icon: Icons.account_balance_wallet_outlined,
          iconTone: AmTone.success,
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
            if (mounted) await refreshUserData();
          },
        ),
      ],
    );
  }

  Widget _buildRecentActivitySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Recent', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            TextButton(
              onPressed: () => setState(() => _selectedBottomNavIndex = 1),
              style: TextButton.styleFrom(foregroundColor: B.red),
              child: const Text('All sessions', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
            ),
          ],
        ),
        Container(
          decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(18), boxShadow: B.sh1),
          child: const AmEmpty(
            icon: Icons.history,
            title: 'No recent activity',
            text: 'Your recent consultations will appear here',
          ),
        ),
      ],
    );
  }

  Future<void> _toggleOnlineStatus() async {
    final token = _authService.authToken;
    if (token == null) return;
    if (_currentUser?.verificationStatus != VerificationStatus.verified && !(_currentUser?.isOnline ?? false)) {
      showAmToast(context, _currentUser?.isProfileComplete == true ? 'You can go online once your profile is approved' : 'Complete your profile and get approved to go online');
      return;
    }

    setState(() {
      _isOnlineToggleLoading = true;
    });

    try {
      final currentStatus = _currentUser?.isOnline ?? false;
      final newStatus = !currentStatus;

      // API call to toggle online status in database
      final result = await _userApiService.updateAstrologerOnlineStatus(token, newStatus);

      if (result['success'] == true) {
        // Update local state
        _currentUser = _currentUser?.copyWith(isOnline: newStatus);

        // Also update AuthService so it persists across screen navigation
        _authService.updateOnlineStatus(newStatus);

        setState(() {
          _isOnlineToggleLoading = false;
        });

        if (mounted) {
          showAmToast(context, newStatus ? 'You are now online' : 'You are now offline', tone: AmTone.success);
        }
      } else {
        setState(() {
          _isOnlineToggleLoading = false;
        });

        if (mounted) {
          showAmToast(context, result['message'] ?? 'Failed to update status', tone: AmTone.danger);
        }
      }
    } catch (e) {
      setState(() {
        _isOnlineToggleLoading = false;
      });

      if (mounted) {
        showAmToast(context, 'Failed to update status: $e', tone: AmTone.danger);
      }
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

  /// Handle incoming call notifications
  void _handleIncomingCallNotification(Map<String, dynamic> data) => _showIncomingCallDialog(data);

  /// Handle incoming message notifications
  void _handleIncomingMessageNotification(Map<String, dynamic> data) {
    if (!mounted) return;

    // Show snackbar for new message when app is in foreground
    showAmToast(context, 'New message from ${data['sender_name'] ?? 'someone'}',
        actionLabel: 'View', onAction: () => setState(() => _selectedBottomNavIndex = 2)); // Chat tab
  }

  /// Handle notification taps
  void _handleNotificationTapped(Map<String, dynamic> data) {
    if (!mounted) return;

    final type = data['type'] as String?;

    switch (type) {
      case 'incoming_call':
        _handleIncomingCallNotification(data);
        break;
      case 'new_message':
      case 'chat_accepted':
        // Open that conversation; without a session id fall back to the Chat tab
        final sessionId = data['session_id']?.toString();
        if (sessionId != null && sessionId.isNotEmpty) {
          _navigateToChatScreen(sessionId, data);
        } else {
          setState(() => _selectedBottomNavIndex = 2);
        }
        break;
      case 'call_ended':
      case 'call_missed':
        // Navigate to call history
        setState(() {
          _selectedBottomNavIndex = 1; // Switch to call tab
        });
        break;
      default:
        debugPrint('Unknown notification type: $type');
    }
  }
}
