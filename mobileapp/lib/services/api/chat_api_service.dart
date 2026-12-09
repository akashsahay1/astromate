import 'dart:io';
import 'package:dio/dio.dart';
import '../../models/chat.dart';
import 'endpoints.dart';
import '../../common/utils/error_handler.dart' show ApiException;

class ChatApiService {
  final Dio _dio;

  ChatApiService(this._dio);

  // Get user's chat sessions
  Future<Map<String, dynamic>> getChatSessions({
    required String userId,
    String userType = 'customer',
    String? status,
    int limit = 20,
    int page = 1,
  }) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.chat,
        queryParameters: {
          'userId': userId,
          'userType': userType,
          'status': ?status,
          'limit': limit,
          'page': page,
        },
      );

      if (response.statusCode == 200 && response.data['success']) {
        final List<dynamic> sessionsJson = response.data['chat_sessions'] ?? [];
        final List<ChatSession> sessions = sessionsJson
            .map((json) => ChatSession.fromJson(json))
            .toList();

        return {
          'success': true,
          'chat_sessions': sessions,
          'pagination': response.data['pagination'],
        };
      } else {
        return {
          'success': false,
          'error': response.data['error'] ?? 'Failed to fetch chat sessions',
          'chat_sessions': <ChatSession>[],
        };
      }
    } on DioException catch (e) {
      return {
        'success': false,
        'error': apiErrorMessage(e),
        'chat_sessions': <ChatSession>[],
      };
    } catch (_) {
      return {
        'success': false,
        'error': 'Something went wrong. Please try again.',
        'chat_sessions': <ChatSession>[],
      };
    }
  }

  // Create new chat session
  Future<Map<String, dynamic>> createChatSession({
    required String userId,
    required String astrologerId,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.chat,
        data: {
          'user_id': userId,
          'astrologer_id': astrologerId,
        },
      );

      // 201 = new chat; 200 = the chat with this astrologer is already open (double tap / reopening): resume it
      if ((response.statusCode == 200 || response.statusCode == 201) && response.data['success'] == true) {
        final ChatSession session = ChatSession.fromJson(response.data['session']);
        return {
          'success': true,
          'session': session,
          'session_id': response.data['session_id'],
          'message': response.data['message'],
        };
      } else {
        return {
          'success': false,
          'error': response.data['error'] ?? 'Failed to create chat session',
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

  // Get messages for session
  Future<Map<String, dynamic>> getMessages({
    required String sessionId,
    String? userId,
    String? userType,
    int limit = 50,
    int page = 1,
  }) async {
    try {
      final Map<String, dynamic> queryParams = {
        'sessionId': sessionId,
        'limit': limit,
        'page': page,
      };

      if (userId != null) queryParams['userId'] = userId;
      if (userType != null) queryParams['userType'] = userType;

      final response = await _dio.get(
        ApiEndpoints.chatMessages,
        queryParameters: queryParams,
      );

      if (response.statusCode == 200 && response.data['success']) {
        final List<dynamic> messagesJson = response.data['messages'] ?? [];
        final List<ChatMessage> messages = messagesJson
            .map((json) => ChatMessage.fromJson(json))
            .toList();

        return {
          'success': true,
          'messages': messages,
          'pagination': response.data['pagination'],
        };
      } else {
        return {
          'success': false,
          'error': response.data['error'] ?? 'Failed to fetch messages',
          'messages': <ChatMessage>[],
        };
      }
    } on DioException catch (e) {
      return {
        'success': false,
        'error': apiErrorMessage(e),
        'messages': <ChatMessage>[],
      };
    } catch (_) {
      return {
        'success': false,
        'error': 'Something went wrong. Please try again.',
        'messages': <ChatMessage>[],
      };
    }
  }

  // Upload chat attachment
  Future<Map<String, dynamic>> uploadAttachment({
    required File file,
    required String sessionId,
  }) async {
    try {
      final fileName = file.path.split('/').last;
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          file.path,
          filename: fileName,
        ),
        'session_id': sessionId,
      });

      final response = await _dio.post(
        ApiEndpoints.chatAttachments,
        data: formData,
        options: Options(
          contentType: 'multipart/form-data',
        ),
      );

      if (response.statusCode == 200 && response.data['success']) {
        return {
          'success': true,
          'image_url': response.data['data']['image_url'],
          'file_path': response.data['data']['file_path'],
          'file_id': response.data['data']['file_id'],
        };
      } else {
        return {
          'success': false,
          'error': response.data['error'] ?? 'Failed to upload attachment',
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

  /// Report a chat (App Store / Play requirement for user-to-user messaging). Returns the server's message.
  Future<String?> reportChat(String sessionId, {required String reason, required String details}) async {
    final res = await _dio.post('${ApiEndpoints.chatById(sessionId)}/report', data: {'reason': reason, 'details': details});
    return res.data is Map ? res.data['message'] as String? : null;
  }
}

/// User-facing message for a failed request (shared by the chat and call API services): the server's own text.
String apiErrorMessage(DioException e) => ApiException.from(e).message;
