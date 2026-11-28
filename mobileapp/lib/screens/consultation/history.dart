import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/consultation_history.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/user_api_service.dart';
import '../../services/service_locator.dart';
import '../astrologer/astrologer_details.dart';

class HistoryScreen extends StatefulWidget {
  final int? initialTabIndex;
  
  const HistoryScreen({super.key, this.initialTabIndex});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  ConsultationType? _filter; // null = all
  late final AuthService _authService;
  late final UserApiService _userApiService;

  List<ConsultationHistory> _allHistory = [];
  bool _isLoading = true;
  bool _isAstrologer = false;

  // Sorting and search options
  String _sortBy = 'date_desc'; // date_desc, date_asc, amount_desc, amount_asc
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _userApiService = getIt<UserApiService>();
    _isAstrologer = _authService.currentUser?.isAstrologer == true;

    // Keep the old tab indices callers pass: customers (All, Calls, Chats), astrologers (All, Video, Audio, Chat).
    final i = widget.initialTabIndex ?? 0;
    _filter = _isAstrologer
        ? const [null, ConsultationType.video, ConsultationType.call, ConsultationType.chat][i.clamp(0, 3)]
        : const [null, ConsultationType.call, ConsultationType.chat][i.clamp(0, 2)];
    _loadConsultationHistory();
  }

  Future<void> _loadConsultationHistory() async {
    try {
      final currentUser = _authService.currentUser;
      final token = _authService.authToken;

      if (token == null) {
        throw Exception('No access token available');
      }

      Map<String, dynamic> historyData;

      // Call appropriate API based on user type
      if (currentUser?.isAstrologer == true) {
        debugPrint('📋 Loading astrologer consultations...');
        historyData = await _userApiService.getAstrologerConsultations();
      } else {
        debugPrint('📋 Loading customer consultation history...');
        historyData = await _userApiService.getConsultationHistory(token);
      }

      final consultations = (historyData['consultations'] as List<dynamic>?)
          ?.map((json) => ConsultationHistory.fromJson(json))
          .toList() ?? [];

      debugPrint('📋 Loaded ${consultations.length} consultations');

      setState(() {
        _allHistory = consultations;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading consultation history: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: const Text('Consultations'),
        backgroundColor: B.bg,
        foregroundColor: B.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Search',
            onPressed: () => _showSearchDialog(),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            tooltip: 'Sort',
            onSelected: (value) => setState(() => _sortBy = value),
            itemBuilder: (context) => [
              for (final (v, ic, l) in const [
                ('date_desc', Icons.arrow_downward, 'Newest first'),
                ('date_asc', Icons.arrow_upward, 'Oldest first'),
                ('amount_desc', Icons.currency_rupee, 'Highest amount'),
                ('amount_asc', Icons.currency_rupee, 'Lowest amount'),
              ])
                PopupMenuItem(
                  value: v,
                  child: Row(children: [
                    Icon(ic, size: 18, color: _sortBy == v ? B.red : B.mute),
                    const SizedBox(width: 8),
                    Text(l),
                  ]),
                ),
            ],
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: AmSegmented<ConsultationType?>(
                    options: const [
                      (null, 'All'),
                      (ConsultationType.chat, 'Chat'),
                      (ConsultationType.call, 'Call'),
                      (ConsultationType.video, 'Video'),
                    ],
                    value: _filter,
                    onChanged: (v) => setState(() => _filter = v),
                  ),
                ),
                if (_searchQuery.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(children: [
                      const Icon(Icons.search, size: 16, color: B.mute),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('Searching "$_searchQuery"',
                            overflow: TextOverflow.ellipsis, style: const TextStyle(color: B.mute, fontSize: 13)),
                      ),
                      GestureDetector(
                        onTap: () => setState(() {
                          _searchQuery = '';
                          _searchController.clear();
                        }),
                        child: const Icon(Icons.close, size: 18, color: B.mute, semanticLabel: 'Clear search'),
                      ),
                    ]),
                  ),
                Expanded(
                  child: _buildHistory(
                    _filter == null ? _allHistory : _allHistory.where((c) => c.type == _filter).toList(),
                    switch (_filter) {
                      null => 'No consultations yet',
                      ConsultationType.chat => 'No chats yet',
                      ConsultationType.call => 'No calls yet',
                      ConsultationType.video => 'No video calls yet',
                    },
                  ),
                ),
              ],
            ),
    );
  }

  void _sortList(List<ConsultationHistory> list) {
    switch (_sortBy) {
      case 'date_desc':
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case 'date_asc':
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        break;
      case 'amount_desc':
        list.sort((a, b) => b.amount.compareTo(a.amount));
        break;
      case 'amount_asc':
        list.sort((a, b) => a.amount.compareTo(b.amount));
        break;
    }
  }

  Widget _buildHistory(List<ConsultationHistory> history, String emptyMessage) {
    var filteredHistory = history;
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      filteredHistory = history.where((c) {
        return c.astrologerName.toLowerCase().contains(query) ||
               (c.clientPhone?.toLowerCase().contains(query) ?? false) ||
               (c.clientEmail?.toLowerCase().contains(query) ?? false);
      }).toList();
    }

    if (filteredHistory.isEmpty) {
      return Center(
        child: AmEmpty(
          icon: Icons.history,
          title: _searchQuery.isNotEmpty ? 'No results for "$_searchQuery"' : emptyMessage,
          text: 'Your consultations will appear here',
        ),
      );
    }

    final sortedHistory = List<ConsultationHistory>.from(filteredHistory);
    _sortList(sortedHistory);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [AmGroup(children: [for (final c in sortedHistory) _buildHistoryRow(c)])],
    );
  }

  Widget _buildHistoryRow(ConsultationHistory c) {
    final missed = c.status == ConsultationStatus.cancelled;
    final parts = <String>[
      missed ? 'Missed' : _typeLabel(c.type),
      if (!missed && c.duration.isNotEmpty) c.duration,
      if (c.status == ConsultationStatus.pending) 'Ongoing',
      DateFormat('d MMM').format(c.createdAt),
    ];
    return AmRow(
      icon: _getConsultationIcon(c.type),
      iconTone: _getConsultationTone(c.type),
      title: c.astrologerName,
      subtitle: parts.join(' · '),
      value: missed ? '—' : '₹${c.amount.toStringAsFixed(0)}',
      onTap: () => _viewDetails(c),
    );
  }

  String _typeLabel(ConsultationType t) => switch (t) {
        ConsultationType.call => 'Voice',
        ConsultationType.video => 'Video',
        ConsultationType.chat => 'Chat',
      };

  void _viewDetails(ConsultationHistory consultation) {
    final isAstrologer = _authService.currentUser?.isAstrologer == true;
    final platformCommission = consultation.amount * 0.20; // 20% platform fee
    final astrologerEarnings = consultation.amount * 0.80; // 80% to astrologer
    showAmSheet(
      context,
      title: consultation.astrologerName,
      child: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('${_typeLabel(consultation.type)} · ${DateFormat('d MMM, h:mm a').format(consultation.createdAt)}',
            style: const TextStyle(color: B.mute, fontSize: 13)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
          child: Column(children: [
            _buildDetailRow('Duration', consultation.duration, first: true),
            _buildDetailRow('Status', switch (consultation.status) {
              ConsultationStatus.completed => 'Completed',
              ConsultationStatus.cancelled => 'Missed',
              ConsultationStatus.pending => 'Ongoing',
            }),
            _buildDetailRow(isAstrologer ? 'Total amount' : 'Charged', '₹${consultation.amount.toStringAsFixed(0)}'),
            _buildDetailRow('Platform fee (20%)', '₹${platformCommission.toStringAsFixed(0)}'),
            _buildDetailRow(
              isAstrologer ? 'Your earnings (80%)' : 'Astrologer received',
              '₹${astrologerEarnings.toStringAsFixed(0)}',
              valueColor: isAstrologer ? B.success : null,
            ),
            _buildDetailRow('Session ID', consultation.id),
          ]),
        ),
        if (consultation.rating != null) ...[
          const SizedBox(height: 14),
          Text(isAstrologer ? 'Rating' : 'Your rating', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 5; i++)
              Icon(i < consultation.rating!.round() ? Icons.star_rounded : Icons.star_outline_rounded, color: B.yellow600, size: 28),
          ]),
        ],
        if (consultation.review != null && consultation.review!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(consultation.review!, textAlign: TextAlign.center, style: const TextStyle(color: B.mute, fontSize: 13)),
        ],
        if (!isAstrologer) ...[
          const SizedBox(height: 16),
          AmButton(
            'Consult again',
            icon: Icon(_getConsultationIcon(consultation.type)),
            onPressed: () {
              Navigator.pop(ctx);
              _consultAgain(consultation);
            },
          ),
        ],
      ]),
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? valueColor, bool first = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: first ? null : const BoxDecoration(border: Border(top: BorderSide(color: B.line))),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: B.mute, fontSize: 13)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: valueColor ?? B.ink, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        ],
      ),
    );
  }

  IconData _getConsultationIcon(ConsultationType type) {
    switch (type) {
      case ConsultationType.call:
        return Icons.call_outlined;
      case ConsultationType.video:
        return Icons.videocam_outlined;
      case ConsultationType.chat:
        return Icons.chat_bubble_outline;
    }
  }

  AmTone _getConsultationTone(ConsultationType type) {
    switch (type) {
      case ConsultationType.call:
        return AmTone.danger;
      case ConsultationType.video:
        return AmTone.neutral;
      case ConsultationType.chat:
        return AmTone.warn;
    }
  }

  void _consultAgain(ConsultationHistory consultation) {
    // Navigate to astrologer details page
    if (consultation.astrologerId.isEmpty) {
      showAmToast(context, 'Astrologer details are not available', tone: AmTone.warn);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AstrologerDetailsScreen(
          astrologerId: consultation.astrologerId,
        ),
      ),
    );
  }

  void _showSearchDialog() {
    void clear(BuildContext ctx) {
      _searchController.clear();
      setState(() {
        _searchQuery = '';
      });
      Navigator.pop(ctx);
    }

    showAmSheet<void>(
      context,
      title: 'Search consultations',
      child: (context) => StatefulBuilder(
        builder: (context, setSheet) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AmField(
              label: _isAstrologer ? 'Client name, phone or email' : 'Astrologer name',
              controller: _searchController,
              autofocus: true,
              hint: 'Search',
              prefix: const Icon(Icons.search, color: B.mute),
              suffix: _searchController.text.isNotEmpty
                  ? IconButton(tooltip: 'Clear', icon: const Icon(Icons.clear, color: B.mute), onPressed: () => clear(context))
                  : null,
              // Update UI in sheet
              onChanged: (_) => setSheet(() {}),
            ),
            if (_searchQuery.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text('Current filter: ', style: TextStyle(color: B.mute, fontSize: 12.5)),
                  Chip(
                    label: Text(_searchQuery),
                    onDeleted: () => clear(context),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    backgroundColor: B.yellow50,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            AmButton('Search', onPressed: () {
              setState(() {
                _searchQuery = _searchController.text.trim();
              });
              Navigator.pop(context);
            }),
            const SizedBox(height: 6),
            AmButton('Clear', kind: AmButtonKind.text, onPressed: () => clear(context)),
          ],
        ),
      ),
    );
  }
}

