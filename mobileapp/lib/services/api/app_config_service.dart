import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../service_locator.dart';
import '../auth/auth_service.dart';

/// The server's /app-config (Razorpay key, GST rate…), fetched once through the shared Dio and cached.
class AppConfigService {
  AppConfigService._();
  static final AppConfigService instance = AppConfigService._();

  Map<String, dynamic>? _cached;
  DateTime? _fetchedAt;

  /// Null when signed out (the endpoint needs a login). Cached for 30 minutes.
  Future<Map<String, dynamic>?> getConfig() async {
    if (_cached != null && DateTime.now().difference(_fetchedAt!) < const Duration(minutes: 30)) return _cached;
    if (getIt<AuthService>().authToken == null) return null;
    final d = (await getIt<Dio>().get('/app-config')).data;
    if (d is! Map || d['success'] != true || d['config'] is! Map) throw Exception('Invalid app config response');
    _fetchedAt = DateTime.now();
    return _cached = Map<String, dynamic>.from(d['config'] as Map);
  }

  /// GST rate, 18 when signed out or the call fails.
  Future<double> getGSTRate() async {
    try {
      return ((await getConfig())?['commission']?['gstRate'] as num? ?? 18).toDouble();
    } catch (e) {
      debugPrint('App config: GST rate failed: $e');
      return 18.0;
    }
  }
}
