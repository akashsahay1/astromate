import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../common/utils/error_handler.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/design/expert_list_widgets.dart' show LiveStatus, statusDot;
import '../../models/astrologer.dart';
import '../../services/api/user_api_service.dart';
import '../../services/api/reviews_api_service.dart';
import '../../services/service_locator.dart';
import '../../services/auth/auth_service.dart';
import '../../services/chat/chat_service.dart';
import '../../services/call/call_service.dart';
import '../../services/wallet/wallet_service.dart';
import '../../services/socket/socket_service.dart';
import '../../models/call.dart';
import '../../common/utils/format.dart' show absoluteUrl;
import 'package:share_plus/share_plus.dart';
import '../consultation/chat.dart';
import '../wallet/wallet.dart';
import '../consultation/active_call.dart';

class AstrologerDetailsScreen extends StatefulWidget {
  final Astrologer? astrologer;
  final String? astrologerId;

  const AstrologerDetailsScreen({
    super.key, 
    this.astrologer,
    this.astrologerId,
  }) : assert(astrologer != null || astrologerId != null, 'Either astrologer or astrologerId must be provided');

  @override
  State<AstrologerDetailsScreen> createState() => _AstrologerDetailsScreenState();
}

class _AstrologerDetailsScreenState extends State<AstrologerDetailsScreen> {
  Astrologer? _astrologer;
  bool _isLoading = false;
  bool _isAboutExpanded = false;
  bool _canAddReview = false;
  bool _hasUserReviewed = false;
  List<Map<String, dynamic>> _reviews = [];

  late final WalletService _walletService;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _reviewFormKey = GlobalKey();
  bool _showAllReviews = false;
  int _selectedRating = 0;
  final TextEditingController _reviewController = TextEditingController();
  bool _isSubmittingReview = false;
  bool _isEditMode = false;
  String? _editingReviewId;

  @override
  void initState() {
    super.initState();
    
    // Initialize services
    _walletService = getIt<WalletService>();
    
    // Set initial astrologer if provided
    _astrologer = widget.astrologer;
    
    // Load astrologer data if only ID is provided
    if (_astrologer == null && widget.astrologerId != null) {
      _loadAstrologerData();
    } else if (_astrologer != null) {
      _loadReviews();
      _refreshAstrologer(); // the list's copy can be stale (rating, skills, languages)
    }
  }

  @override
  void dispose() {
    _reviewController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAstrologerData() async {
    if (widget.astrologerId == null) return;
    
    setState(() {
      _isLoading = true;
    });
    
    try {
      // Fetch astrologer details from API
      final userApiService = getIt<UserApiService>();
      _astrologer = await userApiService.getAstrologerById(widget.astrologerId!);
      
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        _loadReviews();
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false); // build shows "Couldn't load" + Try again
    }
  }

  /// Fresh profile (rating, review count, skills…) without the loading screen.
  Future<void> _refreshAstrologer() async {
    try {
      final fresh = await getIt<UserApiService>().getAstrologerById(_astrologer!.id);
      if (mounted) setState(() => _astrologer = fresh);
    } catch (_) {/* keep what we have */}
  }

  Future<void> _loadReviews() async {
    final api = getIt<ReviewsApiService>();
    final result = await api.getAstrologerReviews(_astrologer!.id);
    if (mounted) setState(() => _reviews = result['success'] == true ? (result['reviews'] as List).cast<Map<String, dynamic>>() : []);
    await _checkReviewEligibility();
  }

