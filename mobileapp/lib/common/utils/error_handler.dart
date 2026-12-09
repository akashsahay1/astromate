import 'package:material_ui/material_ui.dart';
import 'package:dio/dio.dart';
import '../design/am_widgets.dart';
import '../../services/api/error_reporting_service.dart';

class AppError {
  final String userMessage; // empty = say nothing (e.g. the user cancelled)
  final String? technicalDetails;
  final ErrorType type;

  AppError({required this.userMessage, this.technicalDetails, required this.type});
}

enum ErrorType { network, authentication, validation, server, permission, notFound, general }

/// A failed API call. [message] is the server's own text (or a plain sentence when there was no reply);
/// [data] is the error body when it was JSON. `toString()` is the message, so it can be shown as is.
class ApiException implements Exception {
  final String message;
  final int? status;
  final Map data;
  ApiException(this.message, {this.status, this.data = const {}});

  factory ApiException.from(DioException e) {
    final body = e.response?.data;
    return ApiException(ErrorHandler._handleDioError(e).userMessage, status: e.response?.statusCode, data: body is Map ? body : const {});
  }

  /// Machine-readable code, e.g. USER_NOT_REGISTERED or CONCURRENT_UPDATE
  String? get code => (data['error_code'] ?? data['error'])?.toString();

  @override
  String toString() => message;
}

class ErrorHandler {
  static const _generic = 'Something went wrong. Please try again.';

  /// Any exception → the text to show. Server errors keep the server's message; our own
  /// `Exception('...')` texts are shown as written; anything else gets a plain sentence.
  static AppError handleError(dynamic error, {String? context}) {
    if (error is DioException) return _handleDioError(error);
    if (error is ApiException) return AppError(userMessage: error.message, technicalDetails: '${error.status} ${error.data}', type: _typeFor(error.status));

    final text = error.toString();
    var message = text;
    while (message.startsWith('Exception: ')) {
      message = message.substring(11);
    }
    if (error is Exception && text.startsWith('Exception: ') && message.isNotEmpty) {
      return AppError(userMessage: message, technicalDetails: text, type: ErrorType.general);
    }
    // A cancelled Google/Apple sign-in is not an error: say nothing
    final lower = text.toLowerCase();
    final cancelled = lower.contains('canceled') || lower.contains('cancelled') || lower.contains('aborted_by_user');
    return AppError(userMessage: cancelled ? '' : _generic, technicalDetails: text, type: ErrorType.general);
  }

  static AppError _handleDioError(DioException error) {
    AppError e(String m, ErrorType t) => AppError(userMessage: m, technicalDetails: error.toString(), type: t);
    final backend = _backendMessage(error.response?.data);

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return e('Connection timed out. Please check your internet and try again.', ErrorType.network);
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
      case DioExceptionType.badCertificate:
        return e('Unable to connect to server. Please check your internet connection.', ErrorType.network);
      case DioExceptionType.cancel:
        return e('Request was cancelled.', ErrorType.general);
      case DioExceptionType.badResponse:
        break;
    }

    final status = error.response?.statusCode ?? 0;
    final type = _typeFor(status);
    if (status == 429) return e(_withRetryAfter(backend, error.response?.data), type);
    return e(
        backend ??
            switch (type) {
              ErrorType.authentication => 'Session expired. Please log in again.',
              ErrorType.permission => 'You don\'t have permission to do this.',
              ErrorType.notFound => 'The requested information could not be found.',
              ErrorType.server => 'Server error. Please try again later.',
              _ => _generic,
            },
        type);
  }

  static ErrorType _typeFor(int? status) => switch (status) {
        null => ErrorType.network,
        401 => ErrorType.authentication,
        403 => ErrorType.permission,
        404 => ErrorType.notFound,
        >= 500 => ErrorType.server,
        _ => ErrorType.validation,
      };

  /// The server's `message`, else a readable `error` (codes like USER_EXISTS are turned into words).
  static String? _backendMessage(dynamic data) {
    if (data is! Map) return null;
    final m = data['message'];
    if (m is String && m.isNotEmpty) return m;
    final err = data['error'];
    if (err is! String || err.isEmpty) return null;
    if (RegExp(r'^[A-Z_]+$').hasMatch(err)) return _codes[err] ?? '${err[0]}${err.substring(1).toLowerCase().replaceAll('_', ' ')}';
    return err;
  }

  static const _codes = {
    'USER_EXISTS': 'An account with this email already exists. Try logging in instead.',
    'EMAIL_EXISTS': 'An account with this email already exists. Try logging in instead.',
    'PHONE_EXISTS': 'An account with this phone number already exists. Try logging in instead.',
    'INVALID_CREDENTIALS': 'Invalid email or password. Please check and try again.',
    'INVALID_CURRENT_PASSWORD': 'Current password is incorrect. Please check and try again.',
    'ACCOUNT_DISABLED': 'Your account has been disabled. Please contact support.',
    'TOO_MANY_REQUESTS': 'Too many attempts. Please wait and try again later.',
    'RATE_LIMIT_EXCEEDED': 'Too many attempts. Please wait and try again later.',
  };

  /// 429: add the wait time when the server's message doesn't already say it.
  static String _withRetryAfter(String? backend, dynamic data) {
    final msg = backend ?? 'Too many attempts. Please wait before trying again.';
    final s = data is Map ? num.tryParse('${data['retryAfter']}')?.toInt() ?? 0 : 0;
    if (backend == null || s <= 0 || RegExp(r'second|minute|hour').hasMatch(msg)) return msg;
    if (s < 60) return '$msg ($s second${s == 1 ? '' : 's'})';
    final (n, unit) = s < 3600 ? ((s / 60).ceil(), 'minute') : ((s / 3600).ceil(), 'hour');
    return '$msg ($n $unit${n == 1 ? '' : 's'})';
  }

  /// Show error to user with appropriate UI
  static void showError(BuildContext context, AppError error) {
    if (error.userMessage.isEmpty) return; // intentional cancellations
    showAmToast(context, error.userMessage, tone: _toneFor(error.type), duration: const Duration(seconds: 4));
  }

  static AmTone _toneFor(ErrorType type) => switch (type) {
        ErrorType.network || ErrorType.permission || ErrorType.validation || ErrorType.notFound => AmTone.warn,
        _ => AmTone.danger,
      };

  /// Log error for debugging (in development) and crash reporting (in production)
  static void logError(AppError error, {StackTrace? stackTrace, Map<String, dynamic>? additionalData, String? context, String? screenName}) {
    debugPrint('ERROR ${error.type.name}: ${error.userMessage} | ${error.technicalDetails}${additionalData == null ? '' : ' | $additionalData'}');
    if (error.userMessage.isEmpty) return; // cancellations: the server needs error_message, nothing to report
    ErrorReportingService.reportError(
      errorType: error.type.name,
      errorMessage: error.userMessage,
      technicalDetails: error.technicalDetails,
      stackTrace: stackTrace?.toString(),
      screenName: screenName,
      context: context,
      severity: switch (error.type) {
        ErrorType.server => 'critical',
        ErrorType.authentication || ErrorType.permission => 'high',
        ErrorType.network || ErrorType.validation => 'medium',
        _ => 'low',
      },
    );
  }
}
