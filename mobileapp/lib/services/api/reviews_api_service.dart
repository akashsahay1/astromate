import 'package:dio/dio.dart';
import '../../common/utils/error_handler.dart';

/// Every call returns the server's JSON map, or `{success: false, error: <readable text>}`.
class ReviewsApiService {
  final Dio _dio;

  ReviewsApiService(this._dio);

  Future<Map<String, dynamic>> _send(Future<Response> Function() request, String failed) async {
    try {
      final data = (await request()).data;
      if (data is Map<String, dynamic> && data['success'] == true) return data;
      final error = data is Map ? (data['error'] ?? data['message']) : null;
      return {'success': false, 'error': error is String && error.isNotEmpty ? error : failed};
    } catch (e) {
      final message = ErrorHandler.handleError(e).userMessage;
      return {'success': false, 'error': message.isEmpty ? failed : message};
    }
  }

  /// Reviews for an astrologer; each has `is_mine` when the caller wrote it
  Future<Map<String, dynamic>> getAstrologerReviews(String astrologerId) =>
      _send(() => _dio.get('/astrologers/reviews', queryParameters: {'astrologer_id': astrologerId}), "Couldn't load reviews");

  Future<Map<String, dynamic>> addReview({required String astrologerId, required String userId, required int rating, String? comment}) =>
      _send(() => _dio.post('/astrologers/reviews', data: {'astrologer_id': astrologerId, 'user_id': userId, 'rating': rating, 'comment': comment ?? ''}),
          "Couldn't submit your review");

  /// `canAddReview` / `hasUserReviewed` for the current user
  Future<Map<String, dynamic>> checkReviewEligibility(String astrologerId) =>
      _send(() => _dio.get('/astrologers/reviews/check-eligibility', queryParameters: {'astrologer_id': astrologerId}), "Couldn't check review eligibility");

  Future<Map<String, dynamic>> updateReview({required String reviewId, required String userId, required int rating, String? comment}) =>
      _send(() => _dio.put('/astrologers/reviews', data: {'review_id': reviewId, 'user_id': userId, 'rating': rating, 'comment': comment ?? ''}),
          "Couldn't update your review");

  Future<Map<String, dynamic>> deleteReview({required String reviewId, required String userId}) =>
      _send(() => _dio.delete('/astrologers/reviews', queryParameters: {'review_id': reviewId, 'user_id': userId}), "Couldn't delete your review");
}
