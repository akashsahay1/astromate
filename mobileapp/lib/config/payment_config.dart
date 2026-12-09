import 'package:flutter/foundation.dart';
import '../services/api/app_config_service.dart';

class PaymentConfig {
  static PaymentConfig? _instance;
  static PaymentConfig get instance => _instance ??= PaymentConfig._();

  PaymentConfig._();

  String? _razorpayKeyId;
  String? _environment;

  String? get razorpayKeyId => _razorpayKeyId;
  String? get environment => _environment;

  /// Initialize payment configuration from server
  /// This securely fetches only the public key from the backend
  Future<void> initialize() async {
    try {
      await _loadFromServer();
    } catch (e) {
      debugPrint('Failed to load payment config from server: $e');

      // Development fallback - check if we should use test keys
      if (kDebugMode) {
        debugPrint('⚠️  Attempting to use development fallback...');
        try {
          await _loadDevelopmentFallback();
          debugPrint('✅ Using development fallback configuration');
          return;
        } catch (fallbackError) {
          debugPrint('❌ Development fallback also failed: $fallbackError');
        }
      }

      // If both server and fallback fail, rethrow the original error
      throw Exception('Payment service unavailable. Please ensure the /app-config endpoint exists on your backend or configure development keys.');
    }
  }

  /// Development fallback configuration
  /// WARNING: Only use this for local development testing
  Future<void> _loadDevelopmentFallback() async {
    debugPrint('🔧 Loading development fallback configuration...');

    // Check if we have environment variables or local config
    // You should replace these with your actual Razorpay test keys
    // DO NOT commit real keys to version control!
    _razorpayKeyId = const String.fromEnvironment('RAZORPAY_KEY_ID', defaultValue: '');
    _environment = 'test';

    if (_razorpayKeyId?.isEmpty ?? true) {
      throw Exception(
        'No development Razorpay keys configured. '
        'Please either:\n'
        '1. Create /app-config endpoint on your backend\n'
        '2. Set RAZORPAY_KEY_ID environment variable\n'
        '3. Or modify _loadDevelopmentFallback() with test keys',
      );
    }

    debugPrint('✅ Development config loaded');
    debugPrint('   Environment: $_environment');
    debugPrint('   Using test keys for development');
  }

  /// Load payment config from server API
  /// This is the secure approach - credentials stay on server
  Future<void> _loadFromServer() async {
    final config = await AppConfigService.instance.getConfig();
    if (config == null) throw Exception('User not authenticated. Please login first.');
    _razorpayKeyId = config['razorpay']?['keyId'];
    _environment = config['razorpay']?['environment'] ?? 'test';
    if (_razorpayKeyId?.isEmpty ?? true) throw Exception('Razorpay Key ID not found in server configuration');
    debugPrint('✅ Payment config loaded from server ($_environment)');
  }

  /// Get Razorpay options for payment
  Map<String, dynamic> getRazorpayOptions({
    required double amount,
    required String orderId,
    required String customerName,
    required String customerEmail,
    required String customerPhone,
    String? description,
  }) {
    if (_razorpayKeyId?.isEmpty ?? true) {
      throw Exception('Razorpay not configured. Call initialize() first.');
    }

    return {
      'key': _razorpayKeyId,
      'amount': (amount * 100).toInt(), // Amount in paise
      'name': 'Astromate',
      'order_id': orderId,
      'description': description ?? 'Payment',
      'timeout': 300, // 5 minutes
      'prefill': {
        'contact': customerPhone,
        'email': customerEmail,
        'name': customerName,
      },
      'theme': {
        'color': '#DB0007', // brand red (was blue)
      },
      'method': {'netbanking': true, 'card': true, 'wallet': true, 'upi': true},
    };
  }

  /// Clear credentials from memory (call on logout)
  void clearCredentials() {
    _razorpayKeyId = null;
    _environment = null;
  }
}
