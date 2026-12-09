import 'package:dio/dio.dart';
import '../../models/cart.dart';
import 'endpoints.dart';
import 'shop_api_error.dart';

/// /api/cart. The server takes the user from the auth token, so no user id is sent.
class CartApiService {
  final Dio _dio;

  CartApiService(this._dio);

  // Get user's cart
  Future<Map<String, dynamic>> getCart() async {
    try {
      final response = await _dio.get(ApiEndpoints.cart);

      if (response.statusCode == 200 && response.data['success']) {
        // Server returns cart data under 'cart' key with 'items' sub-key
        final List<dynamic> cartItemsJson = response.data['cart']?['items'] ?? [];
        return {
          'success': true,
          'cart_items': cartItemsJson.map<CartItem>((itemData) => CartItem.fromApiJson(itemData as Map<String, dynamic>)).toList(),
        };
      }
      return {'success': false, 'error': response.data['message'] ?? 'Could not load your cart'};
    } catch (e) {
      return {'success': false, 'error': shopApiError(e)};
    }
  }

  // Add item to cart
  Future<Map<String, dynamic>> addToCart({required String productId, required int quantity}) =>
      _send(() => _dio.post(ApiEndpoints.cart, data: {'product_id': productId, 'quantity': quantity}), 'Could not add the item to your cart');

  // Update cart item quantity (the server keys cart rows by product_id)
  Future<Map<String, dynamic>> updateCartItem({required String productId, required int quantity}) =>
      _send(() => _dio.put(ApiEndpoints.cart, data: {'product_id': productId, 'quantity': quantity}), 'Could not update your cart');

  // Remove item from cart. The server reads productId; without it the DELETE empties the whole cart
  Future<Map<String, dynamic>> removeFromCart({required String productId}) =>
      _send(() => _dio.delete(ApiEndpoints.cart, queryParameters: {'productId': productId}), 'Could not remove the item');

  // Clear entire cart
  Future<Map<String, dynamic>> clearCart() =>
      _send(() => _dio.delete(ApiEndpoints.cart), 'Could not clear your cart');

  Future<Map<String, dynamic>> _send(Future<Response> Function() call, String fallback) async {
    try {
      final response = await call();
      if (response.data['success'] == true) return {'success': true};
      return {'success': false, 'error': response.data['message'] ?? fallback};
    } catch (e) {
      return {'success': false, 'error': shopApiError(e)};
    }
  }
}
