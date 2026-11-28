import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/error_handler.dart';
import '../../services/api/user_api_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

enum ConsultationStatus { active, completed, upcoming, cancelled }
enum ConsultationType { chat, voiceCall, videoCall }

class ConsultationItem {
  final String id;
  final String clientName;
  final String clientImage;
  final ConsultationType type;
  final ConsultationStatus status;
  final DateTime scheduledTime;
  final Duration duration;
  final double amount;
  final String? notes;
  final double? rating;
  final String? review;

  ConsultationItem({
    required this.id,
    required this.clientName,
    required this.clientImage,
    required this.type,
    required this.status,
    required this.scheduledTime,
    required this.duration,
    required this.amount,
    this.notes,
    this.rating,
    this.review,
  });

  factory ConsultationItem.fromJson(Map<String, dynamic> json) {
    // Parse UTC time and convert to local timezone
    final parsedTime = DateTime.tryParse(json['scheduled_time'] ?? '');
    final localTime = parsedTime?.toLocal() ?? DateTime.now();

    return ConsultationItem(
      id: json['id'] ?? '',
      clientName: json['client_name'] ?? 'Unknown Client',
      clientImage: json['client_image'] ?? '',
      type: _parseConsultationType(json['type']),
      status: _parseConsultationStatus(json['status']),
      scheduledTime: localTime,
      duration: Duration(minutes: json['duration_minutes'] ?? 0),
      amount: (json['amount'] ?? 0).toDouble(),
      notes: json['notes'],
      rating: json['rating']?.toDouble(),
      review: json['review'],
    );
  }

  factory ConsultationItem.fromApiJson(Map<String, dynamic> json) {
    // Parse UTC time and convert to local timezone
    final parsedTime = DateTime.tryParse(json['scheduled_time'] ?? '');
    final localTime = parsedTime?.toLocal() ?? DateTime.now();

    return ConsultationItem(
      id: json['id'] ?? json['consultation_id'] ?? '',
      clientName: json['client_name'] ?? 'Unknown Client',
      clientImage: json['client_image'] ?? '',
      type: _parseConsultationType(json['type']),
      status: _parseConsultationStatus(json['status']),
      scheduledTime: localTime,
      duration: Duration(minutes: json['duration_minutes'] ?? 0),
      amount: (json['total_amount'] ?? json['amount'] ?? 0).toDouble(),
      notes: json['notes'],
      rating: json['rating']?.toDouble(),
      review: json['review'],
    );
  }

  static ConsultationType _parseConsultationType(String? type) {
    switch (type?.toLowerCase()) {
      case 'chat':
        return ConsultationType.chat;
      case 'voice_call':
        return ConsultationType.voiceCall;
      case 'video_call':
        return ConsultationType.videoCall;
      default:
        throw ArgumentError('Invalid consultation type: $type. Expected: chat, voice_call, or video_call');
    }
  }

  static ConsultationStatus _parseConsultationStatus(String? status) {
    switch (status?.toLowerCase()) {
      case 'active':
      case 'ongoing':
        return ConsultationStatus.active;
      case 'completed':
      case 'finished':
        return ConsultationStatus.completed;
      case 'upcoming':
      case 'scheduled':
        return ConsultationStatus.upcoming;
      case 'cancelled':
        return ConsultationStatus.cancelled;
      default:
        return ConsultationStatus.completed;
    }
  }
}

class AstrologerConsultationsScreen extends StatefulWidget {
  const AstrologerConsultationsScreen({super.key});

  @override
  State<AstrologerConsultationsScreen> createState() => _AstrologerConsultationsScreenState();
}

class _AstrologerConsultationsScreenState extends State<AstrologerConsultationsScreen> {
  late final AuthService _authService;
  late final UserApiService _userApiService;
  late ScrollController _scrollController;

