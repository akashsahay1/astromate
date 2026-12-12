import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';
import '../../models/user.dart';
import '../../models/enums.dart';
import '../../models/product.dart';
import '../../models/astrologer.dart';
import '../local/local_storage_service.dart';
import 'endpoints.dart';
import '../../common/utils/error_handler.dart';

/// Account, wallet, astrologer and session calls. The auth token is added by DioClient's interceptor.
/// Every failed call throws [ApiException] carrying the server's own message.
class UserApiService {
  final Dio _dio;
  final LocalStorageService _localStorage;

  UserApiService(this._dio, this._localStorage);

  Future<T> _req<T>(Future<Response> Function() call, T Function(dynamic data) parse) async {
    try {
      return parse((await call()).data);
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }

  /// For screens that read `{success, message}` instead of catching.
  Future<Map<String, dynamic>> _result(Future<Map<String, dynamic>> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    }
  }

  static Map<String, dynamic> _data(dynamic d) => Map<String, dynamic>.from((d is Map ? d['data'] : null) ?? const {});

  /// Throws the server's message unless the body says success: true.
  static dynamic _ok(dynamic d, String fallback) {
    if (d is Map && d['success'] == true) return d['data'];
    throw ApiException(d is Map && d['message'] is String ? d['message'] as String : fallback);
  }

  static Future<MultipartFile> _file(String path) {
    final name = path.split('/').last;
    final ext = name.toLowerCase().split('.').last;
    final type = switch (ext) { 'jpg' || 'jpeg' => 'image/jpeg', 'png' || 'webp' || 'heic' || 'heif' => 'image/$ext', _ => null };
    return MultipartFile.fromFile(path, filename: name, contentType: type == null ? null : MediaType.parse(type));
  }

  // ---- Account ----

  Future<User> registerUser({
    required String name,
    required String email,
    required String password,
    required String phone,
    required UserRole role,
    DateTime? dateOfBirth,
    String? timeOfBirth,
    String? placeOfBirth,
    String? gender,
    String? authType = 'email',
    String? googleIdToken,
    String? googleAccessToken,
    String? experience,
    String? bio,
    String? languages,
    String? qualifications,
    String? skills,
    String? address,
    String? city,
    String? state,
    String? country,
    String? zip,
    double? callRate,
    double? chatRate,
    double? videoRate,
    String? profileImagePath,
    String? accountHolderName,
    String? accountNumber,
    String? bankName,
    String? ifscCode,
    String? panCardImagePath,
    String? username,
  }) async {
    bool has(String? s) => s != null && s.isNotEmpty;
    final expert = role == UserRole.astrologer || role == UserRole.pandit;
    final body = <String, dynamic>{
      'full_name': name,
      if (has(username)) 'username': username,
      'email_address': email,
      if (authType != 'google') 'password': password,
      'phone_number': phone,
      'user_type': role.name,
      'auth_type': authType ?? 'email',
      'date_of_birth': dateOfBirth?.toIso8601String(),
      'time_of_birth': timeOfBirth,
      'place_of_birth': placeOfBirth,
      if (has(gender)) 'gender': gender,
      'google_id_token': googleIdToken,
      'google_access_token': googleAccessToken,
      if (has(experience)) 'experience_years': experience,
      if (has(bio)) 'bio': bio,
      if (has(qualifications)) 'qualifications': qualifications!.split(', '),
      if (has(languages)) 'languages': languages!.split(', '),
      if (has(skills)) 'skills': skills!.split(', '),
      if (has(address)) 'address': address,
      if (has(city)) 'city': city,
      if (has(state)) 'state': state,
      if (has(country)) 'country': country,
      if (has(zip)) 'zip': zip,
      'call_rate': ?callRate,
      'chat_rate': ?chatRate,
      'video_rate': ?videoRate,
      if (expert && has(accountHolderName) && has(accountNumber) && has(bankName) && has(ifscCode))
        'bank_details': {'account_holder_name': accountHolderName, 'account_number': accountNumber, 'bank_name': bankName, 'ifsc_code': ifscCode},
    };

    Object data = body;
    if (profileImagePath != null || (expert && panCardImagePath != null)) {
      final form = FormData();
      body.forEach((k, v) {
        if (v != null) form.fields.add(MapEntry(k, v is Map || v is List ? json.encode(v) : v.toString()));
      });
      if (profileImagePath != null) form.files.add(MapEntry('profile_image', await _file(profileImagePath)));
      if (expert && panCardImagePath != null) form.files.add(MapEntry('pan_card_image', await _file(panCardImagePath)));
      data = form;
    }
    return _req(() => _dio.post(ApiEndpoints.register, data: data), (d) => User.fromJson(d['data']?['user'] ?? d['data'] ?? d));
  }

