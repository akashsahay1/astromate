import '../profile/profile_completion_wizard.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../common/themes/app_colors.dart';
import '../../common/design/astro_design.dart';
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
import '../../common/themes/text_styles.dart';
import '../../common/constants/dimensions.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/user_api_service.dart';
import '../../services/service_locator.dart';
import '../../models/user.dart' as app_user;
import '../../models/astrologer.dart';
import '../../models/product.dart';
import '../../models/enums.dart';
import '../../config/config.dart';
import '../../common/widgets/astrologer_call_card.dart';
import '../../common/widgets/product_card.dart';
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
  bool _isLoadingProducts = true;
  int _selectedBottomNavIndex = 0;

  // Carousel state
  late PageController _carouselController;
  int _currentCarouselIndex = 0;
  final List<String> _carouselImages = [
    'assets/images/slide1.png',
    'assets/images/slide2.png',
    'assets/images/slide3.png',
    'assets/images/slide4.png',
  ];

  // Infinite scroll setup
  final int _infinitePageCount = 10000;
  late int _initialPage;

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

    // Initialize notifications
    _initializeNotifications();

    // Initialize carousel with infinite scroll
    _initialPage = (_infinitePageCount / 2).floor();
    _carouselController = PageController(initialPage: _initialPage);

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
    _socketService.off('chat_initiated');
    _socketService.off('chat_error');
    _socketService.disconnect();
    _carouselController.dispose();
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

    // End the CallKit notification since we're handling the call now
    await _notificationService.endCallKit();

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

    // Navigate to the active call screen
    if (mounted) {
      Navigator.of(context).push(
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
        _isLoadingProducts = false;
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
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle,
                  color: AppColors.success,
                  size: 56,
                ),
                const SizedBox(height: 16),
                Text(
                  'Profile complete!',
                  style: AppTextStyles.heading4.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'You\'re all set to explore',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Close',
                      style: AppTextStyles.bodyLarge.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Call rejected: $reason'),
            backgroundColor: AppColors.error,
          ),
        );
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
      if (mounted) {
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$astrologerName declined your chat request'),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 4),
          ),
        );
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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Waiting for $astrologerName to accept...'),
              backgroundColor: AppColors.info,
              duration: const Duration(seconds: 30),
            ),
          );
        } else if (status == 'active' && sessionId != null) {
          // Session already exists and is active - navigate directly to chat
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Resuming existing chat session...'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
          _navigateToChatScreen(sessionId, chatData);
        }
      }
    });

    // Listen for chat errors - keep as raw listener since no stream exists
    _socketService.on('chat_error', (data) {
      debugPrint('❌ Chat error: $data');
      if (data is Map && mounted) {
        final error = data['error'] ?? 'Failed to start chat';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString()),
            backgroundColor: AppColors.error,
          ),
        );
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

      if (mounted) {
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
      final astrologersData = await _userApiService.getAvailableAstrologers(
        limit: 20,
        onlineOnly: false,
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
        _isLoadingProducts = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingProducts = false;
      });
    }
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
      walletBalance: _walletService.currentBalance > 0 ? _walletService.currentBalance : (_currentUser?.walletBalance ?? 0),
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
      onWallet: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
      onStore: _viewAllProducts,
      onCart: _openCart,
      onProfile: () => setState(() => _selectedBottomNavIndex = 4),
      onSupport: _openHelp,
      onHoroscope: _viewFullHoroscope,
      onProduct: _viewProduct,
      onTool: _openTool,
      onPuja: (type) => Navigator.push(context, MaterialPageRoute(builder: (_) => PujaServicesScreen(initialType: type))),
    );
  }

  PreferredSizeWidget _buildNewAppBar() {
    return AppBar(
      backgroundColor: AppColors.primary,
      elevation: 0,
      leading: Builder(
        builder: (context) => IconButton(tooltip: 'Menu', 
          icon: const Icon(Icons.menu, color: AppColors.white),
          onPressed: () => Scaffold.of(context).openDrawer(),
        ),
      ),
      title: Text(
        'Astromate',
        style: AppTextStyles.heading4.copyWith(color: AppColors.white),
      ),
      centerTitle: false,
      actions: [
        // Cart icon with badge
        GestureDetector(
          onTap: () {
            debugPrint(
              '🛒 Cart area tapped on home screen - navigating to cart',
            );
            _openCart();
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(tooltip: 'Cart', 
                icon: const Icon(
                  Icons.shopping_cart_outlined,
                  color: AppColors.white,
                ),
                onPressed: () {
                  debugPrint('🛒 Cart icon button tapped on home screen');
                  _openCart();
                },
              ),
              if (_cartService.totalItems > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: IgnorePointer(
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: AppColors.error,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          '${_cartService.totalItems}',
                          style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(tooltip: 'Wallet', 
          icon: const Icon(
            Icons.account_balance_wallet,
            color: AppColors.white,
          ),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const WalletScreen()),
            );
          },
        ),
      ],
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      child: Column(
        children: [
          Container(
            alignment: Alignment.center,
            width: double.infinity,
            height: 260,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.zero,
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Profile Picture with Google Image
                    Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.white, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ClipOval(child: _buildProfileImage()),
                    ),

                    const SizedBox(height: 16),

                    // User Name
                    Text(
                      _currentUser?.name ?? 'User',
                      style: AppTextStyles.heading5.copyWith(
                        color: AppColors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),

                    const SizedBox(height: 4),

                    // User Email or Phone (prefer email if available)
                    Text(
                      _currentUser?.email?.isNotEmpty == true
                        ? _currentUser!.email!
                        : (_currentUser?.phone ?? ''),
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.white.withValues(alpha: 0.9),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.home),
            title: const Text('Home', style: TextStyle(fontSize: 14.0)),
            onTap: () {
              Navigator.pop(context);
              setState(() {
                _selectedBottomNavIndex = 0;
              });
            },
          ),
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Profile', style: TextStyle(fontSize: 14.0)),
            onTap: () {
              Navigator.pop(context);
              setState(() {
                _selectedBottomNavIndex = 4; // Profile is index 4 for customers
              });
            },
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet),
            title: const Text('Wallet', style: TextStyle(fontSize: 14.0)),
            onTap: () {
              Navigator.pop(context);
              setState(() {
                _selectedBottomNavIndex = 3; // Wallet is index 3 for customers
              });
            },
          ),
          // Only show My Orders for customers (not astrologers)
          if (_currentUser?.isCustomer == true)
            ListTile(
              leading: const Icon(Icons.shopping_bag),
              title: const Text('My Orders', style: TextStyle(fontSize: 14.0)),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const OrdersListScreen(),
                  ),
                );
              },
            ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('History', style: TextStyle(fontSize: 14.0)),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const HistoryScreen()),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.help),
            title: const Text('Help', style: TextStyle(fontSize: 14.0)),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const HelpScreen()),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeCard() {
    final greeting = _getGreeting();
    final firstName = _currentUser?.name.split(' ').first ?? 'User';

    return Container(
      margin: const EdgeInsets.fromLTRB(
        Dimensions.paddingMd,
        Dimensions.paddingLg,
        Dimensions.paddingMd,
        0,
      ),
      padding: const EdgeInsets.all(Dimensions.paddingLg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primary.withValues(alpha: 0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(Dimensions.radiusLg),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.white.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Welcome, $firstName!',
                  style: AppTextStyles.heading5.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Discover your destiny with expert astrologers',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.white.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.star, color: AppColors.white, size: 32),
          ),
        ],
      ),
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return 'Good Morning';
    } else if (hour < 17) {
      return 'Good Afternoon';
    } else {
      return 'Good Evening';
    }
  }

  Widget _buildImageCarousel() {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        Dimensions.paddingMd,
        Dimensions.paddingLg,
        Dimensions.paddingMd,
        Dimensions.paddingLg,
      ),
      child: Column(
        children: [
          // Carousel
          SizedBox(
            height: 150,
            child: PageView.builder(
              controller: _carouselController,
              onPageChanged: (index) {
                setState(() {
                  _currentCarouselIndex = index % _carouselImages.length;
                });
              },
              itemCount: _infinitePageCount,
              itemBuilder: (context, index) {
                final imageIndex = index % _carouselImages.length;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Dimensions.radiusLg),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.1),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Dimensions.radiusLg),
                    child: Image.asset(
                      _carouselImages[imageIndex],
                      fit: BoxFit.cover,
                      width: double.infinity,
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: Dimensions.spacingMd),

          // Pagination dots
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: _carouselImages.asMap().entries.map((entry) {
              int index = entry.key;
              return GestureDetector(
                onTap: () {
                  final currentPage =
                      _carouselController.page?.round() ?? _initialPage;
                  final currentImageIndex =
                      currentPage % _carouselImages.length;
                  final targetPage = currentPage + (index - currentImageIndex);

                  _carouselController.animateToPage(
                    targetPage,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.ease,
                  );
                },
                child: Container(
                  width: _currentCarouselIndex == index ? 12 : 8,
                  height: _currentCarouselIndex == index ? 12 : 8,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _currentCarouselIndex == index
                        ? AppColors.primary
                        : AppColors.primary.withValues(alpha: 0.3),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildFeaturedAstrologers() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingMd),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Featured Astrologers',
                style: AppTextStyles.heading5.copyWith(
                  color: AppColors.textPrimaryLight,
                ),
              ),
              TextButton(
                onPressed: _viewAllAstrologers,
                child: Text(
                  'View All',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Dimensions.spacingMd),
        _isLoadingAstrologers
            ? const Padding(
                padding: EdgeInsets.all(Dimensions.paddingLg),
                child: Center(child: CircularProgressIndicator()),
              )
            : _featuredAstrologers.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(Dimensions.paddingLg),
                child: Center(
                  child: Text(
                    'No astrologers available at the moment',
                    style: TextStyle(color: AppColors.textSecondaryLight),
                  ),
                ),
              )
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: Dimensions.paddingMd,
                ),
                itemCount: _featuredAstrologers.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: Dimensions.spacingMd),
                itemBuilder: (context, index) => AstrologerCallCard(
                  astrologer: _featuredAstrologers[index],
                  onTap: () =>
                      _navigateToAstrologerDetails(_featuredAstrologers[index]),
                  onStartCall: () =>
                      _startCallWithAstrologer(_featuredAstrologers[index]),
                ),
              ),
      ],
    );
  }

  Widget _buildFeaturedProducts() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingMd),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Featured Products',
                style: AppTextStyles.heading5.copyWith(
                  color: AppColors.textPrimaryLight,
                ),
              ),
              TextButton(
                onPressed: _viewAllProducts,
                child: Text(
                  'View All',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Dimensions.spacingMd),
        _isLoadingProducts
            ? const Padding(
                padding: EdgeInsets.all(Dimensions.paddingLg),
                child: Center(child: CircularProgressIndicator()),
              )
            : _featuredProducts.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(Dimensions.paddingLg),
                child: Center(
                  child: Text(
                    'No products available at the moment',
                    style: TextStyle(color: AppColors.textSecondaryLight),
                  ),
                ),
              )
            : SizedBox(
                height: 310,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Dimensions.paddingMd,
                  ),
                  itemCount: _featuredProducts.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: Dimensions.spacingMd),
                  itemBuilder: (context, index) => SizedBox(
                    width: 200,
                    child: ProductCard(
                      product: _featuredProducts[index],
                      onTap: () => _viewProduct(_featuredProducts[index]),
                      isGridView: true,
                      isHorizontalScroll: true,
                    ),
                  ),
                ),
              ),
      ],
    );
  }

  Widget _buildHoroscopeSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Daily Horoscope',
                style: AppTextStyles.heading5.copyWith(
                  color: AppColors.textPrimaryLight,
                ),
              ),
              TextButton(
                onPressed: _viewFullHoroscope,
                child: Text(
                  'View All',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Dimensions.spacingMd),
          Container(
            padding: const EdgeInsets.all(Dimensions.paddingLg),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.warning.withValues(alpha: 0.1),
                  AppColors.primary.withValues(alpha: 0.1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(Dimensions.radiusMd),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(Dimensions.paddingSm),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.star_outline,
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: Dimensions.spacingMd),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Today\'s Fortune',
                          style: AppTextStyles.bodyLarge.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimaryLight,
                          ),
                        ),
                        Text(
                          'Aries - ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondaryLight,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: Dimensions.spacingMd),
                Text(
                  'Today brings opportunities for growth and positive changes. Trust your intuition and take calculated risks.',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimaryLight,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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
              icon: const Icon(Icons.phone, color: AppColors.white),
              label: Text(
                'Return to Call',
                style: AppTextStyles.buttonMedium.copyWith(
                  color: AppColors.white,
                ),
              ),
              backgroundColor: AppColors.success,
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
              icon: const Icon(Icons.history, color: AppColors.white),
              label: Text(
                'Call History',
                style: AppTextStyles.buttonMedium.copyWith(
                  color: AppColors.white,
                ),
              ),
              backgroundColor: AppColors.primary,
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
              icon: const Icon(Icons.phone, color: AppColors.white),
              label: Text(
                'Return to Call',
                style: AppTextStyles.buttonMedium.copyWith(
                  color: AppColors.white,
                ),
              ),
              backgroundColor: AppColors.success,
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
              icon: const Icon(
                Icons.chat_bubble_outline,
                color: AppColors.white,
              ),
              label: Text(
                'My Chats',
                style: AppTextStyles.buttonMedium.copyWith(
                  color: AppColors.white,
                ),
              ),
              backgroundColor: AppColors.primary,
            );
          }
        },
      ),
    );
  }

  Widget _buildCustomerProfile() {
    return CustomerProfileView(
      user: _currentUser,
      walletBalance: _walletService.currentBalance > 0 ? _walletService.currentBalance : (_currentUser?.walletBalance ?? 0),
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
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Log out?'),
            content: const Text('You can log in again to come back.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Logout', style: TextStyle(color: Color(0xFFB3261E)))),
            ],
          ),
        );
        if (ok == true) _handleLogout();
      },
    );
  }

  Widget _buildProfileScreen() {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Profile',
          style: AppTextStyles.heading4.copyWith(color: AppColors.white),
        ),
        backgroundColor: AppColors.primary,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(tooltip: 'Edit profile', 
            icon: const Icon(Icons.edit, color: AppColors.white),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ProfileScreen()),
              );
              // Always refresh user data when returning from profile screen
              if (mounted) {
                await refreshUserData();
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              // Profile Summary Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Profile Image
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primary, width: 3),
                      ),
                      child: ClipOval(child: _buildProfileImage()),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _currentUser?.name ?? 'User',
                      style: AppTextStyles.heading5.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimaryLight,
                      ),
                    ),
                    const SizedBox(height: 4),
                    // User Email or Phone (prefer email if available)
                    Text(
                      _currentUser?.email?.isNotEmpty == true
                        ? _currentUser!.email!
                        : (_currentUser?.phone ?? ''),
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.textSecondaryLight,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildProfileStat(
                      'Member Since',
                      _currentUser?.createdAt != null
                          ? '${DateTime.now().difference(_currentUser!.createdAt).inDays} days'
                          : 'N/A',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Quick Actions
              _buildQuickActionsList(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileStat(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: AppTextStyles.bodyLarge.copyWith(
            fontWeight: FontWeight.bold,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondaryLight,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionsList() {
    final actions = <Map<String, dynamic>>[
      {
        'icon': Icons.edit,
        'title': 'Edit Profile',
        'subtitle': 'Update your personal information',
        'onTap': () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const ProfileScreen()),
          );
          // Always refresh user data when returning from profile screen
          if (mounted) {
            await refreshUserData();
          }
        },
      },
      {
        'icon': Icons.account_balance_wallet,
        'title': 'Wallet',
        'subtitle': 'Manage your wallet and transactions',
        'onTap': () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const WalletScreen()),
          );
        },
      },
      // Only show My Orders for customers (astrologers don't buy products)
      if (_currentUser?.isCustomer == true)
        {
          'icon': Icons.shopping_bag,
          'title': 'My Orders',
          'subtitle': 'View your order history',
          'onTap': () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const OrdersListScreen()),
            );
          },
        },
      {
        'icon': Icons.history,
        'title': 'History',
        'subtitle': 'View your past consultations',
        'onTap': _viewConsultationHistory,
      },
      {
        'icon': Icons.logout,
        'title': 'Logout',
        'subtitle': 'Sign out of your account',
        'onTap': _handleLogout,
        'isDestructive': true,
      },
      {
        'title': 'Delete account',
        'subtitle': 'Permanently remove your account',
        'icon': Icons.delete_forever_outlined,
        'onTap': () => confirmAndDeleteAccount(context),
        'isDestructive': true,
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Actions',
          style: AppTextStyles.heading6.copyWith(
            color: AppColors.textPrimaryLight,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        ...actions.map((action) => _buildQuickActionItem(action)),
      ],
    );
  }

  Widget _buildQuickActionItem(Map<String, dynamic> action) {
    final isDestructive = action['isDestructive'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        elevation: 2,
        shadowColor: AppColors.black.withValues(alpha: 0.08),
        child: InkWell(
          onTap: action['onTap'],
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isDestructive
                        ? AppColors.error.withValues(alpha: 0.1)
                        : AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    action['icon'],
                    color: isDestructive ? AppColors.error : AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        action['title'],
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isDestructive
                              ? AppColors.error
                              : AppColors.textPrimaryLight,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        action['subtitle'],
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios,
                  size: 16,
                  color: AppColors.textSecondaryLight,
                ),
              ],
            ),
          ),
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

  void _viewAllAstrologers() {
    setState(() {
      _selectedBottomNavIndex = 1; // Switch to Call tab
    });
  }

  void _viewFullHoroscope() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const HoroscopeScreen()));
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${astrologer.displayName} is currently ${!astrologer.isOnline ? 'offline' : 'unavailable'}. Please try again later.',
            ),
            backgroundColor: AppColors.warning,
            duration: const Duration(seconds: 3),
          ),
        );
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
        ).push(MaterialPageRoute(builder: (context) => const WalletScreen()));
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Requesting chat with ${astrologer.displayName}...'),
            backgroundColor: AppColors.info,
            duration: const Duration(seconds: 5),
          ),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to start chat: $e'),
            backgroundColor: AppColors.error,
          ),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${astrologer.displayName} is currently ${!astrologer.isOnline ? 'offline' : 'unavailable'}. Please try again later.',
            ),
            backgroundColor: AppColors.warning,
            duration: const Duration(seconds: 3),
          ),
        );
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
          ).push(MaterialPageRoute(builder: (context) => const WalletScreen()));
        }
        return;
      }

      // Show brief loading message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Connecting to ${astrologer.displayName}...'),
            backgroundColor: AppColors.info,
            duration: const Duration(seconds: 1),
          ),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to start call: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 3),
          ),
        );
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

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.white,
        surfaceTintColor: AppColors.white,
        title: Row(
          children: [
            Icon(Icons.person_outline, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(
              'Update Your Name',
              style: AppTextStyles.heading5.copyWith(
                color: AppColors.textPrimaryLight,
              ),
            ),
          ],
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Please enter your name to continue with this session.',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: nameController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Your Name',
                  hintText: 'Enter your full name',
                  prefixIcon: Icon(Icons.person, color: AppColors.primary),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppColors.primary, width: 2),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Name is required';
                  }
                  if (value.trim().length < 2) {
                    return 'Name must be at least 2 characters';
                  }
                  if (value.trim().toLowerCase() == 'guest') {
                    return 'Please enter your actual name';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.textSecondaryLight),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) {
                return;
              }

              final newName = nameController.text.trim();
              final messenger = ScaffoldMessenger.of(context);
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
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Name updated successfully to $newName'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }

                navigator.pop(true);
              } catch (e) {
                if (mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Failed to update name: ${e.toString()}'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.white,
            ),
            child: const Text('Update'),
          ),
        ],
      ),
    );

    nameController.dispose();
    return result ?? false;
  }

  Future<CallType?> _showCallTypeDialog() async {
    return showDialog<CallType>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.white,
        surfaceTintColor: AppColors.white,
        title: Text(
          'Select Call Type',
          style: AppTextStyles.heading5.copyWith(
            color: AppColors.textPrimaryLight,
          ),
        ),
        content: Text(
          'Choose the type of call you want to make:',
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textSecondaryLight,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(CallType.voice),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.phone, color: AppColors.primary),
                const SizedBox(width: 8),
                Text('Voice Call', style: TextStyle(color: AppColors.primary)),
              ],
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(CallType.video),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.videocam, color: AppColors.primary),
                const SizedBox(width: 8),
                Text('Video Call', style: TextStyle(color: AppColors.primary)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Show dialog for insufficient wallet balance
  Future<bool?> _showInsufficientBalanceDialog(String message) async {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Row(
          children: [
            Icon(Icons.account_balance_wallet, color: AppColors.error),
            const SizedBox(width: 8),
            const Text(
              'Insufficient Balance',
              style: TextStyle(
                color: Colors.black87,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: TextStyle(color: Colors.black87, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel', style: TextStyle(color: Colors.grey[600])),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.white,
              elevation: 2,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add, size: 16),
                const SizedBox(width: 4),
                const Text(
                  'Recharge Wallet',
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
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
      color: AppColors.white.withValues(alpha: 0.2),
      child: Center(
        child: Text(
          _currentUser?.name != null && _currentUser!.name.isNotEmpty
              ? _currentUser!.name.substring(0, 1).toUpperCase()
              : 'U',
          style: AppTextStyles.heading3.copyWith(color: AppColors.white),
        ),
      ),
    );
  }

  Widget _buildLoadingAvatar() {
    return Container(
      width: 70,
      height: 70,
      color: AppColors.white.withValues(alpha: 0.2),
      child: const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.white),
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

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          contentPadding: const EdgeInsets.all(24),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.hourglass_top_rounded,
                  color: AppColors.info,
                  size: 48,
                ),
              ),
              const SizedBox(height: 20),
              // Title
              Text(
                'Verification Pending',
                style: AppTextStyles.heading5.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              // Message
              Text(
                'Your profile is under review by our team. You\'ll be notified once approved.',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              // Additional info
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.grey50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.edit_note,
                      color: AppColors.textSecondary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You can still update your profile while waiting.',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Continue button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Continue',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  /// Build rejection banner for astrologers whose profile was rejected
  Widget _buildPendingApprovalBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.secondary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.secondary.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.hourglass_top_rounded, color: AppColors.astrologerPrimary, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Awaiting approval',
                    style: AppTextStyles.bodyLarge.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(
                  'Our team is reviewing your profile. You can go online and take consultations once approved. Pull down to refresh.',
                  style: AppTextStyles.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRejectionBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.error.withValues(alpha: 0.15),
            AppColors.error.withValues(alpha: 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.error.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.error_outline,
                  color: AppColors.error,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profile Rejected',
                      style: AppTextStyles.bodyLarge.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.error,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your profile needs attention. Please review and fix the issues.',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Rejection reason box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.error.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reason:',
                  style: AppTextStyles.bodySmall.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _currentUser?.rejectionReason ?? 'No reason provided',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileCompletionWizard()));
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: AppColors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Update Profile',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileCompletionBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.warning.withValues(alpha: 0.15),
            AppColors.warning.withValues(alpha: 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.warning.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.person_outline,
                  color: AppColors.warning,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Complete your profile',
                      style: AppTextStyles.bodyLarge.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Add your professional details to get approved and start consultations',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                // There is no '/profile' route; the wizard walks the astrologer through every missing step
                Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileCompletionWizard()));
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warning,
                foregroundColor: AppColors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Complete Profile',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAstrologerHomeContent() {
    return Scaffold(
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(tooltip: 'Menu', 
            icon: const Icon(Icons.menu, color: AppColors.white),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: Text('Home', style: TextStyle(color: AppColors.white)),
        centerTitle: false,
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.white,
        actions: [
          IconButton(
            icon: const Icon(
              Icons.notifications_outlined,
              color: AppColors.white,
            ),
            onPressed: _openNotifications,
            tooltip: 'Notifications',
          ),
          IconButton(
            icon: const Icon(Icons.help_outline, color: AppColors.white),
            onPressed: _openHelp,
            tooltip: 'Help',
          ),
        ],
      ),
      drawer: _buildAstrologerDrawer(),
      body: _isLoadingDashboard
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : RefreshIndicator(
              onRefresh: _loadAstrologerDashboard,
              color: AppColors.primary,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Profile Completion Banner (for new astrologers)
                    if (_currentUser != null && !_currentUser!.isProfileComplete)
                      _buildProfileCompletionBanner(),

                    // Awaiting approval: profile submitted, admin hasn't verified yet
                    if (_currentUser != null &&
                        _currentUser!.isProfileComplete &&
                        _currentUser!.verificationStatus == VerificationStatus.pending)
                      _buildPendingApprovalBanner(),

                    // Rejection Banner (for rejected astrologers)
                    if (_currentUser != null &&
                        _currentUser!.verificationStatus == VerificationStatus.rejected &&
                        _currentUser!.rejectionReason != null)
                      _buildRejectionBanner(),

                    // Welcome Section
                    _buildWelcomeSection(),
                    const SizedBox(height: 20),

                    // Online Status Toggle
                    _buildOnlineStatusSection(),
                    const SizedBox(height: 20),

                    // Stats Cards
                    _buildStatsSection(),
                    const SizedBox(height: 20),

                    // Quick Actions
                    _buildQuickActionsSection(),
                    const SizedBox(height: 20),

                    // Recent Activity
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
    return Drawer(
      child: Column(
        children: [
          Container(
            alignment: Alignment.center,
            width: double.infinity,
            height: 260,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.zero,
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Profile Picture with Google Image
                    Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.white, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ClipOval(child: _buildProfileImage()),
                    ),

                    const SizedBox(height: 16),

                    // User Name
                    Text(
                      _currentUser?.name ?? 'Astrologer',
                      style: AppTextStyles.heading5.copyWith(
                        color: AppColors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),

                    const SizedBox(height: 4),

                    // User Email or Phone (prefer email if available)
                    Text(
                      _currentUser?.email?.isNotEmpty == true
                        ? _currentUser!.email!
                        : (_currentUser?.phone ?? ''),
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.white.withValues(alpha: 0.9),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.home),
            title: const Text('Home', style: TextStyle(fontSize: 14.0)),
            onTap: () => Navigator.pop(context),
          ),
          ListTile(
            leading: const Icon(Icons.chat),
            title: const Text(
              'Consultations',
              style: TextStyle(fontSize: 14.0),
            ),
            onTap: () {
              Navigator.pop(context);
              setState(() {
                _selectedBottomNavIndex = 1;
              });
            },
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet),
            title: const Text('Wallet', style: TextStyle(fontSize: 14.0)),
            onTap: () {
              Navigator.pop(context);
              setState(() {
                _selectedBottomNavIndex = 2;
              });
            },
          ),
          ListTile(
            leading: const Icon(Icons.help),
            title: const Text('Help', style: TextStyle(fontSize: 14.0)),
            onTap: () {
              Navigator.pop(context);
              _openHelp();
            },
          ),
        ],
      ),
    );
  }

  // Astrologer Dashboard Components
  Widget _buildWelcomeSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primary.withValues(alpha: 0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 25,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                child: Icon(Icons.person, color: Colors.white, size: 30),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome back,',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      _currentUser?.name ?? 'Astrologer',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Icon(Icons.star, color: Colors.amber, size: 16),
              const SizedBox(width: 5),
              Text(
                '${_currentUser?.rating?.toStringAsFixed(1) ?? 'N/A'} Rating',
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
              const SizedBox(width: 20),
              Icon(Icons.chat, color: Colors.white, size: 16),
              const SizedBox(width: 5),
              Text(
                '$_totalConsultations Consultations',
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOnlineStatusSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            _currentUser?.isOnline == true
                ? Icons.circle
                : Icons.circle_outlined,
            color: _currentUser?.isOnline == true
                ? AppColors.success
                : AppColors.grey400,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _currentUser?.isOnline == true
                      ? 'You are Online'
                      : 'You are Offline',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _currentUser?.isOnline == true
                      ? 'Available for consultations'
                      : 'Turn online to receive consultations',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          _isOnlineToggleLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Switch(
                  value: _currentUser?.isOnline ?? false,
                  onChanged: (value) => _toggleOnlineStatus(),
                  activeThumbColor: AppColors.success,
                ),
        ],
      ),
    );
  }

  Widget _buildStatsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Today\'s Performance',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                icon: Icons.chat_bubble_outline,
                title: 'Consultations',
                value: '$_todaysConsultations',
                subtitle: 'Today',
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatCard(
                icon: Icons.account_balance_wallet,
                title: 'Earnings',
                value: '₹${_todaysEarnings.toStringAsFixed(0)}',
                subtitle: 'Today',
                color: AppColors.success,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                icon: Icons.timeline,
                title: 'Total Earnings',
                value: '₹${_totalEarnings.toStringAsFixed(0)}',
                subtitle: 'All time',
                color: AppColors.info,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatCard(
                icon: Icons.star_outline,
                title: 'Rating',
                value: _currentUser?.rating?.toStringAsFixed(1) ?? 'N/A',
                subtitle: '${_currentUser?.totalReviews ?? 0} reviews',
                color: AppColors.warning,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String title,
    required String value,
    required String subtitle,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsSection() {
    final actions = [
      {
        'icon': Icons.chat,
        'title': 'View Consultations',
        'subtitle': 'Manage your consultations',
        'onTap': () => setState(() => _selectedBottomNavIndex = 1),
        'color': AppColors.primary,
      },
      {
        'icon': Icons.event_note,
        'title': 'Bookings',
        'subtitle': 'Price plan consultations assigned to you',
        'onTap': () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => AstrologerBookingsScreen(name: _currentUser?.publicName ?? _currentUser?.name ?? '')),
        ),
        'color': AppColors.warning,
      },
      {
        'icon': Icons.account_balance_wallet,
        'title': 'View Wallet',
        'subtitle': 'Check your wallet and earnings',
        'onTap': () => setState(() => _selectedBottomNavIndex = 2),
        'color': AppColors.success,
      },
      {
        'icon': Icons.person,
        'title': 'Edit Profile',
        'subtitle': 'Update your profile',
        'onTap': () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const ProfileScreen()),
          );
          if (mounted) {
            await refreshUserData();
          }
        },
        'color': AppColors.info,
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Quick Actions',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        ...actions.map(
          (action) => Container(
            margin: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: action['onTap'] as VoidCallback,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.grey200),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(Dimensions.paddingLg),
                        decoration: BoxDecoration(
                          color: (action['color'] as Color).withValues(
                            alpha: 0.1,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          action['icon'] as IconData,
                          color: action['color'] as Color,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              action['title'] as String,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              action['subtitle'] as String,
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.arrow_forward_ios,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecentActivitySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recent Activity',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.grey200),
          ),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.history, size: 48, color: AppColors.textSecondary),
                const SizedBox(height: 12),
                Text(
                  'No Recent Activity',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your recent consultations will appear here',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _toggleOnlineStatus() async {
    final token = _authService.authToken;
    if (token == null) return;
    if (_currentUser?.verificationStatus != VerificationStatus.verified && !(_currentUser?.isOnline ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_currentUser?.isProfileComplete == true
              ? 'You can go online once your profile is approved'
              : 'Complete your profile and get approved to go online'),
        ),
      );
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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                newStatus ? 'You are now online' : 'You are now offline',
              ),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } else {
        setState(() {
          _isOnlineToggleLoading = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result['message'] ?? 'Failed to update status'),
              backgroundColor: AppColors.error,
            ),
          );
        }
      }
    } catch (e) {
      setState(() {
        _isOnlineToggleLoading = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update status: $e'),
            backgroundColor: AppColors.error,
          ),
        );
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('New message from ${data['sender_name'] ?? 'Unknown'}'),
        action: SnackBarAction(
          label: 'View',
          onPressed: () {
            // Navigate to chat screen
            setState(() {
              _selectedBottomNavIndex = 2; // Switch to chat tab
            });
          },
        ),
      ),
    );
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
        // Navigate to chat screen
        setState(() {
          _selectedBottomNavIndex = 2; // Switch to chat tab
        });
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
