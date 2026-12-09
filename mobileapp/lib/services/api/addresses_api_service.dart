import 'package:dio/dio.dart';
import '../../models/address.dart';
import 'endpoints.dart';
import 'shop_api_error.dart';

class AddressesApiService {
  final Dio _dio;

  AddressesApiService(this._dio);

  /// The signed-in user's saved addresses (the server takes the user from the token).
  Future<Map<String, dynamic>> getAddresses() async {
    try {
      final response = await _dio.get(ApiEndpoints.addresses);
      final addresses = [for (final j in (response.data['addresses'] as List? ?? [])) Address.fromJson(j)];
      return {'success': true, 'addresses': addresses};
    } catch (e) {
      return {'success': false, 'error': shopApiError(e), 'addresses': <Address>[]};
    }
  }
}
