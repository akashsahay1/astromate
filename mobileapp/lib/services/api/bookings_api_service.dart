import 'package:dio/dio.dart';
import '../../models/booking.dart';
import '../../models/site_content.dart';
import '../service_locator.dart';

/// Wallet top-up needed: the API answered 402 INSUFFICIENT_BALANCE.
class InsufficientBalance implements Exception {
  final double required, available;
  const InsufficientBalance(this.required, this.available);
  double get shortfall => (required - available).clamp(0, double.infinity).toDouble();
  @override
  String toString() => 'Your wallet has ₹${available.toStringAsFixed(0)}; ₹${required.toStringAsFixed(0)} is needed.';
}

/// Puja / mantra bookings for customers and pandits. The shared Dio adds the Bearer token and refreshes it.
class BookingsApi {
  BookingsApi._();
  static Dio get _dio => getIt<Dio>();

  /// Runs [call], turning API errors into an Exception carrying the server's message.
  static Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      final d = e.response?.data;
      if (d is Map && d['error'] == 'INSUFFICIENT_BALANCE') {
        throw InsufficientBalance((d['required'] as num?)?.toDouble() ?? 0, (d['available'] as num?)?.toDouble() ?? 0);
      }
      final msg = d is Map ? d['message'] as String? : null;
      throw Exception(msg ??
          (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout
              ? 'No internet connection. Please try again.'
              : 'Something went wrong. Please try again.'));
    }
  }

  /// type: puja | mantra | consultation (the Mool Yojana price plans).
  static Future<List<PujaService>> services(String type) => _run(() async {
        final r = await _dio.get(switch (type) { 'mantra' => '/site/mantra_services', 'consultation' => '/site/mool_yojana', _ => '/site/pooja_services' });
        return [for (final j in (r.data['data'] as List? ?? [])) PujaService.fromJson(Map<String, dynamic>.from(j), type)];
      });

  // ---- public site content (home sections) ----
  static Future<List<BlogPost>> blogPosts() => _run(() async =>
      [for (final j in ((await _dio.get('/site/blog_posts')).data['data'] as List? ?? [])) BlogPost.fromJson(Map<String, dynamic>.from(j))]);

  static Future<List<AstroArticle>> articles() => _run(() async =>
      [for (final j in ((await _dio.get('/site/astrology_articles')).data['data'] as List? ?? [])) AstroArticle.fromJson(Map<String, dynamic>.from(j))]);

  static List<Booking> _list(Response r) =>
      [for (final j in (r.data['data']?['bookings'] as List? ?? [])) Booking.fromJson(Map<String, dynamic>.from(j))];

  // ---- customer ----
  static Future<List<Booking>> myBookings() => _run(() async => _list(await _dio.get('/bookings', queryParameters: {'limit': 50})));

  /// Creates the booking and pays it from the wallet in one call (nothing is created when the wallet is short).
  static Future<Booking> bookAndPay({
    required PujaService service,
    required DateTime scheduledAt,
    String? address, // not needed for consultations
    String? notes,
  }) =>
      _run(() async {
        final r = await _dio.post('/bookings', data: {
          'booking_type': service.type,
          'service_id': service.id,
          'scheduled_at': scheduledAt.toUtc().toIso8601String(),
          if (address != null && address.isNotEmpty) 'address': address,
          if (notes != null && notes.isNotEmpty) 'notes': notes,
          'pay_now': true,
        });
        return Booking.fromJson(Map<String, dynamic>.from(r.data['data']));
      });

  static Future<Booking> pay(String bookingId) =>
      _run(() async => Booking.fromJson(Map<String, dynamic>.from((await _dio.post('/bookings/$bookingId/pay')).data['data'])));

  /// Returns the server message (mentions the refund when there was one).
  static Future<String> cancel(String bookingId) =>
      _run(() async => '${(await _dio.post('/bookings/$bookingId/cancel', data: {})).data['message'] ?? 'Booking cancelled'}');

  /// reason: late | no_show | other. Allowed once the booking is 15 min late and not started.
  static Future<String> report(String bookingId, String reason, String message) =>
      _run(() async => '${(await _dio.post('/bookings/$bookingId/report', data: {'reason': reason, 'message': message})).data['message'] ?? 'Reported'}');

  // ---- assignee: role 'pandit' (puja / mantra) or 'astrologer' (consultation plans) ----
  /// Free in-app call with the other side of a confirmed booking (phone numbers are never shared):
  /// {session_id, receiver: {id, name, profile_image}, booking: {booking_id, service_name}}
  static Future<Map<String, dynamic>> startCall(String bookingId) =>
      _run(() async => Map<String, dynamic>.from((await _dio.post('/bookings/$bookingId/call')).data));

  static Future<List<Booking>> assignedBookings(String role, List<String> statuses) =>
      _run(() async => _list(await _dio.get('/$role/bookings', queryParameters: {'status': statuses.join(','), 'limit': 50})));

  static Future<Map<String, dynamic>> assignedSummary(String role) =>
      _run(() async => Map<String, dynamic>.from((await _dio.get('/$role/summary')).data['data'] ?? {}));

  /// action: accept | start | complete | decline (decline needs a reason).
  static Future<void> assignedAction(String role, String bookingId, String action, {String? reason}) =>
      _run(() => _dio.patch('/$role/bookings/$bookingId', data: {'action': action, 'reason': ?reason}));
}
