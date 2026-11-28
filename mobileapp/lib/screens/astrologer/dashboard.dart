import 'package:material_ui/material_ui.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../services/api/user_api_service.dart';
import '../../services/local/local_storage_service.dart';
import '../../services/service_locator.dart';
import '../../services/profile/profile_completion_service.dart';
import '../../services/auth/auth_service.dart';
import '../../models/user.dart';
import 'rate_management.dart';
import '../wallet/wallet.dart';
import '../profile/profile.dart';
import '../profile/edit_personal_info.dart';
import '../profile/edit_professional_info.dart';
import '../profile/edit_session_rates.dart';
import '../profile/edit_bank_details.dart';
import '../profile/edit_address.dart';

/// Enhanced Astrologer Dashboard Screen
/// 
/// Features:
/// - Complete earnings tracking
/// - Consultation session management
/// - Online status management
/// - Rate management
/// - Performance analytics
/// - Profile completion tracking
class AstrologerDashboardScreen extends StatefulWidget {
  const AstrologerDashboardScreen({super.key});

  @override
  State<AstrologerDashboardScreen> createState() => _AstrologerDashboardScreenState();
}

class _AstrologerDashboardScreenState extends State<AstrologerDashboardScreen> {
  late final UserApiService _userApiService;
  late final LocalStorageService _localStorage;
  late final ProfileCompletionService _profileCompletionService;
  late final AuthService _authService;

  User? _currentUser;
  bool _isLoading = true;
  bool _isOnline = false;
  bool _isToggling = false;
  
  // Dashboard metrics
  double _walletBalance = 0.0;
  double _todaysEarnings = 0.0;
  double _totalEarnings = 0.0;
  int _todaysSessions = 0;
  int _totalSessions = 0;
  int _pendingSessions = 0;
  double _averageRating = 0.0;
  int _totalReviews = 0;
  
  // Recent activity
  List<Map<String, dynamic>> _recentSessions = [];
  List<Map<String, dynamic>> _recentTransactions = [];

  @override
  void initState() {
    super.initState();
    _userApiService = getIt<UserApiService>();
    _localStorage = getIt<LocalStorageService>();
    _profileCompletionService = getIt<ProfileCompletionService>();
    _authService = getIt<AuthService>();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);

