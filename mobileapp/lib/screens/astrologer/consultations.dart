import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/error_handler.dart';
import '../../services/api/user_api_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../../services/socket/socket_service.dart';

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
        return ConsultationType.voiceCall; // an unknown type must not fail the whole list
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
  final _userApiService = getIt<UserApiService>();
  final _scrollController = ScrollController();

  // The server filters by type, so one list is the current tab
  List<ConsultationItem> _consultations = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  bool _hasMore = true;
  int _currentTabIndex = 0;
  int _request = 0; // a newer load (tab switch, refresh) makes older responses stale

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadConsultations();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent * 0.9 && !_isLoadingMore && _hasMore) {
      _loadMoreConsultations();
    }
  }

  String? get _typeFilter => const [null, 'chat', 'voice_call', 'video_call'][_currentTabIndex];

  Future<(List<ConsultationItem>, bool)> _fetch(int page) async {
    final response = await _userApiService.getAstrologerConsultations(type: _typeFilter, page: page, limit: 20);
    if (response['success'] != true) throw Exception(response['message'] ?? 'Failed to load consultations');
    final items = (response['consultations'] as List<dynamic>? ?? []).map((j) => ConsultationItem.fromApiJson(j as Map<String, dynamic>)).toList();
    return (items, response['has_more'] == true); // getAstrologerConsultations flattens pagination
  }

  Future<void> _loadConsultations() async {
    final request = ++_request;
    setState(() {
      _isLoading = true;
      _isLoadingMore = false;
      _currentPage = 1;
      _consultations = [];
    });
    try {
      final (items, more) = await _fetch(1);
      if (mounted && request == _request) {
        setState(() {
          _consultations = items;
          _hasMore = more;
        });
      }
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'consultation');
      ErrorHandler.logError(appError);
      if (mounted && request == _request) ErrorHandler.showError(context, appError);
    }
    if (mounted && request == _request) setState(() => _isLoading = false);
  }

  Future<void> _loadMoreConsultations() async {
    if (_isLoadingMore || !_hasMore) return;
    final request = _request;
    setState(() => _isLoadingMore = true);
    try {
      final (items, more) = await _fetch(_currentPage + 1);
      if (mounted && request == _request) {
        setState(() {
          _currentPage++;
          _consultations.addAll(items);
          _hasMore = more;
        });
      }
    } catch (_) {/* the next scroll retries */}
    if (mounted && request == _request) setState(() => _isLoadingMore = false);
  }

  void _selectFilter(int i) {
    if (i == _currentTabIndex) return;
    _currentTabIndex = i;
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

  @override
  Widget build(BuildContext context) {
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
            child: _isLoading ? const Center(child: CircularProgressIndicator(color: B.red)) : _buildConsultationsList(_consultations),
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
          child: AmButton('End', small: true, kind: AmButtonKind.danger, onPressed: () => _endConsultation(c)),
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
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(dateTime.year, dateTime.month, dateTime.day)).inDays; // calendar days
    final time = DateFormat('h:mm a').format(dateTime);
    return switch (days) {
      0 => 'Today $time',
      1 => 'Yesterday $time',
      -1 => 'Tomorrow $time',
      > 0 => '$days days ago',
      _ => 'In ${-days} days',
    };
  }

  Future<void> _endConsultation(ConsultationItem consultation) async {
    final ok = await amConfirm(context,
        title: 'End consultation?', message: 'This ends the session with ${consultation.clientName}.', confirm: 'End', destructive: true);
    if (!ok || !mounted) return;
    try {
      if (getIt<AuthService>().authToken == null) {
        throw Exception('Authentication token not found');
      }

      final sessionType = consultation.type == ConsultationType.chat ? 'chat' :
                         consultation.type == ConsultationType.voiceCall ? 'voice_call' : 'video_call';

      // End it live first: the socket end tells the customer and closes their billing. Only updating
      // the record left the customer's chat/call running.
      getIt<SocketService>().emit(sessionType == 'chat' ? 'end_chat_session' : 'end_call',
          sessionType == 'chat' ? {'chatSessionId': consultation.id} : {'session_id': consultation.id});

      final response = await _userApiService.updateConsultation(
        consultationId: consultation.id,
        action: 'end',
        sessionType: sessionType,
      );

      if (response['success'] == true) {
        if (mounted) showAmToast(context, 'Consultation ended', tone: AmTone.success);

        if (mounted) _loadConsultations();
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