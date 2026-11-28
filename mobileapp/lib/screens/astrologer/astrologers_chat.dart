import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../common/design/expert_list_widgets.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../widgets/home/expert_list_top.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api/user_api_service.dart';
import '../../models/astrologer.dart';

enum SortBy { name, chatRate, rating, experience }

enum FilterBy { all, online, offline }

class AstrologersChatScreen extends StatefulWidget {
  final UserApiService userApiService;
  final Function(Astrologer) onAstrologerTap;
  final Function(Astrologer) onStartChat;

  const AstrologersChatScreen({super.key, required this.userApiService, required this.onAstrologerTap, required this.onStartChat});

  @override
  State<AstrologersChatScreen> createState() => _AstrologersChatScreenState();
}

class _AstrologersChatScreenState extends State<AstrologersChatScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _searchDebounce;

  List<Astrologer> _allAstrologers = [];
  List<Astrologer> _filteredAstrologers = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;

  // Filter and sort state
  SortBy _currentSort = SortBy.chatRate;
  FilterBy _currentFilter = FilterBy.all;
  String _searchQuery = '';
  final Set<String> _selectedSkills = {};
  final Set<String> _selectedLanguages = {};
  double _minExperience = 0;
  double _maxExperience = 50;

  // Temporary filter state for dialog
  SortBy _tempSort = SortBy.chatRate;
  FilterBy _tempFilter = FilterBy.all;
  final Set<String> _tempSelectedSkills = {};
  final Set<String> _tempSelectedLanguages = {};
  double _tempMinExperience = 0;
  double _tempMaxExperience = 50;

  // Pagination
  int _currentOffset = 0;
  final int _limit = 20;
  bool _hasMore = true;

  // Available filter options
  List<String> _availableSkills = [];
  List<String> _availableLanguages = [];

  @override
  void initState() {
    super.initState();
    _loadAstrologers();
    _scrollController.addListener(_onScroll);
    _searchController.addListener(_onSearchChanged);
    _loadSkillOptions();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      if (!_isLoadingMore && _hasMore && !_isLoading) {
        _loadMoreAstrologers();
      }
    }
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      setState(() {
        _searchQuery = _searchController.text;
        _currentOffset = 0;
        _hasMore = true;
      });
      _loadAstrologers(refresh: true);
    });
  }

  Future<void> _loadSkillOptions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final skills = prefs.getStringList('astrologer_skills') ?? [];
      final languages = prefs.getStringList('astrologer_languages') ?? [];

      setState(() {
        _availableSkills = skills;
        _availableLanguages = languages;
      });

      if (_availableSkills.isEmpty || _availableLanguages.isEmpty) {
        final options = await widget.userApiService.getAstrologerOptions();
        setState(() {
          _availableSkills = options['skills'] ?? [];
          _availableLanguages = options['languages'] ?? [];
        });

        await prefs.setStringList('astrologer_skills', _availableSkills);
        await prefs.setStringList('astrologer_languages', _availableLanguages);
      }
    } catch (e) {
      // Handle error silently
    }
  }

  Future<void> _loadAstrologers({bool refresh = false}) async {
    if (refresh) {
      setState(() {
        _currentOffset = 0;
        _hasMore = true;
        _isLoading = true;
        _allAstrologers.clear();
        _filteredAstrologers.clear();
      });
    }

    try {
      final astrologersData = await widget.userApiService.getAvailableAstrologers(
        limit: _limit,
        offset: refresh ? 0 : _currentOffset,
        onlineOnly: false,
        featuredOnly: false, // Show all astrologers, not just featured
      );

      final newAstrologers = (astrologersData['astrologers'] as List<dynamic>).map((json) => Astrologer.fromJson(json)).toList();

      final hasMore = astrologersData['has_more'] as bool? ?? (newAstrologers.length == _limit);

      setState(() {
        if (refresh) {
          _allAstrologers = newAstrologers;
          _currentOffset = newAstrologers.length;
        } else {
          _allAstrologers.addAll(newAstrologers);
          _currentOffset += newAstrologers.length;
        }
        _hasMore = hasMore;
        _isLoading = false;
        _isLoadingMore = false;
      });

      _applyFiltersAndSort();
    } catch (e) {
      debugPrint('Error loading astrologers: $e');
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _loadMoreAstrologers() async {
    if (_isLoadingMore || !_hasMore) return;

    setState(() {
      _isLoadingMore = true;
    });

    await _loadAstrologers();
  }

  void _applyFiltersAndSort() {
    List<Astrologer> filtered = List.from(_allAstrologers);

    // Apply search filter
    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((astrologer) {
        return astrologer.fullName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            astrologer.displayName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            astrologer.skillsText.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            astrologer.languagesText.toLowerCase().contains(_searchQuery.toLowerCase());
      }).toList();
    }

    // Apply online/offline filter
    if (_currentFilter == FilterBy.online) {
      filtered = filtered.where((astrologer) => astrologer.isOnline).toList();
    } else if (_currentFilter == FilterBy.offline) {
      filtered = filtered.where((astrologer) => !astrologer.isOnline).toList();
    }

    // Apply skill filter
    if (_selectedSkills.isNotEmpty) {
      filtered = filtered.where((astrologer) => _selectedSkills.any((skill) => astrologer.skills.contains(skill))).toList();
    }

    // Apply language filter
    if (_selectedLanguages.isNotEmpty) {
      filtered = filtered.where((astrologer) => _selectedLanguages.any((language) => astrologer.languages.contains(language))).toList();
    }

    // Apply experience filter
    filtered = filtered.where((astrologer) => astrologer.experienceYears >= _minExperience && astrologer.experienceYears <= _maxExperience).toList();

    // Apply sorting - default to chat rate for chat screen
    switch (_currentSort) {
      case SortBy.name:
        filtered.sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
        break;
      case SortBy.chatRate:
        filtered.sort((a, b) => a.chatRate.compareTo(b.chatRate));
        break;
      case SortBy.rating:
        filtered.sort((a, b) => b.rating.compareTo(a.rating));
        break;
      case SortBy.experience:
        filtered.sort((a, b) => b.experienceYears.compareTo(a.experienceYears));
        break;
    }

    setState(() {
      _filteredAstrologers = filtered;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExpertListTop(
            title: 'Chat',
            searchController: _searchController,
            skills: _availableSkills.take(6).toList(),
            selectedSkill: _selectedSkills.length == 1 ? _selectedSkills.first : null,
            filterActive: _selectedLanguages.isNotEmpty || _selectedSkills.length > 1 || _currentFilter != FilterBy.all || _minExperience > 0 || _maxExperience < 50,
            onSkill: (s) {
              setState(() {
                _selectedSkills.clear();
                if (s != null) _selectedSkills.add(s);
                if (s == null) {
                  _selectedLanguages.clear();
                  _currentFilter = FilterBy.all;
                  _minExperience = 0;
                  _maxExperience = 50;
                }
              });
              _applyFiltersAndSort();
            },
            onFilter: _showAdvancedFilterDialog,
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: AmNote('Chats are charged per minute from your wallet. End the chat any time.', icon: Icons.chat_bubble_outline),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: B.red))
                : _filteredAstrologers.isEmpty
                ? _buildEmptyState()
                : _buildAstrologersList(),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: AmEmpty(icon: Icons.person_search, title: 'No astrologers found', text: 'Try adjusting your filters or search'),
    );
  }

  Widget _buildAstrologersList() {
    return RefreshIndicator(
      onRefresh: () => _loadAstrologers(refresh: true),
      color: B.red,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
        itemCount: _filteredAstrologers.length + (_getFooterItemCount()),
        itemBuilder: (context, index) {
          if (index == _filteredAstrologers.length) {
            if (_isLoadingMore) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(color: B.red),
                ),
              );
            } else if (!_hasMore && _filteredAstrologers.isNotEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('No more astrologers to load', style: TextStyle(color: B.mute, fontSize: 14)),
                ),
              );
            }
          }

          final astrologer = _filteredAstrologers[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ExpertCard(astrologer: astrologer, rate: astrologer.chatRate, actionLabel: 'Chat', onTap: () => widget.onAstrologerTap(astrologer), onAction: () => widget.onStartChat(astrologer)),
          );
        },
      ),
    );
  }

  int _getFooterItemCount() {
    if (_isLoadingMore) return 1;
    if (!_hasMore && _filteredAstrologers.isNotEmpty) return 1;
    return 0;
  }

  void _showAdvancedFilterDialog() {
    // Copy current filters to temp
    _tempSort = _currentSort;
    _tempFilter = _currentFilter;
    _tempSelectedSkills.clear();
    _tempSelectedSkills.addAll(_selectedSkills);
    _tempSelectedLanguages.clear();
    _tempSelectedLanguages.addAll(_selectedLanguages);
    _tempMinExperience = _minExperience;
    _tempMaxExperience = _maxExperience;

    showAmSheet<void>(
      context,
      title: 'Filter and sort',
      child: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Sort Section
            Text(
              'Sort By',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink),
            ),
            const SizedBox(height: 8),
            _buildSortOption('Name (A-Z)', SortBy.name, setDialogState),
            _buildSortOption('Chat Rate (Low to High)', SortBy.chatRate, setDialogState),
            _buildSortOption('Rating (High to Low)', SortBy.rating, setDialogState),
            _buildSortOption('Experience (High to Low)', SortBy.experience, setDialogState),

            const SizedBox(height: 16),

            // Availability Filter
            Text(
              'Availability',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink),
            ),
            const SizedBox(height: 8),
            _buildFilterOption('All', FilterBy.all, setDialogState),
            _buildFilterOption('Online Only', FilterBy.online, setDialogState),
            _buildFilterOption('Offline Only', FilterBy.offline, setDialogState),

            const SizedBox(height: 16),

            // Experience Range
            Text(
              'Experience',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink),
            ),
            const SizedBox(height: 8),
            Text('${_tempMinExperience.toInt()} - ${_tempMaxExperience.toInt()} years', style: TextStyle(color: B.red)),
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
                setState(() {
                  _currentSort = _tempSort;
                  _currentFilter = _tempFilter;
                  _selectedSkills.clear();
                  _selectedSkills.addAll(_tempSelectedSkills);
                  _selectedLanguages.clear();
                  _selectedLanguages.addAll(_tempSelectedLanguages);
                  _minExperience = _tempMinExperience;
                  _maxExperience = _tempMaxExperience;
                  _currentOffset = 0;
                  _hasMore = true;
                });
                Navigator.pop(context);
                _loadAstrologers(refresh: true);
              },
            ),
            const SizedBox(height: 6),
            AmButton(
              'Clear all',
              kind: AmButtonKind.text,
              onPressed: () {
                setDialogState(() {
                  _tempSort = SortBy.chatRate;
                  _tempFilter = FilterBy.all;
                  _tempSelectedSkills.clear();
                  _tempSelectedLanguages.clear();
                  _tempMinExperience = 0;
                  _tempMaxExperience = 50;
                });
                setState(() {
                  _currentSort = SortBy.chatRate;
                  _currentFilter = FilterBy.all;
                  _selectedSkills.clear();
                  _selectedLanguages.clear();
                  _minExperience = 0;
                  _maxExperience = 50;
                  _currentOffset = 0;
                  _hasMore = true;
                });
                _searchController.clear();
                Navigator.pop(context);
                _loadAstrologers(refresh: true);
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
