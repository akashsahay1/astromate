import 'package:dio/dio.dart';

/// User-facing text for a failed shop API call (cart, orders, products): the server's `message`
/// when it sent one, else a plain sentence. Never raw exception text.
String shopApiError(Object e) {
  if (e is DioException) {
    final d = e.response?.data;
    if (d is Map && d['message'] is String) return d['message'] as String;
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Connection timeout. Please try again.';
      case DioExceptionType.connectionError:
        return 'No internet connection. Please check your network.';
      default:
    }
  }
  return 'Something went wrong. Please try again.';
}