    try {
      // Refresh current user from auth service
      _currentUser = await _authService.refreshCurrentUser();

      // Update profile completion service
      _profileCompletionService.updateUser(_currentUser);

      // Load dashboard data
      try {
        final dashboardResponse = await _userApiService.getAstrologerDashboard();
        if (dashboardResponse['success'] == true) {
          setState(() {
            _walletBalance = (dashboardResponse['wallet_balance'] ?? 0).toDouble();
            _todaysEarnings = (dashboardResponse['today_earnings'] ?? 0).toDouble();
            _totalEarnings = (dashboardResponse['total_earnings'] ?? 0).toDouble();
            _todaysSessions = dashboardResponse['today_consultations'] ?? 0;
            _totalSessions = dashboardResponse['total_consultations'] ?? 0;
            _pendingSessions = dashboardResponse['pending_consultations'] ?? 0;
            _averageRating = (dashboardResponse['average_rating'] ?? 0).toDouble();
            _totalReviews = dashboardResponse['total_reviews'] ?? 0;
            _isOnline = dashboardResponse['is_online'] ?? false;

            // Parse recent sessions
            if (dashboardResponse['recent_sessions'] != null) {
              _recentSessions = List<Map<String, dynamic>>.from(dashboardResponse['recent_sessions']);
            }

            // Parse recent transactions
            if (dashboardResponse['recent_transactions'] != null) {
              _recentTransactions = List<Map<String, dynamic>>.from(dashboardResponse['recent_transactions']);
            }
          });
        }
      } catch (e) {
        debugPrint('Dashboard data load failed: $e');
      }
      
      // Load dashboard metrics
      await _loadDashboardMetrics();
      
      // Load recent activity
      await _loadRecentActivity();
      
    } catch (e) {
      debugPrint('Error loading dashboard data: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadDashboardMetrics() async {
    try {
      // NO DUMMY DATA - Using real values from user profile
      // Today's data will be 0 until backend API is implemented
      final user = _currentUser;
      setState(() {
        _walletBalance = user?.walletBalance ?? 0.0;
        _todaysEarnings = 0.0; // Needs backend API
        _totalEarnings = user?.totalEarnings ?? 0.0;
        _todaysSessions = 0; // Needs backend API
        _totalSessions = user?.totalConsultations ?? 0;
        _pendingSessions = 0; // Needs backend API
        _averageRating = user?.rating ?? 0.0;
        _totalReviews = user?.totalReviews ?? 0;
      });
    } catch (e) {
      debugPrint('Error loading dashboard metrics: $e');
    }
  }

  Future<void> _loadRecentActivity() async {
    try {
      // NO DUMMY DATA - Show empty lists until backend API is implemented
      // When backend API is ready, replace this with actual API calls
      setState(() {
        _recentSessions = [];
        _recentTransactions = [];
      });
    } catch (e) {
      debugPrint('Error loading recent activity: $e');
    }
  }

  Future<void> _toggleOnlineStatus() async {
    if (_isToggling) return;
    
    setState(() => _isToggling = true);
    
    try {
      final newStatus = !_isOnline;
      final token = await _localStorage.getAuthToken();
      
      if (token != null) {
        final response = await _userApiService.updateAstrologerOnlineStatus(token, newStatus);
        
        if (response['success']) {
          setState(() {
            _isOnline = response['isOnline'] ?? newStatus;
            _isToggling = false;
          });
          
          if (mounted) {
            showAmToast(context, 'You are now ${_isOnline ? 'online' : 'offline'}', tone: _isOnline ? AmTone.success : AmTone.neutral);
          }
        } else {
          setState(() => _isToggling = false);
          if (mounted) {
            showAmToast(context, response['message'] ?? 'Could not update status', tone: AmTone.danger);
          }
        }
      } else {
        setState(() => _isToggling = false);
        if (mounted) {
          showAmToast(context, 'Please log in again.', tone: AmTone.danger);
        }
      }
    } catch (e) {
      setState(() => _isToggling = false);
      if (mounted) {
        showAmToast(context, 'Could not update status. Try again.', tone: AmTone.danger);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: B.bg,
        body: Center(
          child: CircularProgressIndicator(color: B.red),
        ),
      );
    }

    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: const Text('Dashboard', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: B.ink)),
        backgroundColor: B.bg,
        foregroundColor: B.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(tooltip: 'Refresh', 
            icon: const Icon(Icons.refresh),
            onPressed: _loadDashboardData,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: B.red,
        onRefresh: _loadDashboardData,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildWelcomeSection(),
              const SizedBox(height: 20),
              if (_profileCompletionService.needsProfileCompletion) ...[
                _buildProfileCompletionBanner(),
                const SizedBox(height: 20),
              ],
              _buildOnlineStatusCard(),
              const SizedBox(height: 20),
              _buildEarningsOverview(),
              const SizedBox(height: 20),
              _buildSessionsOverview(),
              const SizedBox(height: 20),
              _buildPerformanceMetrics(),
              const SizedBox(height: 20),
              _buildRecentSessions(),
              const SizedBox(height: 20),
              _buildRecentTransactions(),
              const SizedBox(height: 20),
              _buildQuickActions(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeSection() {
    final userName = _currentUser?.name;
    final name = userName != null ? userName.split(' ').first : 'Astrologer';
    
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: B.red,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Welcome back, $name!',
            style: TextStyle(fontSize: 20, color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ready to guide and inspire your clients today?',
            style: TextStyle(fontSize: 14, color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildStatChip('Sessions Today', _todaysSessions.toString()),
              const SizedBox(width: 12),
              _buildStatChip('Total Reviews', _totalReviews.toString()),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfileCompletionBanner() {
    final incompleteSections = _profileCompletionService.incompleteSections;
    final completionPercentage = _profileCompletionService.completionPercentage;

    return Container(
      decoration: BoxDecoration(
        color: B.yellow,
        borderRadius: BorderRadius.circular(16),
        boxShadow: B.sh1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with progress
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: B.surface.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.assignment_outlined,
                    color: B.ink,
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
                        style: TextStyle(fontSize: 17, color: B.ink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _profileCompletionService.summaryMessage,
                        style: TextStyle(fontSize: 12, color: B.ink2,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$completionPercentage%',
                    style: TextStyle(fontSize: 14, color: B.ink,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Progress bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: completionPercentage / 100,
                backgroundColor: B.surface.withValues(alpha: 0.5),
                valueColor: const AlwaysStoppedAnimation<Color>(B.red),
                minHeight: 6,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Incomplete sections list
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: incompleteSections.map((section) {
                return _buildIncompleteSection(section);
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildIncompleteSection(ProfileSection section) {
    return InkWell(
      onTap: () => _navigateToSection(section),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: B.warnInk.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                _getIconForSection(section.id),
                color: B.warnInk,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                      color: B.ink,
                    ),
                  ),
                  if (section.missingFields.isNotEmpty)
                    Text(
                      'Missing: ${section.missingFields.take(2).join(", ")}${section.missingFields.length > 2 ? "..." : ""}',
                      style: TextStyle(fontSize: 12, color: B.mute,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios,
              color: B.warnInk,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  IconData _getIconForSection(String sectionId) {
    switch (sectionId) {
      case 'email':
        return Icons.email_outlined;
      case 'professional':
        return Icons.work_outline;
      case 'rates':
        return Icons.monetization_on_outlined;
      case 'bank':
        return Icons.account_balance_outlined;
      case 'address':
        return Icons.location_on_outlined;
      default:
        return Icons.info_outline;
    }
  }

  void _navigateToSection(ProfileSection section) {
    Widget? screen;

    switch (section.routeName) {
      case 'editPersonalInfo':
        screen = const EditPersonalInfoScreen();
        break;
      case 'editProfessionalInfo':
        screen = const EditProfessionalInfoScreen();
        break;
      case 'editSessionRates':
        screen = const EditSessionRatesScreen();
        break;
      case 'editBankDetails':
        screen = const EditBankDetailsScreen();
        break;
      case 'editAddress':
        screen = const EditAddressScreen();
        break;
    }

    if (screen != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => screen!),
      ).then((_) {
        // Refresh data when returning from edit screen
        _loadDashboardData();
      });
    }
  }

  Widget _buildStatChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(fontSize: 14, color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOnlineStatusCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: B.sh1,
      ),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _isOnline ? B.success : B.faint,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Status: ${_isOnline ? 'Online' : 'Offline'}',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _isOnline 
                    ? 'You\'re available for consultations'
                    : 'Go online to receive consultation requests',
                  style: TextStyle(fontSize: 12, color: B.mute,
                  ),
                ),
              ],
            ),
          ),
          AmButton(
            _isOnline ? 'Go offline' : 'Go online',
            onPressed: _toggleOnlineStatus,
            loading: _isToggling,
            kind: _isOnline ? AmButtonKind.outline : AmButtonKind.primary,
            small: true,
            expand: false,
          ),
        ],
      ),
    );
  }

  Widget _buildEarningsOverview() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: B.sh1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Earnings Overview',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildEarningsItem(
                  'Today\'s Earnings',
                  '₹${_todaysEarnings.toStringAsFixed(2)}',
                  Icons.today,
                  B.red,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildEarningsItem(
                  'Total Earnings',
                  '₹${_totalEarnings.toStringAsFixed(2)}',
                  Icons.account_balance_wallet,
                  B.red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildEarningsItem(
            'Wallet Balance',
            '₹${_walletBalance.toStringAsFixed(2)}',
            Icons.wallet,
            B.warnInk,
            isFullWidth: true,
          ),
        ],
      ),
    );
  }

  Widget _buildEarningsItem(String title, String amount, IconData icon, Color color, {bool isFullWidth = false}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 12, color: B.mute,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            amount,
            style: TextStyle(fontSize: 17, color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionsOverview() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: B.sh1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Session Statistics',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildSessionItem('Today', _todaysSessions, B.ink2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildSessionItem('Total', _totalSessions, B.red),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildSessionItem('Pending', _pendingSessions, B.warnInk),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSessionItem(String label, int count, Color color) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Text(
            count.toString(),
            style: TextStyle(fontSize: 17, color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: B.mute,
          ),
        ),
      ],
    );
  }

  Widget _buildPerformanceMetrics() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: B.sh1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Performance Metrics',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Average Rating',
                      style: TextStyle(fontSize: 12, color: B.mute,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.star, color: B.warnInk, size: 20),
                        const SizedBox(width: 4),
                        Text(
                          _averageRating.toStringAsFixed(1),
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Reviews',
                      style: TextStyle(fontSize: 12, color: B.mute,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _totalReviews.toString(),
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecentSessions() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: B.sh1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Sessions',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
                ),
              ),
              TextButton(
                onPressed: () {
                  // Navigate to full sessions history
                },
                child: const Text('View All'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _recentSessions.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 48,
                        color: B.mute.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No recent sessions',
                        style: TextStyle(fontSize: 14, color: B.mute,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: _recentSessions.map((session) => _buildSessionTile(session)).toList(),
              ),
        ],
      ),
    );
  }

  Widget _buildSessionTile(Map<String, dynamic> session) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: B.red.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              session['type'] == 'Chat' ? Icons.chat : 
              session['type'] == 'Voice Call' ? Icons.call : Icons.videocam,
              color: B.red,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${session['type']} with ${session['customer']}',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '${session['duration']} • ${session['time']}',
                  style: TextStyle(fontSize: 12, color: B.mute,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                session['amount'],
                style: TextStyle(fontSize: 14, color: B.success,
                  fontWeight: FontWeight.bold,
                ),
              ),
              AmBadge(session['status'].toString(), tone: AmTone.success),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecentTransactions() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: B.sh1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Transactions',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
                ),
              ),
              TextButton(
                onPressed: () {
                  // Navigate to full transaction history
                },
                child: const Text('View All'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _recentTransactions.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.receipt_long_outlined,
                        size: 48,
                        color: B.mute.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No recent transactions',
                        style: TextStyle(fontSize: 14, color: B.mute,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: _recentTransactions.map((transaction) => _buildTransactionTile(transaction)).toList(),
              ),
        ],
      ),
    );
  }

  Widget _buildTransactionTile(Map<String, dynamic> transaction) {
    final isCredit = transaction['amount'].toString().startsWith('+');
    final color = isCredit ? B.success : B.red;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isCredit ? Icons.arrow_downward : Icons.arrow_upward,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction['description'],
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  transaction['time'],
                  style: TextStyle(fontSize: 12, color: B.mute,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                transaction['amount'],
                style: TextStyle(fontSize: 14, color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
              AmBadge(transaction['status'].toString(), tone: AmTone.success),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: B.sh1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick Actions',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildActionButton(
                  'Update Rates',
                  Icons.monetization_on,
                  B.red,
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const AstrologerRateManagementScreen(),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildActionButton(
                  'Wallet',
                  Icons.account_balance_wallet,
                  B.ink,
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const WalletScreen(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildActionButton(
                  'Profile',
                  Icons.person,
                  B.warnInk,
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ProfileScreen(),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildActionButton(
                  'Availability',
                  Icons.schedule,
                  B.ink2,
                  () {
                    // Navigate to availability settings
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(String title, IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(fontSize: 12, color: color,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}