  /// Email/password or Google login. A Google account with no profile yet throws ApiException with code USER_NOT_REGISTERED.
  Future<Map<String, dynamic>> loginUser({required String email, String? password, String? authType, String? googleAccessToken, String? googlePhotoUrl, String? googleDisplayName}) =>
      _req(
        () => _dio.post(ApiEndpoints.login, data: {
          'email_address': email,
          'password': ?password,
          'auth_type': ?authType,
          'google_access_token': ?googleAccessToken,
          'google_photo_url': ?googlePhotoUrl,
          'google_display_name': ?googleDisplayName,
        }),
        (d) {
          final r = d['data'] ?? d;
          return {'user': User.fromJson(r['user'] ?? r), 'token': r['access_token'] ?? r['token'] ?? '', 'refresh_token': r['refresh_token'] ?? ''};
        },
      );

  // ---- Expert certificates (name + photo, public) ----

  Future<({List<Map<String, dynamic>> items, bool locked})> getCertificates() => _req(() => _dio.get('/users/certificates'), (d) {
        final data = _data(d);
        return (items: [for (final c in (data['certificates'] as List? ?? const [])) Map<String, dynamic>.from(c as Map)], locked: data['locked'] == true);
      });

  Future<void> addCertificate(String name, String imagePath) async {
    final form = FormData.fromMap({'name': name, 'file': await _file(imagePath)});
    await _req(() => _dio.post('/users/certificates', data: form), (d) => _ok(d, 'Could not add the certificate'));
  }

  Future<void> deleteCertificate(String id) =>
      _req(() => _dio.delete('/users/certificates', queryParameters: {'id': id}), (d) => _ok(d, 'Could not remove the certificate'));

  Future<User> getCurrentUser() => _req(() => _dio.get('/users/profile'), (d) => User.fromJson(d['user'] ?? d['data'] ?? d));

  /// JSON, or multipart when an image is attached.
  Future<User> updateUserProfile({required Map<String, dynamic> userData, String? profileImagePath, String? panCardImagePath}) async {
    Object data = userData;
    if (profileImagePath != null || panCardImagePath != null) {
      data = FormData.fromMap({
        if (profileImagePath != null) 'profile_image': await _file(profileImagePath),
        if (panCardImagePath != null) 'pan_card_image': await _file(panCardImagePath),
        ...userData,
      });
    }
    return _req(() => _dio.put('/users/profile', data: data), (d) => User.fromJson(d['user'] ?? d['data'] ?? d));
  }

  /// Never throws: logging out must work offline too.
  Future<void> logoutUser() async {
    try {
      await _dio.post(ApiEndpoints.logout);
    } on DioException catch (_) {}
  }

  // ---- Wallet ----

  Future<Map<String, dynamic>> getWalletBalance() =>
      _req(() => _dio.get(ApiEndpoints.userWalletBalance), (d) => Map<String, dynamic>.from(_ok(d, 'Could not load your balance') ?? const {}));

  Future<Map<String, dynamic>> getWalletTransactions({int limit = 20, int offset = 0}) =>
      _req(() => _dio.get(ApiEndpoints.userWalletTransactions, queryParameters: {'limit': '$limit', 'offset': '$offset'}), _data);

  Future<Map<String, dynamic>> createRazorpayOrder({required double amount, String? currency, String? receipt, String? purpose, String? orderType, String? orderId}) => _req(
        () => _dio.post('/payments/razorpay/create-order', data: {
          'amount': amount,
          'order_id': ?orderId,
          'currency': currency ?? 'INR',
          'receipt': ?receipt,
          'purpose': purpose ?? 'wallet_recharge',
          'order_type': orderType ?? 'wallet',
        }),
        _data,
      );

  /// Verify a Razorpay checkout on the server. The server checks the signature, then credits the wallet
  /// or marks the shop order paid (it knows which from the order it created) — exactly once.
  Future<Map<String, dynamic>> verifyRazorpayPayment({required String orderId, required String paymentId, required String signature}) => _req(
        () => _dio.post('/payments/razorpay/verify', data: {'razorpay_order_id': orderId, 'razorpay_payment_id': paymentId, 'razorpay_signature': signature}),
        _data,
      );

