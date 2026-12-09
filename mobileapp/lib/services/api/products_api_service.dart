import 'package:dio/dio.dart';
import '../../models/product.dart';
import 'endpoints.dart';
import 'shop_api_error.dart';

class ProductsApiService {
  final Dio _dio;

  ProductsApiService(this._dio);

  // Get all products with filtering
  Future<Map<String, dynamic>> getProducts({
    String? category,
    String? search,
    String sortBy = 'created_at',
    String sortOrder = 'desc',
    int limit = 20,
    int page = 1,
  }) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.products,
        queryParameters: {
          'sortBy': sortBy,
          'sortOrder': sortOrder,
          'limit': limit,
          'page': page,
          'category': ?category,
          'search': ?search,
        },
      );

      if (response.statusCode == 200 && response.data['success']) {
        return {
          'success': true,
          'products': Product.listFromJson(response.data['products']),
        };
      }
      return {'success': false, 'error': response.data['message'] ?? 'Could not load products'};
    } catch (e) {
      return {'success': false, 'error': shopApiError(e)};
    }
  }

  // Get single product details
  Future<Map<String, dynamic>> getProduct(String productId) async {
    try {
      final response = await _dio.get(ApiEndpoints.productById(productId));

      if (response.statusCode == 200 && response.data['success']) {
        return {'success': true, 'product': Product.fromJson(response.data['product'])};
      }
      return {'success': false, 'error': response.data['message'] ?? 'Product not found'};
    } catch (e) {
      return {'success': false, 'error': shopApiError(e)};
    }
  }
}
