import 'package:material_ui/material_ui.dart';
import '../../common/design/expert_list_widgets.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/expert_list_top.dart';
import '../../services/api/user_api_service.dart';
import '../../models/astrologer.dart';

enum SortBy { recommended, name, rating, experience }

enum FilterBy { all, online, offline }

/// Chat tab list (customer home).
class AstrologersChatScreen extends StatelessWidget {
  final UserApiService userApiService;
  final ValueChanged<Astrologer> onAstrologerTap;
  final ValueChanged<Astrologer> onStartChat;
  const AstrologersChatScreen({super.key, required this.userApiService, required this.onAstrologerTap, required this.onStartChat});

  @override
  Widget build(BuildContext context) =>
      ExpertListScreen(chat: true, userApiService: userApiService, onAstrologerTap: onAstrologerTap, onStart: onStartChat);
}

/// The astrologer list behind the Chat and Call tabs; [chat] picks the rate, labels and note.
class ExpertListScreen extends StatefulWidget {
  final bool chat;
  final UserApiService userApiService;
  final ValueChanged<Astrologer> onAstrologerTap;
  final ValueChanged<Astrologer> onStart;

  const ExpertListScreen({super.key, required this.chat, required this.userApiService, required this.onAstrologerTap, required this.onStart});

  @override
  State<ExpertListScreen> createState() => _ExpertListScreenState();
}