  Future<void> _checkReviewEligibility() async {
    if (getIt<AuthService>().currentUser == null) return;
    final result = await getIt<ReviewsApiService>().checkReviewEligibility(_astrologer!.id);
    if (!mounted) return;
    final ok = result['success'] == true;
    setState(() {
      _canAddReview = ok && result['canAddReview'] == true;
      _hasUserReviewed = ok && result['hasUserReviewed'] == true;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Show loading spinner if astrologer data is being loaded
    if (_isLoading || _astrologer == null) {
      return Scaffold(
        backgroundColor: B.bg,
        appBar: AppBar(
          backgroundColor: B.bg,
          surfaceTintColor: B.bg,
          leading: IconButton(tooltip: 'Back',
            icon: const Icon(Icons.arrow_back, color: B.ink),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        // Load failed: say so with a retry (it used to spin forever)
        body: !_isLoading && _astrologer == null && widget.astrologerId != null
            ? Center(
                child: AmEmpty(
                  icon: Icons.wifi_off_rounded,
                  title: "Couldn't load this astrologer",
                  text: 'Check your connection and try again.',
                  action: AmButton('Try again', small: true, onPressed: _loadAstrologerData),
                ),
              )
            : const Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(B.red),
                ),
              ),
      );
    }

    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        backgroundColor: B.bg,
        surfaceTintColor: B.bg,
        elevation: 0,
        leading: IconButton(tooltip: 'Back',
          icon: const Icon(Icons.arrow_back, color: B.ink),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(tooltip: 'Share',
            icon: const Icon(Icons.ios_share, color: B.ink),
            onPressed: _shareAstrologer,
          ),
        ],
      ),
      body: SingleChildScrollView(
        controller: _scrollController,
        child: Column(
          children: [
            _buildDesignProfileCard(),
            _buildReviewsSection(),
            if ((_canAddReview && !_hasUserReviewed) || _isEditMode)
              _buildAddReviewSection(),
            const SizedBox(height: 24),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomActionBar(),
    );
  }

  // Approved design: centred avatar, username title, badges, three stats, About card
  Widget _buildDesignProfileCard() {
    final a = _astrologer!;
    final about = (a.bio ?? '').trim();
    Widget stat(String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
            child: Column(children: [
              Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: B.ink)),
              Text(label, style: const TextStyle(fontSize: 11.5, color: B.mute)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Stack(children: [
            Container(
              width: 96,
              height: 96,
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: B.yellow, shape: BoxShape.circle),
              child: ClipOval(child: _buildProfileImage()),
            ),
            Positioned(
              right: 6,
              bottom: 6,
              child: LiveStatus(a, (st) => statusDot(st) == null
                  ? const SizedBox.shrink()
                  : Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(color: statusDot(st), shape: BoxShape.circle, border: Border.all(color: B.bg, width: 2.5)),
                    )),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(
            child: Text(a.displayName,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: B.ink)),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.verified_outlined, size: 18, color: B.success),
        ]),
        if (a.skills.isNotEmpty)
          Text(a.skills.take(3).join(', '),
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: B.mute)),
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
          LiveStatus(a, (st) => switch (st) {
                'online' => const AmBadge('Online', tone: AmTone.success),
                'busy' => const AmBadge('Busy', tone: AmTone.warn),
                _ => const AmBadge('Offline', tone: AmTone.neutral),
              }),
          AmBadge('${a.experienceYears} yrs', tone: AmTone.dark),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          stat(a.rating > 0 ? a.rating.toStringAsFixed(1) : 'New', '${a.totalReviews} reviews'),
          const SizedBox(width: 8),
          stat('${a.totalConsultations}', 'sessions'),
          const SizedBox(width: 8),
          stat('${a.experienceYears}+', 'years'),
        ]),
        if (a.skills.isNotEmpty || a.languages.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: B.card(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (a.skills.isNotEmpty) ...[
                const Text('EXPERTISE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final s in a.skills) AmBadge(s)]),
              ],
              if (a.skills.isNotEmpty && a.languages.isNotEmpty) const SizedBox(height: 14),
              if (a.languages.isNotEmpty) ...[
                const Text('LANGUAGES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final l in a.languages) AmBadge(l, tone: AmTone.neutral)]),
              ],
            ]),
          ),
        ],
        if (a.certificates.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: B.card(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('CERTIFICATES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
              const SizedBox(height: 10),
              SizedBox(
                height: 128,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: a.certificates.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final c = a.certificates[i];
                    final url = absoluteUrl(c.url);
                    return Semantics(
                      button: true,
                      label: 'Open certificate ${c.name}',
                      child: GestureDetector(
                        onTap: () => ChatPhoto.openFull(context, url),
                        child: SizedBox(
                          width: 120,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            ClipRRect(borderRadius: BorderRadius.circular(10), child: netImage(url, width: 120, height: 88, fit: BoxFit.cover)),
                            const SizedBox(height: 6),
                            Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: B.ink2, height: 1.25)),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ]),
          ),
        ],
        if (about.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: B.card(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('ABOUT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
              const SizedBox(height: 6),
              Text(about,
                  maxLines: _isAboutExpanded ? null : 4,
                  overflow: _isAboutExpanded ? null : TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, color: B.ink2, height: 1.45)),
              if (about.length > 160)
                GestureDetector(
                  onTap: () => setState(() => _isAboutExpanded = !_isAboutExpanded),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_isAboutExpanded ? 'Show less' : 'Show more',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.red)),
                  ),
                ),
            ]),
          ),
        ],
      ]),
    );
  }

  // Sized by the 96px ring in _buildDesignProfileCard
  Widget _buildProfileImage() {
    final url = _astrologer!.profileImage ?? '';
    final name = _astrologer!.displayName;
    final initials = name.isNotEmpty ? name.split(' ').map((n) => n.isNotEmpty ? n[0] : '').take(2).join().toUpperCase() : 'A';
    final fallback = Container(
      color: B.yellow100,
      alignment: Alignment.center,
      child: Text(initials, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: B.warnInk)),
    );
    if (url.isEmpty) return fallback;
    return netImage(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }

  Widget _buildReviewsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Heading outside the card
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'User Reviews',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: B.ink),
          ),
        ),
        if (_reviews.isEmpty)
          const AmEmpty(icon: Icons.rate_review_outlined, title: 'No reviews yet', text: 'Be the first to leave one.'),
        if (_reviews.isNotEmpty) ...[
          ...(_showAllReviews ? _reviews : _reviews.take(3)).map(_buildReviewCard),
          const SizedBox(height: 16),
          if (_reviews.length > 3)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextButton(
                onPressed: () => setState(() => _showAllReviews = !_showAllReviews),
                child: Text(_showAllReviews ? 'Show less' : 'See all ${_reviews.length} reviews',
                    style: const TextStyle(fontSize: 16, color: B.red, fontWeight: FontWeight.w600)),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildReviewCard(Map<String, dynamic> review) {
    final user = review['user'] as Map<String, dynamic>? ?? {};
    final userName = user['name']?.toString() ?? 'Anonymous';
    final profileImage = user['profile_image']?.toString();
    final rating = review['rating'] as int? ?? 0;
    final comment = review['comment']?.toString() ?? '';
    final reviewId = review['_id']?.toString() ?? '';

    final isOwnReview = review['is_mine'] == true; // set by the server from the caller's token

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: B.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildReviewerAvatar(userName, profileImage),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          userName,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: B.ink),
                        ),
                        if (isOwnReview)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onTap: () => _showEditReviewDialog(reviewId, rating, comment),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.edit,
                                    size: 18,
                                    color: B.red,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () => _showDeleteReviewDialog(reviewId),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.delete,
                                    size: 18,
                                    color: B.red,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: List.generate(5, (index) {
                        return Icon(
                          index < rating ? Icons.star : Icons.star_border,
                          color: B.yellow600,
                          size: 16,
                        );
                      }),
                    ),
                    if (comment.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        comment,
                        style: TextStyle(fontSize: 14, color: B.mute),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReviewerAvatar(String userName, String? profileImage) {
    // Build image URL if profile image is available
    final imageUrl = profileImage == null || profileImage.isEmpty ? null : absoluteUrl(profileImage);

    return ClipOval(
      child: SizedBox(
        width: 50,
        height: 50,
        child: imageUrl != null
            ? netImage(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  // Fallback to letter avatar on error
                  return _buildLetterAvatar(userName);
                },
              )
            : _buildLetterAvatar(userName),
      ),
    );
  }

  Widget _buildLetterAvatar(String userName) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: B.yellow100,
      ),
      child: Center(
        child: Text(
          userName.isNotEmpty ? userName[0].toUpperCase() : 'A',
          style: const TextStyle(fontSize: 16, color: B.warnInk, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _buildAddReviewSection() {
    return Container(
      key: _reviewFormKey,
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: B.surface,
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
                _isEditMode ? 'Edit Your Review' : 'Add Your Review',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: B.ink),
              ),
              if (_isEditMode)
                TextButton(
                  onPressed: _cancelEdit,
                  child: Text(
                    'Cancel',
                    style: TextStyle(fontSize: 14, color: B.mute),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Rating selector
          Row(
            children: [
              Text(
                'Rating: ',
                style: TextStyle(fontSize: 14, color: B.mute),
              ),
              const SizedBox(width: 8),
              ...List.generate(5, (index) {
                return GestureDetector(
                  onTap: () {
                    if (mounted) {
                      setState(() {
                        _selectedRating = index + 1;
                      });
                    }
                  },
                  child: Icon(
                    index < _selectedRating ? Icons.star : Icons.star_border,
                    color: B.yellow600,
                    size: 28,
                  ),
                );
              }),
            ],
          ),
          const SizedBox(height: 12),
          // Comment input
          AmField(label: 'Comment', controller: _reviewController, hint: 'Write your review (optional)…', maxLines: 3, maxLength: 500),
          const SizedBox(height: 16),
          // Submit button
          AmButton(
            _isEditMode ? 'Update review' : 'Submit review',
            loading: _isSubmittingReview,
            onPressed: _selectedRating > 0 && !_isSubmittingReview ? _submitReview : null,
          ),
        ],
      ),
    );
  }

  Future<void> _submitReview() async {
    if (_selectedRating == 0) {
      showAmToast(context, 'Please select a rating', tone: AmTone.danger);
      return;
    }

    if (mounted) {
      setState(() {
        _isSubmittingReview = true;
      });
    }

    try {
      final reviewsApiService = getIt<ReviewsApiService>();
      // Get current user ID from auth service
      final authService = getIt<AuthService>();
      final currentUser = authService.currentUser;

      if (currentUser == null) {
        showAmToast(context, 'Please log in to leave a review', tone: AmTone.danger);
        return;
      }

      final Map<String, dynamic> result;

      if (_isEditMode && _editingReviewId != null) {
        // Update existing review
        result = await reviewsApiService.updateReview(
          reviewId: _editingReviewId!,
          userId: currentUser.id,
          rating: _selectedRating,
          comment: _reviewController.text.trim(),
        );
      } else {
        // Add new review
        result = await reviewsApiService.addReview(
          astrologerId: _astrologer!.id,
          userId: currentUser.id,
          rating: _selectedRating,
          comment: _reviewController.text.trim(),
        );
      }

      if (result['success']) {
        // Show success message
        if (mounted) {
          showAmToast(context, _isEditMode ? 'Review updated' : 'Review submitted', tone: AmTone.success);
        }

        // Reset form
        if (mounted) {
          setState(() {
            _selectedRating = 0;
            _reviewController.clear();
            _hasUserReviewed = true;
            _canAddReview = false;
            _isEditMode = false;
            _editingReviewId = null;
          });
        }

        // Reload reviews and the rating / review count at the top
        await Future.wait([_loadReviews(), _refreshAstrologer()]);
      } else if (mounted) {
        showAmToast(context, result['error'] as String, tone: AmTone.danger); // the server's reason
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmittingReview = false;
        });
      }
    }
  }

  void _cancelEdit() {
    if (mounted) {
      setState(() {
        _isEditMode = false;
        _editingReviewId = null;
        _selectedRating = 0;
        _reviewController.clear();
      });
    }
  }

  void _showEditReviewDialog(String reviewId, int rating, String comment) {
    if (mounted) {
      setState(() {
        _isEditMode = true;
        _editingReviewId = reviewId;
        _selectedRating = rating;
        _reviewController.text = comment;
      });

      // Scroll to the review form after a short delay to allow the UI to rebuild
      Future.delayed(const Duration(milliseconds: 300), () {
        if (_reviewFormKey.currentContext != null) {
          Scrollable.ensureVisible(
            _reviewFormKey.currentContext!,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            alignment: 0.0, // Scroll to top of the widget
          );
        }
      });
    }
  }

  Future<void> _showDeleteReviewDialog(String reviewId) async {
    final confirmed = await amConfirm(
      context,
      title: 'Delete review?',
      message: "This can't be undone.",
      confirm: 'Delete',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );

    if (confirmed == true) {
      await _deleteReview(reviewId);
    }
  }

  Future<void> _deleteReview(String reviewId) async {
    final currentUser = getIt<AuthService>().currentUser;
    if (currentUser == null) return;
    final result = await getIt<ReviewsApiService>().deleteReview(reviewId: reviewId, userId: currentUser.id);
    if (!mounted) return;
    if (result['success'] != true) {
      showAmToast(context, result['error'] as String, tone: AmTone.danger);
      return;
    }
    showAmToast(context, 'Review deleted', tone: AmTone.success);
    if (_isEditMode && _editingReviewId == reviewId) _cancelEdit();
    await _loadReviews();
  }

  /// Sticky Chat / Call / Video buttons, each with its per-minute rate.
  Widget _buildBottomActionBar() {
    final a = _astrologer!;
    return LiveStatus(a, (st) => _actionBar(a, st));
  }

  // Buttons work only while they are online and free; busy = on a call or chat with someone else
  Widget _actionBar(Astrologer a, String status) {
    final online = status == 'online';
    String fmt(double r) => '${formatRate(r)}/min';
    Widget btn(String label, IconData icon, String rate, Color bg, Color fg, VoidCallback onTap, {bool outline = false}) => Expanded(
          child: Semantics(
            button: true,
            label: '$label, $rate',
            excludeSemantics: true,
            child: TextButton(
              onPressed: online ? onTap : null,
              style: TextButton.styleFrom(
                backgroundColor: online ? bg : B.line,
                foregroundColor: fg,
                disabledForegroundColor: B.faint,
                minimumSize: const Size(0, 56),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: outline && online ? const BorderSide(color: B.line, width: 1.5) : BorderSide.none,
                ),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 20),
                const SizedBox(height: 2),
                Text(rate, style: const TextStyle(fontFamily: B.font, fontSize: 11.5, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        );
    return AmDock(
      white: true,
      children: [
        if (!online)
          Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(status == 'busy' ? 'Busy with another consultation. Try again in a few minutes.' : 'Currently offline', textAlign: TextAlign.center, style: TextStyle(color: B.mute, fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        Row(children: [
          btn('Chat', Icons.chat_bubble_outline, fmt(a.chatRate), B.surface, B.ink, () => _once(_startChat), outline: true),
          const SizedBox(width: 8),
          btn('Call', Icons.call_outlined, fmt(a.callRate), B.red, B.surface, () => _once(() => _startCall(CallType.voice))),
          const SizedBox(width: 8),
          btn('Video', Icons.videocam_outlined, fmt(a.videoRate), B.ink, B.surface, () => _once(() => _startCall(CallType.video))),
        ]),
      ],
    );
  }

  void _shareAstrologer() async {
    try {
      final shareText = '''
🔮 ${_astrologer!.displayName} - Expert Astrologer

⭐ Rating: ${_astrologer!.ratingText} (${_astrologer!.totalReviews} reviews)
💼 Experience: ${_astrologer!.experienceYears} years
🎯 Specializations: ${_astrologer!.skills.take(3).join(', ')}

💬 Chat: ${formatRate(_astrologer!.chatRate)}/min
📞 Call: ${formatRate(_astrologer!.callRate)}/min
🎥 Video: ${formatRate(_astrologer!.videoRate)}/min

Connect now on Astromate! 🌟
      ''';
      
      // share_plus 13: SharePlus API; iOS needs an anchor rect for the share sheet
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(ShareParams(
        text: shareText,
        subject: '${_astrologer!.displayName} - Expert Astrologer on Astromate',
        sharePositionOrigin: box == null ? null : (box.localToGlobal(Offset.zero) & const Size(1, 1)),
      ));
    } catch (_) {
      if (mounted) showAmToast(context, "Couldn't open sharing", tone: AmTone.danger);
    }
  }

  /// A second tap while a chat/call is starting is ignored (it opened two flows / two call screens)
  bool _starting = false;
  Future<void> _once(Future<void> Function() start) async {
    if (_starting) return;
    _starting = true;
    try {
      await start();
    } finally {
      _starting = false;
    }
  }

  Future<void> _startChat() async {
    if (!_astrologer!.isOnline) {
      showAmToast(context, '${_astrologer!.displayName} is currently offline', tone: AmTone.danger);
      return;
    }

    // Load fresh wallet balance from server before checking
    await _walletService.loadWalletBalance();

    // Check wallet balance for chat
    final hasSufficientBalance = _walletService.hasSufficientBalanceForChat(_astrologer!);

    if (!hasSufficientBalance) {
      final message = _walletService.getInsufficientChatBalanceMessage(_astrologer!);

      // Show insufficient balance dialog with recharge option
      final shouldRecharge = await _showInsufficientBalanceDialog(message);
      if (shouldRecharge == true && mounted) {
        // Navigate to wallet screen for recharge
        Navigator.of(context).push(MaterialPageRoute(builder: (context) => WalletScreen(topUpAmount: (_walletService.calculateMinimumChatAmount(_astrologer!) - _walletService.currentBalance).ceilToDouble())));
      }
      return;
    }

    // Show loading indicator - waiting for astrologer to accept
    if (mounted) {
      showAmToast(context, 'Requesting chat with ${_astrologer!.displayName}…', tone: AmTone.warn, duration: const Duration(seconds: 60));
    }

    StreamSubscription<Map<String, dynamic>>? acceptedSub;
    StreamSubscription<Map<String, dynamic>>? rejectedSub;
    Timer? timeoutTimer;

    try {
      // Start chat session (this creates session via API and emits socket event)
      final chatService = getIt<ChatService>();
      final socketService = SocketService.instance;
      final chatSession = await chatService.startChatSession(_astrologer!.id);

      // true = accepted, false = declined (home already tells the user), null = no answer in time
      final completer = Completer<bool?>();

      bool mine(Map<String, dynamic> d) => d['sessionId']?.toString() == chatSession.id;
      acceptedSub = socketService.chatAcceptedStream.where(mine).listen((_) {
        if (!completer.isCompleted) {
          completer.complete(true);
        }
      });

      rejectedSub = socketService.chatRejectedStream.where(mine).listen((_) {
        if (!completer.isCompleted) {
          completer.complete(false);
        }
      });

      // No answer in 60s = not accepted. (Entering the chat before acceptance meant messages were refused
      // and the customer sat in a dead chat.)
      timeoutTimer = Timer(const Duration(seconds: 60), () {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      });

      // Wait for response or timeout
      final accepted = await completer.future;

      // Cleanup listeners
      acceptedSub.cancel();
      rejectedSub.cancel();
      timeoutTimer.cancel();

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();

        if (accepted == true) {
          // Home also hears "chat accepted"; whoever claims first opens the one chat screen
          if (ChatScreen.claim(chatSession.id)) {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (context) => ChatScreen(chatSession: chatSession)),
            );
          }
        } else if (accepted == null) {
          showAmToast(context, "${_astrologer!.displayName} didn't answer. Try again later.", tone: AmTone.danger, duration: const Duration(seconds: 4));
        }
      }
    } catch (e) {
      // Cleanup on error
      acceptedSub?.cancel();
      rejectedSub?.cancel();
      timeoutTimer?.cancel();

      if (mounted) _startFailed(e, 'chat', _startChat);
    }
  }

  /// [type] preset by the Call / Video buttons; null asks with the call-type dialog.
  Future<void> _startCall([CallType? type]) async {
    if (!_astrologer!.isOnline) {
      showAmToast(context, '${_astrologer!.displayName} is currently offline', tone: AmTone.danger);
      return;
    }

    // Show call type selection dialog
    final callType = type ?? await _showCallTypeDialog();
    if (callType == null) return;

    // Load fresh wallet balance from server before checking
    await _walletService.loadWalletBalance();

    // Check wallet balance for selected call type
    final callTypeStr = callType == CallType.video ? 'video' : 'voice';
    final hasSufficientBalance = _walletService.hasSufficientBalanceForCall(_astrologer!, callTypeStr);

    if (!hasSufficientBalance) {
      final message = _walletService.getInsufficientCallBalanceMessage(_astrologer!, callTypeStr);

      // Show insufficient balance dialog with recharge option
      final shouldRecharge = await _showInsufficientBalanceDialog(message);
      if (shouldRecharge == true && mounted) {
        // Navigate to wallet screen for recharge
        Navigator.of(context).push(MaterialPageRoute(builder: (context) => WalletScreen(topUpAmount: (_walletService.calculateMinimumCallAmount(_astrologer!, callTypeStr) - _walletService.currentBalance).ceilToDouble())));
      }
      return;
    }

    if (mounted) {
      showAmToast(context, 'Starting ${callType.name} call…', tone: AmTone.warn, duration: const Duration(seconds: 10));
    }

    try {
      // Start call session
      final callService = getIt<CallService>();
      await callService.initialize(); // Ensure call service is initialized
      final callSession = await callService.startCallSession(_astrologer!.id, callType);

      // Navigate to call screen
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();

        // Build call data for the call screen
        final authService = getIt<AuthService>();
        final currentUser = authService.currentUser;

        final callData = {
          'session_id': callSession.id,
          'call_type': callType == CallType.video ? 'video' : 'voice',
          'rate_per_minute': callSession.ratePerMinute,
          'is_video': callType == CallType.video,
          // Caller info (current user initiating the call)
          'caller_id': currentUser?.id ?? '',
          'caller_name': currentUser?.name ?? 'You',
          'caller_profile_image': currentUser?.profilePicture,
          // Receiver info (astrologer receiving the call)
          'receiver_id': _astrologer!.id,
          'receiver_name': _astrologer!.displayName,
          'receiver_profile_image': _astrologer!.profileImage,
          // Full astrologer data for display
          'astrologer': _astrologer!.toJson(),
        };

        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => ActiveCallScreen(
              callData: callData,
              isIncoming: false,
            ),
          ),
        );
      }
      
    } catch (e) {
      if (mounted) _startFailed(e, 'call', () => _startCall(callType));
    }
  }

  /// One place for chat/call start errors. The server's own reason is shown (e.g. its minimum-balance
  /// rule, which can differ from the app's estimate); a low balance opens the top-up dialog.
  Future<void> _startFailed(Object e, String what, VoidCallback retry) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    // the services wrap the server's message as Exception('<message>'); ErrorHandler unwraps it
    final message = ErrorHandler.handleError(e, context: what).userMessage;
    if (message.toLowerCase().contains('insufficient')) {
      if (await _showInsufficientBalanceDialog(message) == true && mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen()));
      }
      return;
    }
    _showRetryToast(message.isEmpty ? "Couldn't start the $what. Please try again." : message, retry);
  }

  Future<CallType?> _showCallTypeDialog() async {
    return showAmSheet<CallType>(
      context,
      title: 'Voice or video call?',
      child: (ctx) => AmGroup(children: [
        AmRow(icon: Icons.phone_rounded, title: 'Voice call', value: '${formatRate(_astrologer!.callRate)}/min', onTap: () => Navigator.pop(ctx, CallType.voice)),
        AmRow(icon: Icons.videocam_rounded, title: 'Video call', value: '${formatRate(_astrologer!.videoRate)}/min', onTap: () => Navigator.pop(ctx, CallType.video)),
      ]),
    );
  }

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

  // ponytail: a SnackBar styled like showAmToast, kept because it needs the Retry action
  void _showRetryToast(String message, VoidCallback onRetry) =>
      showAmToast(context, message, tone: AmTone.danger, duration: const Duration(seconds: 4), actionLabel: 'Retry', onAction: onRetry);

}

/// ₹ amount as shown everywhere for per-minute rates: 7 → ₹7, 7.5 → ₹7.5
String formatRate(double r) => '₹${r.toStringAsFixed(r % 1 == 0 ? 0 : 1)}';
