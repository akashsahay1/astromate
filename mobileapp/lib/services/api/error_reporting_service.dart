import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../service_locator.dart';
import '../auth/auth_service.dart';
import '../network/dio_client.dart';
import '../app_info_service.dart';
import 'endpoints.dart';

class ErrorReportingService {
  static final AuthService _authService = getIt<AuthService>();

  /// Report an error to the backend for monitoring
  static Future<void> reportError({
    required String errorType,
    required String errorMessage,
    String? technicalDetails,
    String? stackTrace,
    String? screenName,
    String? context,
    String severity = 'medium',
  }) async {
    try {
      // Don't report errors in debug mode to avoid spam
      if (kDebugMode) {
        return;
      }

      // Get user info if available
      final userInfo = _getUserInfo();

      final errorData = {
        'error_type': errorType,
        'error_message': errorMessage,
        'technical_details': technicalDetails,
        'stack_trace': stackTrace,
        'screen_name': screenName,
        'context': context,
        'severity': severity,
        'user_id': userInfo['user_id'],
        'user_type': userInfo['user_type'],
      };

      await DioClient.instance.post(
        ApiEndpoints.reportError,
        data: errorData,
        options: Options(
          headers: {
            'x-app-version': AppInfoService.fullVersion,
            'x-platform': _getPlatform(),
          },
        ),
      );

      debugPrint('✅ Error reported successfully');
    } catch (e) {
      // Don't throw errors when reporting errors to avoid infinite loops
      debugPrint('❌ Failed to report error: $e');
    }
  }

  // ponytail: temporary call trace (Arvind's phone declines calls by itself); remove once found
  static void callTrace(String step, [String? detail]) => reportError(
        errorType: 'call_trace',
        errorMessage: step,
        context: detail,
        technicalDetails: StackTrace.current.toString().split('\n').take(8).join('\n'),
        severity: 'low',
      );

  /// Get user information for error reporting
  static Map<String, String?> _getUserInfo() {
    final user = _authService.currentUser;
    return {'user_id': user?.id, 'user_type': user?.role.name};
  }

  /// Get current platform
  static String _getPlatform() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'android';
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      return 'ios';
    } else {
      return 'web';
    }
  }
}