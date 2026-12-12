import 'package:dio/dio.dart';
import '../../models/order.dart';
import '../../models/address.dart';
import 'endpoints.dart';
import 'shop_api_error.dart';

/// /api/orders. The server takes the customer from the auth token, so no user id is sent.
class OrdersApiService {
  final Dio _dio;

  OrdersApiService(this._dio);

  // Get user's orders
  Future<Map<String, dynamic>> getOrders({String? status, int limit = 20, int page = 1}) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.orders,
        queryParameters: {'status': ?status, 'limit': limit, 'page': page},
      );

      if (response.statusCode == 200 && response.data['success']) {
        final List<dynamic> ordersJson = response.data['orders'] ?? [];
        return {
          'success': true,
          'orders': ordersJson.map((json) => Order.fromJson(json)).toList(),
          'pagination': response.data['pagination'],
        };
      }
      return {'success': false, 'error': response.data['message'] ?? 'Could not load your orders', 'orders': <Order>[]};
    } catch (e) {
      return {'success': false, 'error': shopApiError(e), 'orders': <Order>[]};
    }
  }

  /// One of the customer's own orders, or null if it can't be loaded.
  Future<Order?> getOrder(String id) async {
    try {
      final r = await _dio.get('${ApiEndpoints.orders}/$id');
      return r.data['success'] == true ? Order.fromJson(Map<String, dynamic>.from(r.data['order'] as Map)) : null;
    } catch (_) {
      return null;
    }
  }

  /// [items] are `{product_id, quantity}`; the server prices them itself.
  Future<Map<String, dynamic>> createOrder({
    required List<Map<String, dynamic>> items,
    required Address shippingAddress,
    required String paymentMethod,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.orders,
        data: {
          'items': items,
          'shipping_address': shippingAddress.toJson(),
          'payment_method': paymentMethod,
        },
      );

      if (response.statusCode == 201 && response.data['success'] && response.data['order'] != null) {
        return {'success': true, 'order': Order.fromJson(response.data['order'])};
      }
      return {'success': false, 'error': response.data['message'] ?? 'Could not place the order'};
    } catch (e) {
      return {'success': false, 'error': shopApiError(e)};
    }
  }

  /// Marks an unpaid Razorpay checkout as failed (the server ignores this once the order is paid).
  Future<void> markPaymentFailed(String orderId) async {
    try {
      await _dio.put(ApiEndpoints.orderById(orderId), data: {'status': 'payment_failed'});
    } catch (_) {
      // best effort: the server also expires stale unpaid orders
    }
  }

  // Cancel order. On success `refunded_to_wallet` is the amount put back in the wallet (wallet-paid orders).
  Future<Map<String, dynamic>> cancelOrder({required String orderId, String? reason}) async {
    try {
      final response = await _dio.put(
        ApiEndpoints.orderById(orderId),
        data: {'status': 'cancelled', 'cancellation_reason': ?reason},
      );

      if (response.statusCode == 200 && response.data['success']) {
        return {'success': true, 'refunded_to_wallet': response.data['refunded_to_wallet']};
      }
      return {'success': false, 'error': response.data['message'] ?? 'Could not cancel the order'};
    } catch (e) {
      return {'success': false, 'error': shopApiError(e)};
    }
  }
}
