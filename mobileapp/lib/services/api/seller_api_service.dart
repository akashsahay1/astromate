import 'package:dio/dio.dart';
import '../service_locator.dart';

/// An /api/seller error: [code] is the API's `error` (SELLER_NOT_APPROVED, ORDER_CHANGED, VALIDATION_ERROR, …).
class SellerApiError implements Exception {
  final String code, message;
  const SellerApiError(this.code, this.message);
  bool get notApproved => code == 'SELLER_NOT_APPROVED';
  @override
  String toString() => message;
}

/// Merch seller app API (/api/seller/*). Products, orders and uploads only work for approved sellers;
/// before that every call fails with [SellerApiError.notApproved]. JSON is passed around as plain maps.
class SellerApi {
  SellerApi._();
  static Dio get _dio => getIt<Dio>();

  static Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      final d = e.response?.data;
      if (d is Map && d['message'] is String) throw SellerApiError('${d['error'] ?? 'ERROR'}', d['message'] as String);
      throw SellerApiError(
          'NETWORK',
          e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout
              ? 'No internet connection. Please try again.'
              : 'Something went wrong. Please try again.');
    } on SellerApiError {
      rethrow;
    } catch (_) {
      // e.g. an unexpected response shape: callers only handle SellerApiError
      throw const SellerApiError('ERROR', 'Something went wrong. Please try again.');
    }
  }

  static Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  static List<Map<String, dynamic>> _list(dynamic v) => [for (final j in (v as List? ?? [])) _map(j)];

  static Future<Map<String, dynamic>> summary() => _run(() async => _map((await _dio.get('/seller/summary')).data['data']));

  // ponytail: first 100 only; add paging when a seller lists more
  static Future<List<Map<String, dynamic>>> products() =>
      _run(() async => _list((await _dio.get('/seller/products', queryParameters: {'limit': 100})).data['data']?['products']));

  /// Returns the server message (says when the product went back to review).
  static Future<String> saveProduct(String? productId, Map<String, dynamic> body) => _run(() async {
        final r = productId == null ? await _dio.post('/seller/products', data: body) : await _dio.put('/seller/products/$productId', data: body);
        return '${r.data['message'] ?? 'Saved'}';
      });

  static Future<void> deleteProduct(String productId) => _run(() => _dio.delete('/seller/products/$productId'));

  /// Uploads one product image; returns (media_id, url).
  static Future<(String, String)> upload(String path) => _run(() async {
        final r = await _dio.post('/seller/upload', data: FormData.fromMap({'file': await MultipartFile.fromFile(path)}));
        final d = _map(r.data['data']);
        return ('${d['media_id']}', '${d['url']}');
      });

  /// The shop's admin-managed categories (same list the customer shop filters by).
  static Future<List<String>> categories() => _run(() async {
        final r = await _dio.get('/products', queryParameters: {'limit': 1});
        return [for (final c in (r.data['categories'] as List? ?? [])) '$c'];
      });

  /// fulfilment: pending | packed | shipped | delivered
  // ponytail: newest 50 only; add paging when a seller has more open orders
  static Future<List<Map<String, dynamic>>> orders(String fulfilment) => _run(() async =>
      _list((await _dio.get('/seller/orders', queryParameters: {'fulfilment': fulfilment, 'limit': 50})).data['data']?['orders']));

  static Future<Map<String, dynamic>> order(String id) => _run(() async => _map((await _dio.get('/seller/orders/$id')).data['data']?['order']));

  /// Marks [productIds] (default: all the seller's items) packed / shipped / delivered; returns the updated order.
  static Future<Map<String, dynamic>> fulfil(String id, String status, {String? tracking, String? courier, List<String>? productIds}) =>
      _run(() async => _map((await _dio.patch('/seller/orders/$id', data: {
            'status': status,
            'tracking_number': ?tracking,
            'courier': ?courier,
            'product_ids': ?productIds,
          }))
              .data['data']?['order']));
}
