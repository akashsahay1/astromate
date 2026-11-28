import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../../common/utils/photo_crop.dart';
import 'package:astromate/models/user.dart' as app_user;
import 'dart:io';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';
import '../../models/enums.dart';
import '../../config/config.dart';
import 'edit_personal_info.dart';
import 'edit_birth_info.dart';
import 'edit_professional_info.dart';
import 'edit_session_rates.dart';
import 'edit_bank_details.dart';
import 'edit_address.dart';
import 'edit_business_info.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final AuthService _authService;

  app_user.User? _currentUser;
  File? _selectedProfileImage;
  bool _isLoading = true;
  bool _isUploadingImage = false;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    setState(() {
      _isLoading = true;
    });

    try {
      await _authService.refreshCurrentUser();
      final user = _authService.currentUser;
      setState(() {
        _currentUser = user;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading profile: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _pickImage() async {
    try {
      final ImagePicker picker = ImagePicker();

      final ImageSource? source = await showAmSheet<ImageSource>(
        context,
        title: 'Profile photo',
        child: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
          AmRow(icon: Icons.photo_camera_outlined, title: 'Take a photo', onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          AmRow(icon: Icons.photo_library_outlined, title: 'Choose from gallery', onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      );

      if (source != null) {
        final XFile? image = await picker.pickImage(
          source: source,
          maxWidth: 2048,
          maxHeight: 2048,
          imageQuality: 90,
        );
        // Let the expert zoom/drag the photo into a square before it is uploaded
        final cropped = image == null ? null : await cropProfilePhoto(image.path);

        if (cropped != null) {
          setState(() {
            _selectedProfileImage = File(cropped);
          });
          await _uploadProfileImage();
        }
      }
    } catch (e) {
      _toastError('Failed to pick image: ${e.toString()}');
    }
  }

  Future<void> _uploadProfileImage() async {
    if (_selectedProfileImage == null) return;

    setState(() {
      _isUploadingImage = true;
    });

    try {
      await _authService.updateUserProfile(
        {},
        profileImagePath: _selectedProfileImage!.path,
      );
      await _authService.refreshCurrentUser();

      setState(() {
        _currentUser = _authService.currentUser;
        _selectedProfileImage = null;
      });

      _toastSuccess('Profile image updated successfully!');
    } catch (e) {
      _toastError('Failed to update profile image');
      setState(() {
        _selectedProfileImage = null;
      });
    } finally {
      setState(() {
        _isUploadingImage = false;
      });
    }
  }

  void _toastError(String message) {
    if (context.mounted) {
      showAmToast(context, message, tone: AmTone.danger);
    }
  }

  void _toastSuccess(String message) {
    if (context.mounted) {
      showAmToast(context, message, tone: AmTone.success);
    }
  }

  Future<void> _navigateToEditScreen(Widget screen) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => screen),
    );

    if (result == true) {
      await _loadUserProfile();
    }
  }

  String _buildImageUrl(String imageUrl) {
    if (imageUrl.startsWith('http')) {
      return imageUrl;
    }

    final baseUrl = Config.baseUrlSync.replaceAll('/api', '');
    if (!imageUrl.startsWith('/')) {
      imageUrl = '/$imageUrl';
    }
    return baseUrl + imageUrl;
  }

  static const double _av = 64;

  Widget _buildProfileImage() {
    if (_selectedProfileImage != null) {
      return Image.file(_selectedProfileImage!, width: _av, height: _av, fit: BoxFit.cover);
    }

    final profilePicture = _currentUser?.profilePicture;
    if (profilePicture != null && profilePicture.isNotEmpty) {
      return Image.network(
        _buildImageUrl(profilePicture),
        width: _av,
        height: _av,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, loadingProgress) =>
            loadingProgress == null ? child : Container(width: _av, height: _av, color: B.fill),
        errorBuilder: (context, error, stackTrace) => _buildFallbackAvatar(),
      );
    }

    return _buildFallbackAvatar();
  }

  Widget _buildFallbackAvatar() {
    final name = _currentUser?.publicName ?? 'User';
    final initials = name.split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join().toUpperCase();
    return Container(
      width: _av,
      height: _av,
      color: B.yellow,
      alignment: Alignment.center,
      child: Text(initials.isEmpty ? 'U' : initials, style: const TextStyle(color: B.ink, fontSize: 22, fontWeight: FontWeight.w700)),
    );
  }

  /// Approval badge for experts and sellers; customers get none.
  Widget? _statusBadge(app_user.User u) {
    if (u.isCustomer) return null;
    return switch (u.verificationStatus) {
      VerificationStatus.verified => const AmBadge('Approved', tone: AmTone.success),
      VerificationStatus.rejected => const AmBadge('Changes needed', tone: AmTone.danger),
      VerificationStatus.pending => const AmBadge('In review', tone: AmTone.warn),
    };
  }

  String _rupees(double? v) => v == null ? '–' : '₹${v % 1 == 0 ? v.toInt() : v.toStringAsFixed(1)}';

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: B.red)));
    }

    final u = _currentUser;
    final isAstrologer = u?.isAstrologer == true || u?.isPandit == true; // expert profile (pandits too)
    final isMerch = u?.isMerch == true;
    final approved = u?.isAdminVerified == true && (isAstrologer || isMerch);
    final isGoogle = u?.authType == AuthType.google;
    final handle = (u?.username ?? '').isNotEmpty ? '@${u!.username}' : null;
    final sub = [handle ?? u?.phone ?? u?.email, u?.displayId].whereType<String>().where((e) => e.isNotEmpty).join(' · ');
    final skills = u?.skills ?? const <String>[];
    final years = u?.experienceYears;
    final profSub = [
      if (skills.isNotEmpty) skills.take(2).join(', '),
      if (years != null && years > 0) '$years yrs',
    ].join(' · ');
    final hasRates = u?.chatRate != null || u?.callRate != null || u?.videoRate != null;
    final place = [u?.city, u?.state].whereType<String>().where((e) => e.isNotEmpty).join(', ');
    final acct = u?.accountNumber ?? '';
    final bankSub = [
      if ((u?.bankName ?? '').isNotEmpty) u!.bankName!,
      if (acct.length >= 4) '••${acct.substring(acct.length - 4)}',
    ].join(' ');
    const lock = Icon(Icons.lock_outline, size: 18, color: B.faint);

    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(title: const Text('Profile')),
      body: RefreshIndicator(
        color: B.red,
        onRefresh: _loadUserProfile,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Row(children: [
              Semantics(
                button: true,
                label: isGoogle ? 'Profile picture is managed by Google' : 'Change profile photo',
                child: GestureDetector(
                  onTap: _isUploadingImage
                      ? null
                      : isGoogle
                          ? () => showAmToast(context, 'Profile picture is managed by Google', duration: Duration(seconds: 2))
                          : _pickImage,
                  child: Stack(clipBehavior: Clip.none, children: [
                    ClipOval(
                      child: _isUploadingImage
                          ? Container(
                              width: _av,
                              height: _av,
                              color: B.fill,
                              alignment: Alignment.center,
                              child: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: B.red)),
                            )
                          : _buildProfileImage(),
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(color: B.ink, shape: BoxShape.circle, border: Border.all(color: B.bg, width: 2)),
                        child: Icon(isGoogle ? Icons.info_outline : Icons.photo_camera_outlined, size: 12, color: Colors.white),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(u?.name ?? 'User', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink)),
                  Text(sub.isEmpty ? (u?.displayRole ?? 'Customer') : sub,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: B.mute)),
                ]),
              ),
              if (u != null && _statusBadge(u) != null) _statusBadge(u)!,
            ]),
            const SizedBox(height: 20),
            AmGroup(children: [
              // Personal details - for all users
              AmRow(
                icon: Icons.person_outline,
                iconTone: AmTone.danger,
                title: 'Personal details',
                subtitle: isAstrologer ? 'Name, username, email, phone' : 'Name, email, phone',
                onTap: () => _navigateToEditScreen(const EditPersonalInfoScreen()),
              ),
              // Birth details - customers only
              if (!isAstrologer && !isMerch)
                AmRow(
                  icon: Icons.cake_outlined,
                  iconTone: AmTone.warn,
                  title: 'Birth details',
                  subtitle: 'Date, time and place of birth',
                  onTap: () => _navigateToEditScreen(const EditBirthInfoScreen()),
                ),
              // Professional details - astrologers and pandits
              if (isAstrologer)
                AmRow(
                  icon: Icons.auto_awesome_outlined,
                  iconTone: AmTone.warn,
                  title: 'Professional details',
                  subtitle: profSub.isEmpty ? 'Bio, experience, skills' : profSub,
                  onTap: () => _navigateToEditScreen(const EditProfessionalInfoScreen()),
                ),
              // Consultation rates - astrologers only (pandits have no consultation rates)
              if (u?.isAstrologer == true)
                AmRow(
                  icon: Icons.currency_rupee,
                  iconTone: AmTone.success,
                  title: 'Consultation rates',
                  subtitle: hasRates
                      ? 'Chat ${_rupees(u?.chatRate)} · Call ${_rupees(u?.callRate)} · Video ${_rupees(u?.videoRate)}'
                      : 'Chat, call and video (per minute)',
                  onTap: () => _navigateToEditScreen(const EditSessionRatesScreen()),
                ),
              // Business details - sellers only
              if (isMerch)
                AmRow(
                  icon: Icons.storefront_outlined,
                  iconTone: AmTone.warn,
                  title: 'Business details',
                  subtitle: (u?.businessName ?? '').isNotEmpty ? u!.businessName! : 'Business name, GST number',
                  onTap: () => _navigateToEditScreen(const EditBusinessInfoScreen()),
                ),
              // Address - for all users
              AmRow(
                icon: Icons.location_on_outlined,
                title: 'Address',
                subtitle: place.isEmpty ? 'Address, city, state' : place,
                onTap: () => _navigateToEditScreen(const EditAddressScreen()),
              ),
              // Bank & PAN - astrologers, pandits and sellers
              if (isAstrologer || isMerch)
                AmRow(
                  icon: Icons.account_balance_outlined,
                  title: 'Bank & PAN',
                  subtitle: bankSub.isEmpty ? 'Account details, PAN card' : bankSub,
                  trailing: approved ? lock : null,
                  onTap: () => _navigateToEditScreen(const EditBankDetailsScreen()),
                ),
            ]),
            if (approved) ...[
              const SizedBox(height: 14),
              const AmNote('Name, bank and PAN are locked after approval. Write to support to change them.', tone: AmTone.neutral),
            ],
          ],
        ),
      ),
    );
  }
}