  // ---- Consultations ----

  Future<Map<String, dynamic>> getConsultationHistory({int limit = 20, int offset = 0, String? type}) => _req(
        () => _dio.get(ApiEndpoints.customerConsultationsHistory, queryParameters: {'limit': '$limit', 'offset': '$offset', 'type': ?type}),
        _data,
      );

  /// The astrologer's consultations, mapped to the customer-history shape (history.dart and consultations.dart read both).
  Future<Map<String, dynamic>> getAstrologerConsultations({int limit = 20, int page = 1, String? status, String? type}) => _req(
        () => _dio.get(ApiEndpoints.astrologerConsultations, queryParameters: {'limit': '$limit', 'page': '$page', 'status': ?status, 'type': ?type}),
        (d) {
          final data = _ok(d, 'Failed to load consultations') ?? const {};
          final list = [
            for (final c in (data['consultations'] as List? ?? []))
              <String, dynamic>{
                'id': c['consultation_id'] ?? c['id'] ?? '',
                'session_id': c['consultation_id'] ?? c['id'] ?? '',
                'consultation_id': c['consultation_id'] ?? c['id'] ?? '',
                // history screen reads astrologer_*, consultations screen client_*
                'astrologer_id': c['client_id'] ?? '',
                'astrologer_name': c['client_name'] ?? 'Unknown Client',
                'astrologer_image': c['client_image'],
                'client_id': c['client_id'] ?? '',
                'client_name': c['client_name'] ?? 'Unknown Client',
                'client_image': c['client_image'],
                'client_phone': c['client_phone'],
                'client_email': c['client_email'],
                'type': c['type'] ?? c['service_type'] ?? 'voice_call', // chat, voice_call, video_call
                'duration': '${c['duration_minutes'] ?? 0} min',
                'duration_minutes': c['duration_minutes'] ?? 0,
                'amount': c['total_amount'] ?? c['amount'] ?? 0,
                'total_amount': c['total_amount'] ?? c['amount'] ?? 0,
                'created_at': c['created_at'] ?? c['scheduled_time'],
                'scheduled_time': c['scheduled_time'] ?? c['created_at'],
                'status': c['status'] ?? 'completed',
                'rating': c['rating'],
                'review': c['review'],
              },
          ];
          return {
            'success': true,
            'consultations': list,
            'has_more': data['pagination']?['has_next'] ?? data['has_more'] ?? false,
            'total_count': data['pagination']?['total_consultations'] ?? data['total'] ?? 0,
          };
        },
      );

  /// Join, end, add notes or cancel. Returns {success, message, data}.
  Future<Map<String, dynamic>> updateConsultation({required String consultationId, required String action, String? notes, String? sessionType}) => _result(
        () => _req(
          () => _dio.put(ApiEndpoints.astrologerConsultations, data: {'consultation_id': consultationId, 'action': action, 'notes': ?notes, 'session_type': ?sessionType}),
          (d) => {'success': true, 'message': d['message'] ?? 'Consultation updated successfully', 'data': d['data'] ?? {}},
        ),
      );

  // ---- Astrologers ----

  Future<Map<String, dynamic>> getAvailableAstrologers({int limit = 10, int offset = 0, bool onlineOnly = false, bool featuredOnly = true}) => _req(
        () => _dio.get(ApiEndpoints.astrologersAvailable,
            queryParameters: {'limit': '$limit', 'offset': '$offset', 'online_only': '$onlineOnly', 'featured': '$featuredOnly'}),
        _data,
      );

  Future<Astrologer> getAstrologerById(String astrologerId) =>
      _req(() => _dio.get(ApiEndpoints.astrologerProfileById(astrologerId)), (d) => Astrologer.fromJson(d['data']));

  /// Stats, earnings and recent activity for the astrologer home.
  Future<Map<String, dynamic>> getAstrologerDashboard() => _req(() => _dio.get(ApiEndpoints.astrologerDashboard), (d) {
        final data = _ok(d, 'Failed to load dashboard') ?? const {};
        final stats = data['stats'] ?? {};
        final earnings = stats['earnings'] ?? {};
        final chat = stats['chat_sessions'] ?? {};
        final call = stats['call_sessions'] ?? {};
        double money(dynamic v) => (v as num? ?? 0).toDouble();
        return {
          'success': true,
          'profile': data['profile'],
          'today_consultations': (chat['today'] ?? 0) + (call['today'] ?? 0),
          'total_consultations': (chat['total'] ?? 0) + (call['total'] ?? 0),
          'today_earnings': money(earnings['today']),
          'total_earnings': money(earnings['total']),
          'this_week_earnings': money(earnings['this_week']),
          'this_month_earnings': money(earnings['this_month']),
          'recent_activity': data['recent_activity'],
          'charts': data['charts'],
          'raw_data': data,
        };
      });

