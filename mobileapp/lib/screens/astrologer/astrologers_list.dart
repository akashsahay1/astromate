import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/design/expert_list_widgets.dart';
import '../../services/api/user_api_service.dart';
import '../../models/astrologer.dart';

enum SortBy { name, callRate, chatRate, rating, experience }

enum FilterBy { all, online, offline }

class AstrologersListScreen extends StatefulWidget {
  final UserApiService userApiService;
  final Function(Astrologer) onAstrologerTap;
  final Function(Astrologer) onStartChat;
  final Function(Astrologer) onStartCall;

  const AstrologersListScreen({super.key, required this.userApiService, required this.onAstrologerTap, required this.onStartChat, required this.onStartCall});

  @override
  State<AstrologersListScreen> createState() => _AstrologersListScreenState();
}

class _AstrologersListScreenState extends State<AstrologersListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _searchDebounce;

  List<Astrologer> _allAstrologers = [];
  List<Astrologer> _filteredAstrologers = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;

  // Filter and sort state
  SortBy _currentSort = SortBy.name;
  FilterBy _currentFilter = FilterBy.all;
  String _searchQuery = '';
  final Set<String> _selectedSkills = {};
  final Set<String> _selectedLanguages = {};
  double _minExperience = 0;
  double _maxExperience = 50; // Increased to accommodate astrologers with high experience

  // Temporary filter state for dialog
  SortBy _tempSort = SortBy.name;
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
    // Cancel previous search if it exists
    _searchDebounce?.cancel();

    // Debounce search by 500ms
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      setState(() {
        _searchQuery = _searchController.text;
        // Reset pagination when search changes
        _currentOffset = 0;
        _hasMore = true;
      });
      // Reload with new search query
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

      // If no data found, fetch from API as fallback
      if (_availableSkills.isEmpty || _availableLanguages.isEmpty) {
        final options = await widget.userApiService.getAstrologerOptions();

        setState(() {
          _availableSkills = options['skills'] ?? [];
          _availableLanguages = options['languages'] ?? [];
        });

        // Save to SharedPreferences for next time
        await prefs.setStringList('astrologer_skills', _availableSkills);
        await prefs.setStringList('astrologer_languages', _availableLanguages);
      }
    } catch (e) {
      // Handle error silently or use proper logging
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
        featuredOnly: false, // full list = every approved astrologer
      );

      final newAstrologers = (astrologersData['astrologers'] as List<dynamic>).map((json) => Astrologer.fromJson(json)).toList();

      // Get has_more from backend response, fallback to checking length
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

    // Apply sorting
    switch (_currentSort) {
      case SortBy.name:
        filtered.sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
        break;
      case SortBy.callRate:
        filtered.sort((a, b) => a.callRate.compareTo(b.callRate));
        break;
      case SortBy.chatRate:
        filtered.sort((a, b) => a.chatRate.compareTo(b.chatRate));
        break;
      case SortBy.rating:
        filtered.sort((a, b) => b.rating.compareTo(a.rating)); // Descending
        break;
      case SortBy.experience:
        filtered.sort((a, b) => b.experienceYears.compareTo(a.experienceYears)); // Descending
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
      appBar: AppBar(
        title: const Text(
          'Astrologers',
          style: TextStyle(color: B.ink, fontSize: 18, fontWeight: FontWeight.w700),
        ),
        backgroundColor: B.bg,
        surfaceTintColor: B.bg,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'Filters',
            icon: const Icon(Icons.tune, color: B.ink),
            onPressed: _showAdvancedFilterDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchController,
              cursorColor: B.red,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: B.surface,
                hintText: 'Search by name or skill',
                hintStyle: const TextStyle(color: B.faint),
                prefixIcon: const Icon(Icons.search, size: 20, color: B.mute),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(B.rField),
                  borderSide: const BorderSide(color: B.line),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(B.rField),
                  borderSide: const BorderSide(color: B.ink, width: 1.5),
                ),
              ),
            ),
          ),
          _buildActiveFilters(),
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

  Widget _buildActiveFilters() {
    List<Widget> activeFilters = [];

    // Add search filter chip
    if (_searchQuery.isNotEmpty) {
      activeFilters.add(
        _buildFilterChip(
          'Search: "$_searchQuery"',
          () => setState(() {
            _searchController.clear();
            _searchQuery = '';
            _applyFiltersAndSort();
          }),
        ),
      );
    }

    // Add sort filter chip (only if not default)
    if (_currentSort != SortBy.name) {
      String sortText = '';
      switch (_currentSort) {
        case SortBy.chatRate:
          sortText = 'Sort: Chat Rate';
          break;
        case SortBy.callRate:
          sortText = 'Sort: Call Rate';
          break;
        case SortBy.rating:
          sortText = 'Sort: Rating';
          break;
        case SortBy.experience:
          sortText = 'Sort: Experience';
          break;
        default:
          sortText = 'Sort: Name';
      }
      activeFilters.add(
        _buildFilterChip(
          sortText,
          () => setState(() {
            _currentSort = SortBy.name;
            _applyFiltersAndSort();
          }),
        ),
      );
    }

    if (_currentFilter != FilterBy.all) {
      activeFilters.add(
        _buildFilterChip(
          _currentFilter == FilterBy.online ? 'Online Only' : 'Offline Only',
          () => setState(() {
            _currentFilter = FilterBy.all;
            _applyFiltersAndSort();
          }),
        ),
      );
    }

    if (_selectedSkills.isNotEmpty) {
      activeFilters.add(
        _buildFilterChip(
          'Skills: ${_selectedSkills.take(2).join(", ")}${_selectedSkills.length > 2 ? "+${_selectedSkills.length - 2}" : ""}',
          () => setState(() {
            _selectedSkills.clear();
            _applyFiltersAndSort();
          }),
        ),
      );
    }

    if (_selectedLanguages.isNotEmpty) {
      activeFilters.add(
        _buildFilterChip(
          'Languages: ${_selectedLanguages.take(2).join(", ")}${_selectedLanguages.length > 2 ? "+${_selectedLanguages.length - 2}" : ""}',
          () => setState(() {
            _selectedLanguages.clear();
            _applyFiltersAndSort();
          }),
        ),
      );
    }

    if (_minExperience > 0 || _maxExperience < 20) {
      String experienceText = 'Experience: ${_minExperience.toInt()}-${_maxExperience.toInt()} years';

      activeFilters.add(
        _buildFilterChip(
          experienceText,
          () => setState(() {
            _minExperience = 0;
            _maxExperience = 20;
            _applyFiltersAndSort();
          }),
        ),
      );
    }

    if (activeFilters.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Active Filters:',
                style: TextStyle(fontSize: 12, color: B.mute, fontWeight: FontWeight.w500),
              ),
              if (activeFilters.isNotEmpty)
                TextButton(
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                      _currentSort = SortBy.name;
                      _currentFilter = FilterBy.all;
                      _selectedSkills.clear();
                      _selectedLanguages.clear();
                      _minExperience = 0;
                      _maxExperience = 20;
                    });
                    _applyFiltersAndSort();
                  },
                  child: Text('Clear All', style: TextStyle(color: B.red, fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: activeFilters),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, VoidCallback onRemove) {
    return Chip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      deleteIcon: const Icon(Icons.close, size: 16),
      onDeleted: onRemove,
      backgroundColor: B.red50,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      deleteIconColor: B.red,
      labelStyle: TextStyle(color: B.red),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.people_outline, size: 64, color: B.mute),
          const SizedBox(height: 16),
          Text(
            'No astrologers found',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: B.mute),
          ),
          const SizedBox(height: 8),
          Text(
            'Try adjusting your search or filters',
            style: TextStyle(fontSize: 14, color: B.mute),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          AmButton(
            'Clear all filters',
            expand: false,
            onPressed: () {
              _searchController.clear();
              setState(() {
                _currentFilter = FilterBy.all;
                _selectedSkills.clear();
                _selectedLanguages.clear();
                _minExperience = 0;
                _maxExperience = 20;
              });
              _applyFiltersAndSort();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAstrologersList() {
    return RefreshIndicator(
      onRefresh: () => _loadAstrologers(refresh: true),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.all(16),
        itemCount: _filteredAstrologers.length + (_getFooterItemCount()),
        itemBuilder: (context, index) {
          if (index == _filteredAstrologers.length) {
            // Show loading indicator or end message
            if (_isLoadingMore) {
              return const Center(
                child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()),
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
          return Padding(padding: const EdgeInsets.only(bottom: 12), child: _buildAstrologerCard(astrologer));
        },
      ),
    );
  }

  int _getFooterItemCount() {
    if (_isLoadingMore) return 1;
    if (!_hasMore && _filteredAstrologers.isNotEmpty) return 1;
    return 0;
  }

  // Same expert card as the Call / Chat tabs (approved design); profile has the other actions
  Widget _buildAstrologerCard(Astrologer astrologer) =>
      ExpertCard(astrologer: astrologer, rate: astrologer.callRate, actionLabel: 'Call', onTap: () => widget.onAstrologerTap(astrologer), onAction: () => widget.onStartCall(astrologer));

  void _showAdvancedFilterDialog() {
    // Initialize temp values with current values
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
            // Search Section
            Text(
              'Search',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by name, skills, languages...',
                prefixIcon: const Icon(Icons.search, color: B.red),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: B.line),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
            ),

            const SizedBox(height: 15),

            // Sort Section
            Text(
              'Sort By',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink),
            ),
            const SizedBox(height: 5),
            Column(
              children: [
                _buildSortRadioTile('Name (A-Z)', SortBy.name, setDialogState),
                _buildSortRadioTile('Chat Rate (Low to High)', SortBy.chatRate, setDialogState),
                _buildSortRadioTile('Call Rate (Low to High)', SortBy.callRate, setDialogState),
                _buildSortRadioTile('Rating (High to Low)', SortBy.rating, setDialogState),
                _buildSortRadioTile('Experience (High to Low)', SortBy.experience, setDialogState),
              ],
            ),

            const SizedBox(height: 15),

            // Availability Filter
            Text(
              'Availability',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink),
            ),
            const SizedBox(height: 5),
            Column(
              children: [
                _buildFilterRadioTile('All', FilterBy.all, setDialogState),
                _buildFilterRadioTile('Online Only', FilterBy.online, setDialogState),
                _buildFilterRadioTile('Offline Only', FilterBy.offline, setDialogState),
              ],
            ),

            const SizedBox(height: 15),

            // Skills Filter with Toggle Switches
            Text(
              'Skills (${_availableSkills.length})',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink),
            ),
            const SizedBox(height: 5),
            if (_availableSkills.isEmpty) Text('Loading skills...', style: TextStyle(color: B.mute)) else ..._availableSkills.map((skill) => _buildSkillToggleTile(skill, setDialogState)),

            const SizedBox(height: 15),

            // Languages Filter with Toggle Switches
            Text(
              'Languages (${_availableLanguages.length})',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink),
            ),
            const SizedBox(height: 5),
            if (_availableLanguages.isEmpty)
              Text('Loading languages...', style: TextStyle(color: B.mute))
            else
              ..._availableLanguages.map((language) => _buildLanguageToggleTile(language, setDialogState)),

            const SizedBox(height: 15),

            // Experience Range
            Text(
              'Experience Range',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: B.ink),
            ),
            const SizedBox(height: 8),
            Text(
              '${_tempMinExperience.toInt()} - ${_tempMaxExperience.toInt()} years',
              style: TextStyle(color: B.red, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            RangeSlider(
              values: RangeValues(_tempMinExperience, _tempMaxExperience),
              min: 0,
              max: 50,
              divisions: 25,
              activeColor: B.red,
              inactiveColor: B.line,
              labels: RangeLabels('${_tempMinExperience.toInt()}', '${_tempMaxExperience.toInt()}'),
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
                  // Reset pagination when filters change
                  _currentOffset = 0;
                  _hasMore = true;
                });
                Navigator.pop(context);
                // Reload from beginning with new filters
                _loadAstrologers(refresh: true);
              },
            ),
            const SizedBox(height: 6),
            AmButton(
              'Clear all',
              kind: AmButtonKind.text,
              onPressed: () {
                setDialogState(() {
                  _tempSort = SortBy.name;
                  _tempFilter = FilterBy.all;
                  _tempSelectedSkills.clear();
                  _tempSelectedLanguages.clear();
                  _tempMinExperience = 0;
                  _tempMaxExperience = 50;
                });
                setState(() {
                  _currentSort = SortBy.name;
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
                // Reload from beginning without filters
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

  Widget _buildSortRadioTile(String title, SortBy value, StateSetter setDialogState) => _choiceRow(title, _tempSort == value, () => setDialogState(() => _tempSort = value));

  Widget _buildFilterRadioTile(String title, FilterBy value, StateSetter setDialogState) => _choiceRow(title, _tempFilter == value, () => setDialogState(() => _tempFilter = value));

  Widget _buildSkillToggleTile(String skill, StateSetter setDialogState) {
    final isSelected = _tempSelectedSkills.contains(skill);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(skill, style: TextStyle(fontSize: 14, color: B.ink)),
          ),
          Transform.scale(
            scale: 0.8,
            child: Switch(
              value: isSelected,
              onChanged: (value) => setDialogState(() {
                if (value) {
                  _tempSelectedSkills.add(skill);
                } else {
                  _tempSelectedSkills.remove(skill);
                }
              }),
              activeThumbColor: B.red,
              activeTrackColor: B.red.withValues(alpha: 0.3),
              inactiveThumbColor: B.faint,
              inactiveTrackColor: B.line,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageToggleTile(String language, StateSetter setDialogState) {
    final isSelected = _tempSelectedLanguages.contains(language);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(language, style: TextStyle(fontSize: 14, color: B.ink)),
          ),
          Transform.scale(
            scale: 0.8,
            child: Switch(
              value: isSelected,
              onChanged: (value) => setDialogState(() {
                if (value) {
                  _tempSelectedLanguages.add(language);
                } else {
                  _tempSelectedLanguages.remove(language);
                }
              }),
              activeThumbColor: B.red,
              activeTrackColor: B.red.withValues(alpha: 0.3),
              inactiveThumbColor: B.faint,
              inactiveTrackColor: B.line,
            ),
          ),
        ],
      ),
    );
  }
}
