import 'package:material_ui/material_ui.dart';
import 'package:dio/dio.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../config/payment_config.dart';
import '../../models/user.dart';
import '../api/user_api_service.dart';
import '../auth/auth_service.dart';
import '../service_locator.dart';

class RazorpayService {
  static RazorpayService? _instance;
  static RazorpayService get instance => _instance ??= RazorpayService._();
  
  RazorpayService._();

  Razorpay? _razorpay;
  
  /// Initialize Razorpay service
  void initialize() => _razorpay ??= Razorpay();

  /// Initialize Razorpay for checkout with callbacks
  void initializeRazorpay({
    required Function(PaymentSuccessResponse) onPaymentSuccess,
    required Function(PaymentFailureResponse) onPaymentError,
    required Function(ExternalWalletResponse) onExternalWallet,
  }) {
    if (_razorpay == null) {
      initialize();
    }

    _razorpay!.clear(); // drop handlers from earlier checkouts so callbacks fire once
    _razorpay!.on(Razorpay.EVENT_PAYMENT_SUCCESS, onPaymentSuccess);
    _razorpay!.on(Razorpay.EVENT_PAYMENT_ERROR, onPaymentError);
    _razorpay!.on(Razorpay.EVENT_EXTERNAL_WALLET, onExternalWallet);
  }

  /// Create payment options for checkout
  Map<String, dynamic> createPaymentOptions({
    required double amount,
    required String orderId,
    required String userEmail,
    required String userContact,
    String? customerName,
    String? description,
  }) {
    return PaymentConfig.instance.getRazorpayOptions(
      amount: amount,
      orderId: orderId,
      customerName: customerName ?? 'Customer',
      customerEmail: userEmail,
      customerPhone: userContact,
      description: description,
    );
  }

  /// Open Razorpay checkout
  void openCheckout(Map<String, dynamic> options) {
    if (_razorpay == null) {
      throw Exception('Razorpay not initialized');
    }
    _razorpay!.open(options);
  }

  /// Tell the server the user abandoned this checkout (best effort; the server also expires stale orders).
  Future<void> cancelOrder(String orderId) async {
    try {
      await getIt<Dio>().post('/payments/razorpay/cancel', data: {'order_id': orderId});
    } catch (e) {
      debugPrint('Could not mark order $orderId cancelled: $e');
    }
  }

  /// Process wallet recharge payment. Every outcome (including failing to start) arrives via onSuccess/onError.
  Future<void> processWalletRecharge({
    required double amount,
    required User user,
    required Function(PaymentSuccessResponse response) onSuccess,
    required Function(PaymentFailureResponse response) onError,
  }) async {
    try {
      final razorpay = _razorpay;
      if (razorpay == null) throw Exception('Razorpay not initialized');
      if (getIt<AuthService>().authToken == null) throw Exception('Authentication token not available');

      // Receipt must stay under 40 characters (Razorpay limit)
      final shortUserId = user.id.length > 8 ? user.id.substring(user.id.length - 8) : user.id;
      final receipt = 'w_${shortUserId}_${DateTime.now().millisecondsSinceEpoch}';
      final orderData = await getIt<UserApiService>().createRazorpayOrder(
        amount: amount,
        receipt: receipt.length > 40 ? receipt.substring(0, 40) : receipt,
      );
      final orderId = orderData['id'] as String;

      final options = PaymentConfig.instance.getRazorpayOptions(
        amount: (orderData['amount'] as num) / 100, // the server's total in paise: wallet amount + GST
        orderId: orderId,
        customerName: user.name,
        customerEmail: user.email ?? '',
        customerPhone: user.phone ?? '',
      );

      // Clear first so earlier checkouts don't fire again
      razorpay.clear();
      razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) => onSuccess(r));
      razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
        // Checkout closed by the user: mark the order cancelled now so it doesn't sit as "Pending"
        if (r.code == Razorpay.PAYMENT_CANCELLED) cancelOrder(orderId);
        onError(r);
      });
      razorpay.open(options);
    } catch (e) {
      debugPrint('Razorpay start failed: $e');
      // Callers close their loading dialog from the callbacks; the UI shows fixed copy, never this text
      onError(PaymentFailureResponse(0, 'Could not start payment', null));
    }
  }

  /// Clean up resources
  void dispose() {
    _razorpay?.clear();
    _razorpay = null;
  }
}
