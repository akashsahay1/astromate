import 'enums.dart';

class Astrologer {
  final String id;
  final String fullName;
  /// Short unique handle (3–15 chars) shown instead of the full name, which can be long.
  final String? username;
  /// Public ID like AST001.
  final String? displayId;
  final String emailAddress;
  final String? phoneNumber;
  final String? profileImage; // Resolved image URL from API
  final String? bio;
  final List<String> qualifications;
  final List<({String name, String url})> certificates; // name + photo, shown on the public profile
  final List<String> languages;
  final List<String> skills;
  final int experienceYears;
  final bool isOnline;
  final bool isBusy; // on a call or chat (or ringing) right now
  final String? accountStatus;
  final VerificationStatus verificationStatus;
  final bool isAvailable;
  final double rating;
  final int totalReviews;
  final int totalConsultations;
  final double chatRate;
  final double callRate;
  final double videoRate;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Astrologer({
    required this.id,
    required this.fullName,
    this.username,
    this.displayId,
    required this.emailAddress,
    this.phoneNumber,
    this.profileImage,
    this.bio,
    required this.qualifications,
    this.certificates = const [],
    required this.languages,
    required this.skills,
    required this.experienceYears,
    required this.isOnline,
    this.isBusy = false,
    required this.accountStatus,
    required this.verificationStatus,
    required this.isAvailable,
    required this.rating,
    required this.totalReviews,
    required this.totalConsultations,
    required this.chatRate,
    required this.callRate,
    required this.videoRate,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Astrologer.fromJson(Map<String, dynamic> json) {
    return Astrologer(
      id: (json['id'] ?? json['user_id'] ?? json['_id'] ?? '').toString(),
      fullName: (json['full_name'] ?? json['name'] ?? 'Unknown').toString(),
      username: json['username']?.toString(),
      displayId: json['display_id']?.toString(),
      emailAddress: (json['email_address'] ?? json['email'] ?? '').toString(),
      phoneNumber: json['phone_number']?.toString(),
      profileImage: json['profile_image']?.toString(),
      bio: json['bio']?.toString(),
      qualifications: _parseStringList(json['qualifications']),
      certificates: [
        for (final c in (json['certificates'] is List ? json['certificates'] as List : const []))
          if (c is Map && c['url'] != null) (name: (c['name'] ?? '').toString(), url: c['url'].toString()),
      ],
      languages: _parseStringList(json['languages']),
      skills: _parseStringList(json['skills']),
      experienceYears: _parseInt(json['experience_years']),
      isOnline: _parseBool(json['is_online']),
      isBusy: json['status'] == 'busy',
      accountStatus: json['account_status']?.toString(),
      verificationStatus: _parseVerificationStatus(json),
      isAvailable: _parseBool(json['is_available'], true), // Default to available
      rating: _parseDouble(json['rating']),
      totalReviews: _parseInt(json['total_reviews']),
      totalConsultations: _parseInt(json['total_consultations']),
      chatRate: _parseDouble(json['chat_rate']),
      callRate: _parseDouble(json['call_rate']),
      videoRate: _parseDouble(json['video_rate']),
      createdAt: _parseDateTime(json['created_at']),
      updatedAt: _parseDateTime(json['updated_at']),
    );
  }

  static DateTime _parseDateTime(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is DateTime) return value;
    try {
      return DateTime.parse(value.toString());
    } catch (e) {
      return DateTime.now();
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'full_name': fullName,
      'certificates': [for (final c in certificates) {'name': c.name, 'url': c.url}],
      'username': username,
      'display_id': displayId,
      'email_address': emailAddress,
      'phone_number': phoneNumber,
      'profile_image': profileImage,
      'bio': bio,
      'qualifications': qualifications,
      'languages': languages,
      'skills': skills,
      'experience_years': experienceYears,
      'is_online': isOnline,
      'account_status': accountStatus,
      'verification_status': verificationStatus.name,
      'is_available': isAvailable,
      'rating': rating,
      'total_reviews': totalReviews,
      'total_consultations': totalConsultations,
      'chat_rate': chatRate,
      'call_rate': callRate,
      'video_rate': videoRate,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  // Helper methods for safe type parsing with defaults
  static double _parseDouble(dynamic value, [double defaultValue = 0.0]) {
    if (value == null) return defaultValue;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      return parsed ?? defaultValue;
    }
    return defaultValue;
  }

  static int _parseInt(dynamic value, [int defaultValue = 0]) {
    if (value == null) return defaultValue;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) {
      final parsed = int.tryParse(value);
      return parsed ?? defaultValue;
    }
    return defaultValue;
  }

  static bool _parseBool(dynamic value, [bool defaultValue = false]) {
    if (value == null) return defaultValue;
    if (value is bool) return value;
    if (value is String) {
      return value.toLowerCase() == 'true' || value == '1';
    }
    if (value is int) return value == 1;
    return defaultValue;
  }

  static List<String> _parseStringList(dynamic value) {
    if (value == null) return [];
    if (value is List) {
      return value.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).toList();
    }
    if (value is String) {
      // Handle comma-separated string
      if (value.isEmpty) return [];
      return value.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    }
    return [];
  }

  static VerificationStatus _parseVerificationStatus(Map<String, dynamic> json) {
    // Parse verification_status field with fallback
    final explicitStatus = json['verification_status']?.toString();
    if (explicitStatus == null || explicitStatus.isEmpty) {
      return VerificationStatus.pending; // Default to pending
    }
    try {
      return VerificationStatusExtension.fromString(explicitStatus);
    } catch (e) {
      return VerificationStatus.pending;
    }
  }

  // Helper getters
  String get displayName => (username != null && username!.isNotEmpty) ? username! : fullName;
  String get qualificationsText => qualifications.join(', ');
  String get languagesText => languages.join(', ');
  String get skillsText => skills.join(', ');
  String get experienceText => '$experienceYears+ years';
  String get ratingText => rating.toStringAsFixed(1);
  String get onlineStatusText => isOnline ? 'Online' : 'Offline';

  /// 'online' | 'busy' | 'offline' as loaded; the live value is [SocketService.liveStatus].
  String get status => !isOnline ? 'offline' : isBusy ? 'busy' : 'online';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Astrologer && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'Astrologer(id: $id, name: $fullName, online: $isOnline)';
  }
}