class _ExpertListScreenState extends State<ExpertListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Astrologer> _allAstrologers = [];
  List<Astrologer> _filteredAstrologers = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;

  // Filter and sort state
  SortBy _currentSort = SortBy.recommended;
  FilterBy _currentFilter = FilterBy.all;
  String _searchQuery = '';
  String? _selectedSkill;
  double _minExperience = 0;
  double _maxExperience = 50;

  // Temporary filter state for the sheet
  SortBy _tempSort = SortBy.recommended;
  FilterBy _tempFilter = FilterBy.all;
  double _tempMinExperience = 0;
  double _tempMaxExperience = 50;

  // Pagination
  int _currentOffset = 0;
  final int _limit = 20;
  bool _hasMore = true;
  int _request = 0; // a refresh makes an in-flight load-more stale

  List<String> _availableSkills = [];

  String get _label => widget.chat ? 'Chat' : 'Call';
  double _rate(Astrologer a) => widget.chat ? a.chatRate : a.callRate; // shown on the card, never used to sort

  bool get _filtering =>
      _searchQuery.isNotEmpty || _selectedSkill != null || _currentFilter != FilterBy.all || _minExperience > 0 || _maxExperience < 50;

  @override
  void initState() {
    super.initState();
    _loadAstrologers(refresh: true);
    _scrollController.addListener(_onScroll);
    _searchController.addListener(_onSearchChanged);
    _loadSkillOptions();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) _loadMoreAstrologers();
  }

  // The listener also fires on cursor/selection moves; only a changed query re-filters
  void _onSearchChanged() {
    final q = _searchController.text.trim();
    if (q == _searchQuery) return;
    _searchQuery = q;
    _applyFiltersAndSort();
  }

  Future<void> _loadSkillOptions() async {
    try {
      final options = await widget.userApiService.getAstrologerOptions(); // cached by the service
      if (mounted) setState(() => _availableSkills = options['skills'] ?? []);
    } catch (_) {/* no skill chips; the list still works */}
  }

  Future<void> _loadAstrologers({bool refresh = false}) async {
    final request = refresh ? ++_request : _request;
    if (refresh) {
      setState(() {
        _currentOffset = 0;
        _hasMore = true;
        _isLoading = true;
        _isLoadingMore = false;
      });
    }

    try {
      final data = await widget.userApiService.getAvailableAstrologers(limit: _limit, offset: _currentOffset, onlineOnly: false, featuredOnly: false);
      if (!mounted || request != _request) return;
      final page = (data['astrologers'] as List<dynamic>).map((json) => Astrologer.fromJson(json)).toList();
      setState(() {
        _allAstrologers = refresh ? page : [..._allAstrologers, ...page];
        _currentOffset += page.length;
        _hasMore = data['has_more'] as bool? ?? (page.length == _limit);
        _isLoading = false;
        _isLoadingMore = false;
      });
      _applyFiltersAndSort();
    } catch (_) {
      if (mounted && request == _request) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _loadMoreAstrologers() async {
    if (_isLoading || _isLoadingMore || !_hasMore) return;
    setState(() => _isLoadingMore = true);
    await _loadAstrologers();
  }

  void _applyFiltersAndSort() {
    final q = _searchQuery.toLowerCase();
    final filtered = _allAstrologers.where((a) {
      if (q.isNotEmpty &&
          !(a.fullName.toLowerCase().contains(q) ||
              a.displayName.toLowerCase().contains(q) ||
              a.skillsText.toLowerCase().contains(q) ||
              a.languagesText.toLowerCase().contains(q))) {
        return false;
      }
      if (_currentFilter == FilterBy.online && !a.isOnline) return false;
      if (_currentFilter == FilterBy.offline && a.isOnline) return false;
      if (_selectedSkill != null && !a.skills.contains(_selectedSkill)) return false;
      return a.experienceYears >= _minExperience && a.experienceYears <= _maxExperience;
    }).toList();

    // Online experts always first; then the chosen order. Recommended keeps the server's order
    // (featured, then newest), using the original position so equal items never shuffle. Never by price.
    final pos = {for (var i = 0; i < filtered.length; i++) filtered[i]: i};
    int by(Astrologer a, Astrologer b) => switch (_currentSort) {
          SortBy.recommended => 0,
          SortBy.name => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
          SortBy.rating => b.rating.compareTo(a.rating),
          SortBy.experience => b.experienceYears.compareTo(a.experienceYears),
        };
    filtered.sort((a, b) {
      final online = (b.isOnline ? 1 : 0) - (a.isOnline ? 1 : 0);
      if (online != 0) return online;
      final c = by(a, b);
      return c != 0 ? c : pos[a]!.compareTo(pos[b]!);
    });

    setState(() => _filteredAstrologers = filtered);
    // ponytail: search and filters run on the app, so while one is on, fetch every page (the server
    // list is small). Move them to the available endpoint if it grows past a few hundred.
    if (_filtering) _loadMoreAstrologers();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExpertListTop(
            title: _label,
            searchController: _searchController,
            skills: _availableSkills.take(6).toList(),
            selectedSkill: _selectedSkill,
            filterActive: _currentFilter != FilterBy.all || _minExperience > 0 || _maxExperience < 50,
            onSkill: (s) {
              _selectedSkill = s;
              if (s == null) {
                _currentFilter = FilterBy.all;
                _minExperience = 0;
                _maxExperience = 50;
              }
              _applyFiltersAndSort();
            },
            onFilter: _showAdvancedFilterDialog,
          ),
          if (widget.chat)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: AmNote('Chats are charged per minute from your wallet. End the chat any time.', icon: Icons.chat_bubble_outline),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: B.red))
                : _filteredAstrologers.isEmpty && !(_filtering && _hasMore)
                ? const Center(child: AmEmpty(icon: Icons.person_search, title: 'No astrologers found', text: 'Try adjusting your filters or search'))
                : _buildAstrologersList(),
          ),
        ],
      ),
    );
  }

  Widget _buildAstrologersList() {
    final footer = _isLoadingMore || (!_hasMore && _filteredAstrologers.isNotEmpty);
    return RefreshIndicator(
      onRefresh: () => _loadAstrologers(refresh: true),
      color: B.red,
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
        itemCount: _filteredAstrologers.length + (footer ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _filteredAstrologers.length) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _isLoadingMore
                    ? const CircularProgressIndicator(color: B.red)
                    : const Text('No more astrologers to load', style: TextStyle(color: B.mute, fontSize: 14)),
              ),
            );
          }
          final astrologer = _filteredAstrologers[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ExpertCard(
              astrologer: astrologer,
              rate: _rate(astrologer),
              actionLabel: _label,
              onTap: () => widget.onAstrologerTap(astrologer),
              onAction: () => widget.onStart(astrologer),
            ),
          );
        },
      ),
    );
  }

  void _showAdvancedFilterDialog() {
    _tempSort = _currentSort;
    _tempFilter = _currentFilter;
    _tempMinExperience = _minExperience;
    _tempMaxExperience = _maxExperience;
    const heading = TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink);

    showAmSheet<void>(
      context,
      title: 'Filter and sort',
      child: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Sort By', style: heading),
            const SizedBox(height: 8),
            _buildSortOption('Recommended', SortBy.recommended, setDialogState),
            _buildSortOption('Name (A-Z)', SortBy.name, setDialogState),
            _buildSortOption('Rating (High to Low)', SortBy.rating, setDialogState),
            _buildSortOption('Experience (High to Low)', SortBy.experience, setDialogState),
            const SizedBox(height: 16),
            const Text('Availability', style: heading),
            const SizedBox(height: 8),
            _buildFilterOption('All', FilterBy.all, setDialogState),
            _buildFilterOption('Online Only', FilterBy.online, setDialogState),
            _buildFilterOption('Offline Only', FilterBy.offline, setDialogState),
            const SizedBox(height: 16),
            const Text('Experience', style: heading),
            const SizedBox(height: 8),
            Text('${_tempMinExperience.toInt()} - ${_tempMaxExperience.toInt()} years', style: const TextStyle(color: B.red)),
            RangeSlider(
              values: RangeValues(_tempMinExperience, _tempMaxExperience),
              min: 0,
              max: 50,
              divisions: 25,
              activeColor: B.red,
              inactiveColor: B.line,
              labels: RangeLabels(_tempMinExperience.toInt().toString(), _tempMaxExperience.toInt().toString()),
              onChanged: (values) => setDialogState(() {
                _tempMinExperience = values.start;
                _tempMaxExperience = values.end;
              }),
            ),
            const SizedBox(height: 16),
            AmButton(
              'Apply',
              onPressed: () {
                _currentSort = _tempSort;
                _currentFilter = _tempFilter;
                _minExperience = _tempMinExperience;
                _maxExperience = _tempMaxExperience;
                Navigator.pop(context);
                _applyFiltersAndSort();
              },
            ),
            const SizedBox(height: 6),
            AmButton(
              'Clear all',
              kind: AmButtonKind.text,
              onPressed: () {
                _currentSort = SortBy.recommended;
                _currentFilter = FilterBy.all;
                _selectedSkill = null;
                _minExperience = 0;
                _maxExperience = 50;
                Navigator.pop(context);
                _searchController.clear(); // its listener re-filters only if the query changed
                _applyFiltersAndSort();
              },
            ),
          ],
        ),
      ),
    );
  }

  // Radio-style choice row for the filter sheet
  Widget _choiceRow(String title, bool selected, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Row(children: [
            Expanded(child: Text(title, style: TextStyle(fontSize: 14, color: B.ink, fontWeight: selected ? FontWeight.w600 : FontWeight.w400))),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 20, color: selected ? B.red : B.faint),
          ]),
        ),
      );

  Widget _buildSortOption(String title, SortBy value, StateSetter setDialogState) => _choiceRow(title, _tempSort == value, () => setDialogState(() => _tempSort = value));

  Widget _buildFilterOption(String title, FilterBy value, StateSetter setDialogState) => _choiceRow(title, _tempFilter == value, () => setDialogState(() => _tempFilter = value));
}
