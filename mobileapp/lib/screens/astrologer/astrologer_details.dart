import 'dart:async';
import 'package:flutter/material.dart';
import '../../common/design/astro_design.dart';
import '../../common/themes/app_colors.dart';
import '../../common/themes/text_styles.dart';
import '../../common/constants/dimensions.dart';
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
import '../../config/config.dart';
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
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load astrologer details: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _loadReviews() async {
    try {
      debugPrint('🔍 Loading reviews for astrologer: ${_astrologer!.id}');
      
      final reviewsApiService = getIt<ReviewsApiService>();
      final result = await reviewsApiService.getAstrologerReviews(_astrologer!.id);
      
      if (result['success']) {
        final reviewsList = result['reviews'] as List;
        if (mounted) {
          setState(() {
            _reviews = reviewsList.cast<Map<String, dynamic>>();
          });
        }
        debugPrint('✅ Loaded ${_reviews.length} reviews');
      } else {
        debugPrint('❌ Failed to load reviews: ${result['error']}');
        if (mounted) {
          setState(() {
            _reviews = [];
          });
        }
      }
      
      // Check if user can add a review
      await _checkReviewEligibility();
    } catch (e) {
      debugPrint('❌ Error loading reviews: $e');
      if (mounted) {
        setState(() {
          _reviews = [];
        });
      }
    }
  }

  Future<void> _checkReviewEligibility() async {
    try {
      debugPrint('🔍 Checking review eligibility for astrologer: ${_astrologer!.id}');
      debugPrint('🔍 Astrologer name: ${_astrologer!.fullName}');
      
      // Check if user is logged in
      final authService = getIt<AuthService>();
      final currentUser = authService.currentUser;
      debugPrint('🔍 Current user: ${currentUser?.name} (${currentUser?.email}) - ID: ${currentUser?.id}');
      
      if (currentUser == null) {
        debugPrint('❌ User not logged in');
        return;
      }
      
      final reviewsApiService = getIt<ReviewsApiService>();
      final result = await reviewsApiService.checkReviewEligibility(_astrologer!.id);
      
      debugPrint('🔍 Review eligibility API result: $result');
      
      if (result['success']) {
        if (mounted) {
          setState(() {
            _canAddReview = result['canAddReview'] ?? false;
            _hasUserReviewed = result['hasUserReviewed'] ?? false;
          });
        }
        debugPrint('✅ Review eligibility: canAdd=$_canAddReview, hasReviewed=$_hasUserReviewed');
      } else {
        debugPrint('❌ Failed to check review eligibility: ${result['error']}');
        if (mounted) {
          setState(() {
            _canAddReview = false;
            _hasUserReviewed = false;
          });
        }
      }
    } catch (e) {
      debugPrint('❌ Error checking review eligibility: $e');
      if (mounted) {
        setState(() {
          _canAddReview = false;
          _hasUserReviewed = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Show loading spinner if astrologer data is being loaded
    if (_isLoading || _astrologer == null) {
      return Scaffold(
        backgroundColor: AppColors.backgroundLight,
        appBar: AppBar(
          backgroundColor: AD.gold,
          leading: IconButton(tooltip: 'Back', 
            icon: const Icon(Icons.chevron_left, color: AD.astro, size: 28),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('Profile', style: TextStyle(color: AD.astro, fontSize: 18, fontWeight: FontWeight.w700)),
        centerTitle: false,
        ),
        body: const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AD.white,
      appBar: AppBar(
        backgroundColor: AD.gold,
        leading: IconButton(tooltip: 'Back', 
          icon: const Icon(Icons.chevron_left, color: AD.astro, size: 28),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Profile', style: TextStyle(color: AD.astro, fontSize: 18, fontWeight: FontWeight.w700)),
        centerTitle: false,
        actions: [
          IconButton(tooltip: 'Share', 
            icon: const Icon(Icons.share, color: AD.astro),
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
            const SizedBox(height: 100), // Space for bottom action bar
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomActionBar(),
    );
  }

  // Client design (Lovable routes/astrologers.$id.tsx): one card with photo, rating, ₹/min, rate strip and About
  Widget _buildDesignProfileCard() {
    final a = _astrologer!;
    String fmt(double r) => '₹${r.toStringAsFixed(r % 1 == 0 ? 0 : 1)}/min';
    final about = (a.bio ?? '').trim();
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: AD.card(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AD.gold, width: 2)),
              child: ClipOval(child: _buildProfileImage()),
            ),
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(a.rating > 0 ? a.rating.toStringAsFixed(1) : 'New', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 2),
              const Icon(Icons.star_rounded, size: 16, color: AD.gold),
            ]),
            Text('${a.totalConsultations} Order', style: const TextStyle(fontSize: 11, color: AD.mutedFg)),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(a.displayName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AD.astro)),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.verified_outlined, size: 20, color: AD.success),
              ]),
              const SizedBox(height: 2),
              Text(a.skills.join(', '), style: const TextStyle(fontSize: 14, color: AD.mutedFg)),
              const SizedBox(height: 2),
              Row(children: [
                const Icon(Icons.translate, size: 14, color: AD.mutedFg),
                const SizedBox(width: 4),
                Expanded(child: Text(a.languages.join(' & '), style: const TextStyle(fontSize: 12, color: AD.mutedFg))),
              ]),
              Row(children: [
                const Icon(Icons.schedule, size: 14, color: AD.mutedFg),
                const SizedBox(width: 4),
                Text('Experience: ${a.experienceYears} Years', style: const TextStyle(fontSize: 12, color: AD.mutedFg)),
              ]),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: AD.success, borderRadius: BorderRadius.circular(8)),
                child: Text(fmt(a.callRate), style: const TextStyle(color: AD.white, fontSize: 14, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: AD.gold, borderRadius: BorderRadius.circular(8)),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            Row(children: [
              const Icon(Icons.chat_bubble_outline, size: 16, color: AD.astro),
              const SizedBox(width: 6),
              Text('Chat ${fmt(a.chatRate)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AD.astro)),
            ]),
            Container(width: 1, height: 20, color: AD.astro),
            Row(children: [
              const Icon(Icons.call_outlined, size: 16, color: AD.astro),
              const SizedBox(width: 6),
              Text('Call ${fmt(a.callRate)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AD.astro)),
            ]),
          ]),
        ),
        if (about.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('About', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          Text(about,
              maxLines: _isAboutExpanded ? null : 3,
              overflow: _isAboutExpanded ? null : TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, color: AD.mutedFg, height: 1.45)),
          GestureDetector(
            onTap: () => setState(() => _isAboutExpanded = !_isAboutExpanded),
            child: Text(_isAboutExpanded ? 'Show less' : 'Show more',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AD.astro, decoration: TextDecoration.underline)),
          ),
        ],
      ]),
    );
  }

  Widget _buildProfileCard() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildProfileImage(),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _astrologer!.displayName,
                        style: AppTextStyles.heading5.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimaryLight,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.check_circle,
                      color: Colors.blue,
                      size: 20,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: List.generate(5, (index) {
                    return Icon(
                      index < _astrologer!.rating.round() ? Icons.star : Icons.star_border,
                      color: Colors.amber,
                      size: 16,
                    );
                  }),
                ),
                const SizedBox(height: 8),
                Text(
                  '${_astrologer!.experienceYears}+ years • ${_astrologer!.languagesText}',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondaryLight,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${_astrologer!.totalConsultations} consultations completed',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileImage() {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: _astrologer!.profileImage != null && _astrologer!.profileImage!.isNotEmpty
            ? Image.network(
                _astrologer!.profileImage!,
                width: 60,
                height: 60,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return _buildFallbackAvatar();
                },
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return _buildLoadingAvatar();
                },
              )
            : _buildFallbackAvatar(),
      ),
    );
  }

  Widget _buildFallbackAvatar() {
    final name = _astrologer!.displayName;
    final initials = name.isNotEmpty ? name.split(' ').map((n) => n.isNotEmpty ? n[0] : '').take(2).join().toUpperCase() : 'A';

    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [AppColors.primary.withValues(alpha: 0.7), AppColors.primary], begin: Alignment.topLeft, end: Alignment.bottomRight),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          initials,
          style: AppTextStyles.heading6.copyWith(color: AppColors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildLoadingAvatar() {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(color: AppColors.grey200, shape: BoxShape.circle),
      child: const Center(child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary))),
    );
  }





  Widget _buildAboutSection() {
    final bioText = _astrologer!.bio ?? 'Experienced astrologer with ${_astrologer!.experienceYears} years of practice. Specializes in providing accurate readings and guidance to help you navigate life\'s challenges.';
    final shouldShowToggle = bioText.length > 100;
    final displayText = _isAboutExpanded || !shouldShowToggle 
        ? bioText 
        : '${bioText.substring(0, 100)}...';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Heading outside the card
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            'About Me',
            style: AppTextStyles.bodyLarge.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimaryLight,
            ),
          ),
        ),
        // About card
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(16),
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withValues(alpha: 0.1),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayText,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondaryLight,
                  height: 1.5,
                ),
              ),
              if (shouldShowToggle) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: () {
                      if (mounted) {
                        setState(() {
                          _isAboutExpanded = !_isAboutExpanded;
                        });
                      }
                    },
                    child: Text(
                      _isAboutExpanded ? 'Less' : 'More',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSkillsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Heading outside the card
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'Skills & Specializations',
            style: AppTextStyles.bodyLarge.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimaryLight,
            ),
          ),
        ),
        // Skills card
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(16),
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withValues(alpha: 0.1),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _astrologer!.skills.map((skill) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                ),
                child: Text(
                  skill,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildReviewsSection() {
    // Reviews are loaded from the API via ReviewsApiService
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Heading outside the card
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'User Reviews',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: AD.ink),
          ),
        ),
        if (_reviews.isEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withValues(alpha: 0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                Icon(
                  Icons.rate_review_outlined,
                  size: 48,
                  color: AppColors.textSecondaryLight,
                ),
                const SizedBox(height: 12),
                Text(
                  'No reviews yet',
                  style: AppTextStyles.bodyLarge.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Be the first to leave a review!',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondaryLight,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        if (_reviews.isNotEmpty) ...[
          // Show first 3 reviews or all if _showAllReviews is true
          ...(_showAllReviews ? _reviews : _reviews.take(3))
              .map((review) => _buildReviewCard(review)),
          const SizedBox(height: 16),
          // Show "See all reviews" button only if there are more than 3 reviews and not showing all
          if (_reviews.length > 3 && !_showAllReviews)
            _buildSeeAllReviewsButton(),
          // Show "Show less" button if showing all reviews and there are more than 3
          if (_reviews.length > 3 && _showAllReviews)
            _buildShowLessButton(),
        ],
      ],
    );
  }

  // Helper function to get profile picture - simple: just use profile_image
  String? _getProfilePicture(Map<String, dynamic> userData) {
    return userData['profile_image']?.toString();
  }

  Widget _buildReviewCard(Map<String, dynamic> review) {
    final user = review['user'] as Map<String, dynamic>? ?? {};
    final userName = user['name']?.toString() ?? 'Anonymous';
    final userEmail = user['email']?.toString() ?? '';
    final profileImage = _getProfilePicture(user);
    final rating = review['rating'] as int? ?? 0;
    final comment = review['comment']?.toString() ?? '';
    final reviewId = review['_id']?.toString() ?? '';

    // Check if this review belongs to the current user
    final authService = getIt<AuthService>();
    final currentUser = authService.currentUser;
    final isOwnReview = currentUser != null && userEmail == currentUser.email;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: AD.card(),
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
                          style: AppTextStyles.bodyLarge.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimaryLight,
                          ),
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
                                    color: AppColors.primary,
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
                                    color: AppColors.error,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          Icon(
                            Icons.check_circle,
                            color: Colors.blue,
                            size: 18,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: List.generate(5, (index) {
                        return Icon(
                          index < rating ? Icons.star : Icons.star_border,
                          color: Colors.amber,
                          size: 16,
                        );
                      }),
                    ),
                    if (comment.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        comment,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.textSecondaryLight,
                        ),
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

  Widget _buildSeeAllReviewsButton() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: TextButton(
        onPressed: () {
          setState(() {
            _showAllReviews = true;
          });
        },
        child: Text(
          'See all ${_reviews.length} reviews',
          style: AppTextStyles.bodyLarge.copyWith(
            color: Colors.green,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildShowLessButton() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: TextButton(
        onPressed: () {
          setState(() {
            _showAllReviews = false;
          });
        },
        child: Text(
          'Show less',
          style: AppTextStyles.bodyLarge.copyWith(
            color: Colors.green,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildReviewerAvatar(String userName, String? profileImage) {
    // Build image URL if profile image is available
    String? imageUrl;
    if (profileImage != null && profileImage.isNotEmpty) {
      if (profileImage.startsWith('http')) {
        imageUrl = profileImage;
      } else {
        final baseUrl = Config.baseUrlSync.replaceAll('/api', '');
        final imagePath = profileImage.startsWith('/') ? profileImage : '/$profileImage';
        imageUrl = baseUrl + imagePath;
      }
    }

    return ClipOval(
      child: SizedBox(
        width: 50,
        height: 50,
        child: imageUrl != null
            ? Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  // Fallback to letter avatar on error
                  return _buildLetterAvatar(userName);
                },
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    color: AppColors.grey100,
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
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
        gradient: LinearGradient(
          colors: [AppColors.primary.withValues(alpha: 0.7), AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          userName.isNotEmpty ? userName[0].toUpperCase() : 'A',
          style: AppTextStyles.bodyLarge.copyWith(
            color: AppColors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  int _selectedRating = 0;
  final TextEditingController _reviewController = TextEditingController();
  bool _isSubmittingReview = false;
  bool _isEditMode = false;
  String? _editingReviewId;

  Widget _buildAddReviewSection() {
    return Container(
      key: _reviewFormKey,
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _isEditMode ? 'Edit Your Review' : 'Add Your Review',
                style: AppTextStyles.bodyLarge.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimaryLight,
                ),
              ),
              if (_isEditMode)
                TextButton(
                  onPressed: _cancelEdit,
                  child: Text(
                    'Cancel',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondaryLight,
                    ),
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
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondaryLight,
                ),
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
                    color: Colors.amber,
                    size: 28,
                  ),
                );
              }),
            ],
          ),
          const SizedBox(height: 12),
          // Comment input
          TextField(
            controller: _reviewController,
            maxLines: 3,
            maxLength: 500,
            decoration: InputDecoration(
              hintText: 'Write your review (optional)...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.borderLight),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.primary, width: 2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Submit button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _selectedRating > 0 && !_isSubmittingReview ? _submitReview : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: _isSubmittingReview
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(AppColors.white),
                      ),
                    )
                  : Text(_isEditMode ? 'Update Review' : 'Submit Review'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitReview() async {
    if (_selectedRating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a rating'),
          backgroundColor: AppColors.error,
        ),
      );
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
        throw Exception('User not logged in');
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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(_isEditMode ? 'Review updated successfully!' : 'Review submitted successfully!'),
              backgroundColor: AppColors.success,
            ),
          );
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

        // Reload reviews
        await _loadReviews();
      } else {
        throw Exception(result['error'] ?? (_isEditMode ? 'Failed to update review' : 'Failed to submit review'));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEditMode ? 'Failed to update review: $e' : 'Failed to submit review: $e'),
            backgroundColor: AppColors.error,
          ),
        );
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Text(
          'Delete Review',
          style: AppTextStyles.heading5.copyWith(
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          'Are you sure you want to delete this review? This action cannot be undone.',
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: AppTextStyles.button.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _deleteReview(reviewId);
    }
  }

  Future<void> _deleteReview(String reviewId) async {
    try {
      final reviewsApiService = getIt<ReviewsApiService>();
      final authService = getIt<AuthService>();
      final currentUser = authService.currentUser;

      if (currentUser == null) {
        throw Exception('User not logged in');
      }

      final result = await reviewsApiService.deleteReview(
        reviewId: reviewId,
        userId: currentUser.id,
      );

      if (result['success']) {
        // Show success message
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Review deleted successfully!'),
              backgroundColor: AppColors.success,
            ),
          );
        }

        // Reset edit mode if deleting while editing
        if (mounted && _isEditMode && _editingReviewId == reviewId) {
          setState(() {
            _isEditMode = false;
            _editingReviewId = null;
            _selectedRating = 0;
            _reviewController.clear();
          });
        }

        // Reload reviews and update eligibility
        await _loadReviews();
      } else {
        throw Exception(result['error'] ?? 'Failed to delete review');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete review: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }







  Widget _buildBottomActionBar() {
    final online = _astrologer!.isOnline;
    Widget pill(String label, IconData icon, Color bg, Color fg, VoidCallback onTap) => Expanded(
          child: SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: online ? onTap : null,
              icon: Icon(icon, size: 20),
              label: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: bg,
                foregroundColor: fg,
                disabledBackgroundColor: AD.muted,
                disabledForegroundColor: AD.mutedFg,
                elevation: 0,
                shape: const StadiumBorder(),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(color: AD.white, border: Border(top: BorderSide(color: AD.border))),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!online)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text('Astrologer is currently offline', style: TextStyle(color: AD.primary, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          Row(children: [
            pill('Chat', Icons.chat_bubble_outline, AD.astro, AD.white, _startChat),
            const SizedBox(width: 12),
            pill('Call', Icons.call_outlined, AD.gold, AD.astro, _startCall),
          ]),
        ]),
      ),
    );
  }

  void _shareAstrologer() async {
    try {
      final shareText = '''
🔮 ${_astrologer!.displayName} - Expert Astrologer

⭐ Rating: ${_astrologer!.ratingText} (${_astrologer!.totalReviews} reviews)
💼 Experience: ${_astrologer!.experienceYears} years
🎯 Specializations: ${_astrologer!.skills.take(3).join(', ')}

💬 Chat: ${_astrologer!.chatRate == 0 ? 'FREE' : '₹${_astrologer!.chatRate.toInt()}/min'}
📞 Call: ₹${_astrologer!.callRate.toInt()}/min
🎥 Video: ₹${_astrologer!.videoRate.toInt()}/min

Connect now on Astromate! 🌟
      ''';
      
      // share_plus 13: SharePlus API; iOS needs an anchor rect for the share sheet
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(ShareParams(
        text: shareText,
        subject: '${_astrologer!.displayName} - Expert Astrologer on Astromate',
        sharePositionOrigin: box == null ? null : (box.localToGlobal(Offset.zero) & const Size(1, 1)),
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to share: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }


  void _startChat() async {
    if (!_astrologer!.isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_astrologer!.displayName} is currently offline'),
          backgroundColor: AppColors.error,
        ),
      );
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
        Navigator.of(context).push(MaterialPageRoute(builder: (context) => const WalletScreen()));
      }
      return;
    }

    // Show loading indicator - waiting for astrologer to accept
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Text('Requesting chat with ${_astrologer!.displayName}...'),
            ],
          ),
          backgroundColor: AppColors.info,
          duration: const Duration(seconds: 30), // Longer duration while waiting
        ),
      );
    }

    StreamSubscription<Map<String, dynamic>>? acceptedSub;
    StreamSubscription<Map<String, dynamic>>? rejectedSub;
    Timer? timeoutTimer;

    try {
      // Start chat session (this creates session via API and emits socket event)
      final chatService = getIt<ChatService>();
      final socketService = SocketService.instance;
      final chatSession = await chatService.startChatSession(_astrologer!.id);

      // Set up listeners for chat acceptance/rejection
      final completer = Completer<bool>();

      bool mine(Map<String, dynamic> d) => d['sessionId']?.toString() == chatSession.id;
      acceptedSub = socketService.chatAcceptedStream.where(mine).listen((data) {
        debugPrint('💬 Chat accepted event received: $data');
        if (!completer.isCompleted) {
          completer.complete(true);
        }
      });

      rejectedSub = socketService.chatRejectedStream.where(mine).listen((data) {
        debugPrint('💬 Chat rejected event received: $data');
        if (!completer.isCompleted) {
          completer.complete(false);
        }
      });

      // No answer in 60s = not accepted. (Entering the chat before acceptance meant messages were refused
      // and the customer sat in a dead chat.)
      timeoutTimer = Timer(const Duration(seconds: 60), () {
        if (!completer.isCompleted) {
          completer.complete(false);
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

        if (accepted) {
          // Navigate to chat screen
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => ChatScreen(
                chatSession: chatSession,
              ),
            ),
          );
        } else {
          // Chat was rejected
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${_astrologer!.displayName} is busy right now. Please try again later.'),
              backgroundColor: AppColors.error,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (e) {
      // Cleanup on error
      acceptedSub?.cancel();
      rejectedSub?.cancel();
      timeoutTimer?.cancel();

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();

        // Provide user-friendly error messages
        String errorMessage = 'Failed to start chat';
        final errorString = e.toString().toLowerCase();

        if (errorString.contains('socket') || errorString.contains('connection')) {
          errorMessage = 'Unable to connect to server. Please check your internet connection.';
        } else if (errorString.contains('timeout')) {
          errorMessage = 'Connection timed out. Please try again.';
        } else if (errorString.contains('not logged in') || errorString.contains('authenticated')) {
          errorMessage = 'Session expired. Please log in again.';
        } else if (e.toString().isNotEmpty) {
          errorMessage = 'Failed to start chat: ${e.toString().replaceAll('Exception: ', '')}';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'Retry',
              textColor: Colors.white,
              onPressed: () => _startChat(),
            ),
          ),
        );
      }
    }
  }

  void _startCall() async {
    if (!_astrologer!.isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_astrologer!.displayName} is currently offline'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    // Show call type selection dialog
    final callType = await _showCallTypeDialog();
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
        Navigator.of(context).push(MaterialPageRoute(builder: (context) => const WalletScreen()));
      }
      return;
    }

    // Show loading state immediately after dialog closes
    if (mounted) {
      setState(() {
        _isLoading = true;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Starting ${callType.displayName.toLowerCase()} call...'),
              ),
            ],
          ),
          backgroundColor: AppColors.info,
          duration: const Duration(seconds: 10), // Longer duration for loading
        ),
      );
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
      debugPrint('❌ Call initiation failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();

        // Provide user-friendly error messages
        String errorMessage = 'Failed to start call';
        final errorString = e.toString().toLowerCase();

        if (errorString.contains('socket') || errorString.contains('connection')) {
          errorMessage = 'Unable to connect to server. Please check your internet connection.';
        } else if (errorString.contains('timeout')) {
          errorMessage = 'Connection timed out. Please try again.';
        } else if (errorString.contains('not logged in') || errorString.contains('authenticated')) {
          errorMessage = 'Session expired. Please log in again.';
        } else if (errorString.contains('not available') || errorString.contains('offline')) {
          errorMessage = 'Astrologer is not available right now. Please try again later.';
        } else if (e.toString().isNotEmpty) {
          errorMessage = 'Failed to start call: ${e.toString().replaceAll('Exception: ', '')}';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'Retry',
              textColor: Colors.white,
              onPressed: () => _startCall(),
            ),
          ),
        );
      }
    } finally {
      // Always hide loading state
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<CallType?> _showCallTypeDialog() async {
    return showDialog<CallType>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Choose Call Type',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.call, color: AppColors.primary),
              title: const Text(
                'Voice Call',
                style: TextStyle(
                  color: Colors.black87,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(
                '₹${_astrologer!.callRate.toInt()}/min',
                style: TextStyle(
                  color: Colors.grey[700],
                ),
              ),
              onTap: () => Navigator.pop(context, CallType.voice),
            ),
            ListTile(
              leading: const Icon(Icons.videocam, color: AppColors.primary),
              title: const Text(
                'Video Call',
                style: TextStyle(
                  color: Colors.black87,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(
                '₹${_astrologer!.videoRate.toInt()}/min',
                style: TextStyle(
                  color: Colors.grey[700],
                ),
              ),
              onTap: () => Navigator.pop(context, CallType.video),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(color: Colors.grey[600]),
            ),
          ),
        ],
      ),
    );
  }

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
          style: TextStyle(
            color: Colors.black87,
            fontSize: 14,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false), 
            child: Text(
              'Cancel',
              style: TextStyle(color: Colors.grey[600]),
            ),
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
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

}
