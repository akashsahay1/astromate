import 'package:dio/dio.dart';
import '../../models/call.dart';
import 'chat_api_service.dart' show apiErrorMessage;
import 'endpoints.dart';

class CallsApiService {
  final Dio _dio;

  CallsApiService(this._dio);

  // Create new call session
  Future<Map<String, dynamic>> createCallSession({
    required String userId,
    required String astrologerId,
    String callType = 'voice', // 'voice' or 'video'
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.calls,
        data: {
          'user_id': userId,
          'astrologer_id': astrologerId,
          'call_type': callType,
        },
      );

      // Handle both 200 (existing session) and 201 (new session)
      if ((response.statusCode == 200 || response.statusCode == 201) && response.data['success'] == true) {
        final CallSession session = CallSession.fromJson(response.data['session']);
        return {
          'success': true,
          'session': session,
          'session_id': response.data['session_id'],
          'message': response.data['message'],
        };
      } else {
        return {
          'success': false,
          'error': response.data['error'] ?? response.data['message'] ?? 'Failed to create call session',
        };
      }
    } on DioException catch (e) {
      return {
        'success': false,
        'error': apiErrorMessage(e),
      };
    } catch (_) {
      return {
        'success': false,
        'error': 'Something went wrong. Please try again.',
      };
    }
  }
}