  List<ConsultationItem> _allConsultations = [];
  List<ConsultationItem> _chatConsultations = [];
  List<ConsultationItem> _audioConsultations = [];
  List<ConsultationItem> _videoConsultations = [];

  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  bool _hasMore = true;
  int _currentTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _authService = getIt<AuthService>();
    _userApiService = getIt<UserApiService>();

    // Listen to scroll for pagination
    _scrollController.addListener(_onScroll);

    _loadConsultations();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent * 0.9) {
      if (!_isLoadingMore && _hasMore) {
        _loadMoreConsultations();
      }
    }
  }

  String? _getCurrentTypeFilter() {
    switch (_currentTabIndex) {
      case 0:
        return null; // All
      case 1:
        return 'chat';
      case 2:
        return 'voice_call';
      case 3:
        return 'video_call';
      default:
        return null;
    }
  }

  Future<void> _loadConsultations() async {
    setState(() {
      _isLoading = true;
      _currentPage = 1;
      _allConsultations.clear();
      _chatConsultations.clear();
      _audioConsultations.clear();
      _videoConsultations.clear();
    });

    try {
      final response = await _userApiService.getAstrologerConsultations(
        type: _getCurrentTypeFilter(),
        page: _currentPage,
        limit: 20,
      );

      if (response['success'] == true) {
        // API returns data under 'data' key
        final data = response['data'] as Map<String, dynamic>? ?? response;
        final consultations = (data['consultations'] as List<dynamic>? ?? [])
            .map((json) => ConsultationItem.fromApiJson(json as Map<String, dynamic>))
            .toList();

        final pagination = data['pagination'] as Map<String, dynamic>? ?? {};
        final statistics = data['statistics'] as Map<String, dynamic>? ?? {};
        debugPrint('Loaded ${consultations.length} consultations with stats: $statistics');

        setState(() {
          _allConsultations = consultations;
          _filterConsultations();
          _hasMore = pagination['has_next'] == true;
        });

        // Debug pagination info
        debugPrint('Loaded ${consultations.length} consultations, has more: $_hasMore');
      } else {
        throw Exception(response['message'] ?? 'Failed to load consultations');
      }
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'consultation');
      ErrorHandler.logError(appError);
      if (mounted) {
        ErrorHandler.showError(context, appError);
      }
    }

    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _loadMoreConsultations() async {
    if (_isLoadingMore || !_hasMore) return;

    setState(() {
      _isLoadingMore = true;
      _currentPage++;
    });

    try {
      final response = await _userApiService.getAstrologerConsultations(
        type: _getCurrentTypeFilter(),
        page: _currentPage,
        limit: 20,
      );

      if (response['success'] == true) {
        final data = response['data'] as Map<String, dynamic>? ?? response;
        final newConsultations = (data['consultations'] as List<dynamic>? ?? [])
            .map((json) => ConsultationItem.fromApiJson(json as Map<String, dynamic>))
            .toList();

        final pagination = data['pagination'] as Map<String, dynamic>? ?? {};

        setState(() {
          _allConsultations.addAll(newConsultations);
          _filterConsultations();
          _hasMore = pagination['has_next'] == true;
        });

        debugPrint('Loaded ${newConsultations.length} more consultations, total: ${_allConsultations.length}');
      }
    } catch (e) {
      setState(() {
        _currentPage--; // Revert page increment on error
      });
      debugPrint('Error loading more consultations: $e');
    }

    setState(() {
      _isLoadingMore = false;
    });
  }

  void _filterConsultations() {
    _chatConsultations = _allConsultations
        .where((c) => c.type == ConsultationType.chat)
        .toList();

    _audioConsultations = _allConsultations
        .where((c) => c.type == ConsultationType.voiceCall)
        .toList();

    _videoConsultations = _allConsultations
        .where((c) => c.type == ConsultationType.videoCall)
        .toList();
  }

  void _selectFilter(int i) {
    if (i == _currentTabIndex) return;
    setState(() {
      _currentTabIndex = i;
      _currentPage = 1;
      _hasMore = true;
    });
    _loadConsultations();
  }

  void _navigateToConsultationDetails(ConsultationItem consultation) {
    Navigator.pushNamed(
      context,
      '/consultation-details',
      arguments: {
        'consultation': consultation,
        'isAstrologer': true,
      },
    );
  }

  // Demo data generation method removed - now using real API data

  @override
  Widget build(BuildContext context) {
    final list = [_allConsultations, _chatConsultations, _audioConsultations, _videoConsultations][_currentTabIndex];
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: const Text('Sessions', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: B.ink)),
        backgroundColor: B.bg,
        foregroundColor: B.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false, // This screen is a tab, no back button
        actions: [
          IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _loadConsultations),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: AmSegmented<int>(
              options: const [(0, 'All'), (1, 'Chat'), (2, 'Voice'), (3, 'Video')],
              value: _currentTabIndex,
              onChanged: _selectFilter,
            ),
          ),
          Expanded(
            child: _isLoading ? const Center(child: CircularProgressIndicator(color: B.red)) : _buildConsultationsList(list),
          ),
        ],
      ),
    );
  }

  Widget _buildConsultationsList(List<ConsultationItem> consultations) {
    if (consultations.isEmpty) {
      return RefreshIndicator(
        color: B.red,
        onRefresh: _loadConsultations,
        child: ListView(children: const [
          AmEmpty(icon: Icons.event_note_outlined, title: 'No sessions yet', text: 'Your chats and calls with customers will show here.'),
        ]),
      );
    }

    return RefreshIndicator(
      color: B.red,
      onRefresh: _loadConsultations,
      child: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          AmGroup(children: [for (final c in consultations) _buildConsultationCard(c)]),
          if (_isLoadingMore)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: B.red))),
        ],
      ),
    );
  }

  Widget _buildConsultationCard(ConsultationItem c) {
    final tone = switch (c.type) {
      ConsultationType.voiceCall => AmTone.danger,
      ConsultationType.chat => AmTone.warn,
      ConsultationType.videoCall => AmTone.neutral,
    };
    final earned = c.status == ConsultationStatus.completed && c.amount > 0;
    final Widget trailing = earned
        ? Text('+₹${c.amount.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: B.ink))
        : c.status == ConsultationStatus.completed
            ? const Text('—', style: TextStyle(color: B.mute))
            : AmBadge(_getStatusLabel(c.status), tone: _getStatusTone(c.status));
    final detail = [
      _getTypeLabel(c.type),
      if (c.duration.inMinutes > 0) '${c.duration.inMinutes} min',
      _formatDateTime(c.scheduledTime),
      if (c.rating != null) '${c.rating!.toStringAsFixed(1)} ★',
    ].join(' · ');
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AmRow(
        icon: _getTypeIcon(c.type),
        iconTone: tone,
        title: c.clientName,
        subtitle: detail,
        trailing: trailing,
        onTap: () => _navigateToConsultationDetails(c),
      ),
      if (c.status == ConsultationStatus.active)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: Row(children: [
            Expanded(child: AmButton('Join', small: true, icon: Icon(_getTypeIcon(c.type)), onPressed: () => _joinConsultation(c))),
            const SizedBox(width: 8),
            Expanded(child: AmButton('End', small: true, kind: AmButtonKind.danger, onPressed: () => _endConsultation(c))),
          ]),
        ),
    ]);
  }

  IconData _getTypeIcon(ConsultationType type) {
    switch (type) {
      case ConsultationType.chat:
        return Icons.chat_bubble_outline;
      case ConsultationType.voiceCall:
        return Icons.call_outlined;
      case ConsultationType.videoCall:
        return Icons.videocam_outlined;
    }
  }

  String _getTypeLabel(ConsultationType type) {
    switch (type) {
      case ConsultationType.chat:
        return 'Chat';
      case ConsultationType.voiceCall:
        return 'Voice';
      case ConsultationType.videoCall:
        return 'Video';
    }
  }

  AmTone _getStatusTone(ConsultationStatus status) => switch (status) {
        ConsultationStatus.active => AmTone.danger,
        ConsultationStatus.completed => AmTone.success,
        ConsultationStatus.upcoming => AmTone.warn,
        ConsultationStatus.cancelled => AmTone.neutral,
      };

  String _getStatusLabel(ConsultationStatus status) {
    switch (status) {
      case ConsultationStatus.active:
        return 'Active';
      case ConsultationStatus.completed:
        return 'Completed';
      case ConsultationStatus.upcoming:
        return 'Upcoming';
      case ConsultationStatus.cancelled:
        return 'Cancelled';
    }
  }


  String _formatDateTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);
    
    if (difference.inDays == 0) {
      // Today
      return 'Today ${_formatTime(dateTime)}';
    } else if (difference.inDays == 1) {
      // Yesterday
      return 'Yesterday ${_formatTime(dateTime)}';
    } else if (difference.inDays == -1) {
      // Tomorrow
      return 'Tomorrow ${_formatTime(dateTime)}';
    } else if (difference.inDays > 0) {
      // Past
      return '${difference.inDays} days ago';
    } else {
      // Future
      return 'In ${(-difference.inDays)} days';
    }
  }

  String _formatTime(DateTime dateTime) {
    final hour = dateTime.hour;
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
    return '$displayHour:$minute $period';
  }

  void _joinConsultation(ConsultationItem consultation) async {
    try {
      final token = _authService.authToken;
      if (token == null) {
        throw Exception('Authentication token not found');
      }

      final sessionType = consultation.type == ConsultationType.chat ? 'chat' : 
                         consultation.type == ConsultationType.voiceCall ? 'voice_call' : 'video_call';

      final response = await _userApiService.updateConsultation(
        token,
        consultationId: consultation.id,
        action: 'join',
        sessionType: sessionType,
      );

      if (response['success'] == true) {
        if (mounted) {
          showAmToast(context, 'Joining ${_getTypeLabel(consultation.type).toLowerCase()} with ${consultation.clientName}', tone: AmTone.success);
        }
        
        // Refresh consultations to show updated status
        _currentPage = 1;
        _loadConsultations();

        // Navigate to consultation details screen
        _navigateToConsultationDetails(consultation);
      } else {
        throw Exception(response['message'] ?? 'Failed to join consultation');
      }
    } catch (e) {
      if (mounted) {
        final appError = ErrorHandler.handleError(e, context: 'consultation');
        ErrorHandler.logError(appError);
        ErrorHandler.showError(context, appError);
      }
    }
  }

  Future<void> _endConsultation(ConsultationItem consultation) async {
    final ok = await amConfirm(context,
        title: 'End consultation?', message: 'This ends the session with ${consultation.clientName}.', confirm: 'End', destructive: true);
    if (!ok || !mounted) return;
    try {
      final token = _authService.authToken;
      if (token == null) {
        throw Exception('Authentication token not found');
      }

      final sessionType = consultation.type == ConsultationType.chat ? 'chat' :
                         consultation.type == ConsultationType.voiceCall ? 'voice_call' : 'video_call';

      final response = await _userApiService.updateConsultation(
        token,
        consultationId: consultation.id,
        action: 'end',
        sessionType: sessionType,
      );

      if (response['success'] == true) {
        if (mounted) showAmToast(context, 'Consultation ended', tone: AmTone.success);

        // Refresh consultations to show updated status
        _currentPage = 1;
        _loadConsultations();
      } else {
        throw Exception(response['message'] ?? 'Failed to end consultation');
      }
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'consultation');
      ErrorHandler.logError(appError);
      if (mounted && appError.userMessage.isNotEmpty) showAmToast(context, appError.userMessage, tone: AmTone.danger);
    }
  }
}