  /// Returns {success, message, isOnline}.
  Future<Map<String, dynamic>> updateAstrologerOnlineStatus(bool isOnline) => _result(
        () => _req(
          () => _dio.put(ApiEndpoints.astrologerDashboard, data: {'is_online': isOnline}),
          (d) => {'success': d['success'] == true, 'message': d['message'] ?? 'Status updated successfully', 'isOnline': isOnline},
        ),
      );

  /// Languages and skills for the expert forms (cached locally).
  Future<Map<String, List<String>>> getAstrologerOptions() async {
    final cached = _localStorage.getCachedAstrologerOptions();
    if (cached != null) return cached;
    final options = await _req(() => _dio.get(ApiEndpoints.publicAstrologerOptions), (d) => {
          'languages': List<String>.from(d['languages'] ?? []),
          'skills': List<String>.from(d['skills'] ?? []),
        });
    await _localStorage.saveAstrologerOptions(options);
    return options;
  }

  Future<Map<String, dynamic>> getPendingPayoutStatus() =>
      _result(() => _req(() => _dio.get(ApiEndpoints.astrologerPayouts), (d) => Map<String, dynamic>.from(d)));

  Future<Map<String, dynamic>> requestAstrologerPayout({required double amount}) =>
      _result(() => _req(() => _dio.post(ApiEndpoints.astrologerPayouts, data: {'amount': amount}), (d) => Map<String, dynamic>.from(d)));

  // ---- Shop ----

  Future<List<Product>> getFeaturedProducts({int limit = 6}) =>
      _req(() => _dio.get(ApiEndpoints.products, queryParameters: {'limit': '$limit', 'featured': 'true'}), (d) => Product.listFromJson(d['products']));

  // ---- Push + sessions ----

  Future<void> updateFcmToken({required String fcmToken, String? voipToken}) =>
      _req(() => _dio.patch(ApiEndpoints.updateFcmToken, data: {'fcmToken': fcmToken, 'voipToken': ?voipToken}), (_) {});

  Future<void> createSession({required String sessionId, required String sessionType, required String astrologerId, required String userId}) => _req(
        () => _dio.post(ApiEndpoints.sessions, data: {'sessionId': sessionId, 'sessionType': sessionType, 'astrologerId': astrologerId, 'userId': userId}),
        (_) {},
      );

  /// BillingService reads [ApiException.status] to tell refusals from network failures.
  Future<void> updateSessionBilling({required String sessionId, required String sessionType, required int durationMinutes, required double totalAmount}) => _req(
        () => _dio.patch(ApiEndpoints.sessions,
            data: {'sessionId': sessionId, 'sessionType': sessionType, 'durationMinutes': durationMinutes, 'totalAmount': totalAmount}),
        (_) {},
      );

  Future<void> endSession({required String sessionId, required int durationMinutes, required double totalAmount}) => _req(
        () => _dio.patch('${ApiEndpoints.sessions}/$sessionId/end', data: {'durationMinutes': durationMinutes, 'totalAmount': totalAmount, 'status': 'completed'}),
        (_) {},
      );

  // ---- Email codes (verify an email change) ----

  /// Returns {success, expiry_seconds} or {success: false, error}.
  Future<Map<String, dynamic>> sendUnifiedOTP({required String identifier, required String authType}) async {
    try {
      return await _req(() => _dio.post(ApiEndpoints.sendOtp, data: {'identifier': identifier, 'auth_type': authType}),
          (d) => {'success': true, 'message': d['message'] ?? 'OTP sent successfully', 'expiry_seconds': d['expiry_seconds'] ?? 300});
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message};
    }
  }

  /// Returns {success} or {success: false, error, remaining_attempts}.
  Future<Map<String, dynamic>> verifyUnifiedOTP({required String identifier, required String otp, required String authType}) async {
    try {
      return await _req(() => _dio.post(ApiEndpoints.verifyOtp, data: {'identifier': identifier, 'otp': otp, 'auth_type': authType}),
          (d) => {'success': true, 'message': d['message'] ?? 'OTP verified successfully'});
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message, 'remaining_attempts': e.data['remaining_attempts']};
    }
  }
}
