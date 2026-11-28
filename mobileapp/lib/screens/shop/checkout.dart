import 'package:material_ui/material_ui.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/cart.dart';
import '../../models/order.dart';
import '../../models/address.dart';
import '../../services/cart/cart_service.dart';
import '../../services/service_locator.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/orders_api_service.dart';
import '../../services/api/user_api_service.dart';
import '../../services/wallet/wallet_service.dart';
import '../../services/payment/razorpay_service.dart';
import '../../services/email/email_service.dart';
import '../../config/payment_config.dart';
import '../../models/user.dart' as app_user;
import '../../common/utils/validation_patterns.dart';
import 'order_success.dart';

class CheckoutScreen extends StatefulWidget {
  final Cart cart;

  const CheckoutScreen({super.key, required this.cart});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late final CartService _cartService;
  late final AuthService _authService;
  late final OrdersApiService _ordersApiService;
  late final WalletService _walletService;
  late final RazorpayService _razorpayService;
  late final EmailService _emailService;

  final _formKey = GlobalKey<FormState>();
  bool _isProcessing = false;
  app_user.User? _currentUser;
  PaymentMethod _selectedPaymentMethod = PaymentMethod.wallet;

  // Form controllers
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();
  final _pincodeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cartService = getIt<CartService>();
    _authService = getIt<AuthService>();
    _ordersApiService = getIt<OrdersApiService>();
    _walletService = WalletService.instance;
    _razorpayService = getIt<RazorpayService>();
    _emailService = EmailService.instance;
    _loadUserData();
    _loadWalletBalance();
  }

  Future<void> _loadWalletBalance() async {
    await _walletService.loadWalletBalance();
  }

  void _loadUserData() {
    _currentUser = _authService.currentUser;
    if (_currentUser != null) {
      _nameController.text = _currentUser!.name;
      if (_currentUser!.email != null) {
        _emailController.text = _currentUser!.email!;
      }
      if (_currentUser!.phone != null) {
        _phoneController.text = _currentUser!.phone!;
      }
      // Pre-fill address fields if available
      if (_currentUser!.address != null) {
        _addressController.text = _currentUser!.address!;
      }
      if (_currentUser!.city != null) {
        _cityController.text = _currentUser!.city!;
      }
      if (_currentUser!.state != null) {
        _stateController.text = _currentUser!.state!;
      }
      if (_currentUser!.zip != null) {
        _pincodeController.text = _currentUser!.zip!;
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _pincodeController.dispose();
    super.dispose();
  }

  Future<void> _placeOrder() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      final summary = _cartService.getCartSummary();
      final totalAmount = summary['total'] as double;

      // Create shipping address
      final shippingAddress = Address(
        fullName: _nameController.text.trim(),
        phoneNumber: _phoneController.text.trim(),
        addressLine1: _addressController.text.trim(),
        addressLine2: '',
        city: _cityController.text.trim(),
        state: _stateController.text.trim(),
        pincode: _pincodeController.text.trim(),
        country: 'India',
        isDefault: false,
        addressType: 'home',
      );

      // Process payment based on selected method
      if (_selectedPaymentMethod == PaymentMethod.wallet) {
        await _processWalletPayment(totalAmount, shippingAddress);
      } else if (_selectedPaymentMethod == PaymentMethod.razorpay) {
        await _processRazorpayPayment(totalAmount, shippingAddress);
      }
    } catch (e) {
      if (mounted) {
        showAmResult(context, success: false, title: 'Order not placed', message: _plainError(e), button: 'OK');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  /// "Exception: Payment setup failed: Exception: X" -> "X"
  static String _plainError(Object e) {
    final msg = e.toString().replaceAll('Exception: ', '').replaceAll('Payment setup failed: ', '').trim();
    return msg.isEmpty ? 'Something went wrong. Please try again.' : msg;
  }

  Future<void> _processWalletPayment(double totalAmount, Address shippingAddress) async {
    // Check wallet balance
    if (_walletService.currentBalance < totalAmount) {
      _showInsufficientBalanceDialog(totalAmount);
      return;
    }

    showAmLoading(context, 'Placing your order…');
    Order? orderResult;
    Order? completeOrder;
    try {
      // Create order
      orderResult = await _createOrder(shippingAddress, PaymentMethod.wallet);
      if (orderResult != null) {
        // Fetch the complete order with resolved product details for success screen
        completeOrder = await _fetchCompleteOrderDetails(orderResult.id ?? '');
      }
    } finally {
      // Closed once on success and on error (the error is shown by _placeOrder)
      if (mounted) hideAmLoading(context);
    }
    // Payment successful, navigate to success screen
    if (orderResult != null && mounted) _navigateToOrderSuccess(completeOrder ?? orderResult);
  }

  Future<void> _processRazorpayPayment(double totalAmount, Address shippingAddress) async {
    Order? pendingOrder;
    try {
      // Ensure PaymentConfig is initialized
      if (PaymentConfig.instance.razorpayKeyId?.isEmpty ?? true) {
        debugPrint('⚠️ PaymentConfig not initialized, initializing now...');
        await PaymentConfig.instance.initialize();
      }

      // Step 1: Create order in database with 'pending' status FIRST
      debugPrint('📝 Creating pending order in database before payment...');
      pendingOrder = await _createOrder(shippingAddress, PaymentMethod.razorpay, paymentDetails: {'status': 'pending_payment', 'amount': totalAmount});

      if (pendingOrder == null) {
        throw Exception('Failed to create order. Please try again.');
      }

      // Always use orderNumber for user-facing displays, use id only for API calls
      final orderNumber = pendingOrder.orderNumber ?? 'PENDING';
      final orderId = pendingOrder.id ?? pendingOrder.orderNumber ?? 'unknown'; // For API calls
      debugPrint('✅ Pending order created with number: $orderNumber (ID: $orderId)');

      // Step 2: Create Razorpay payment order
      debugPrint('🔄 Creating Razorpay payment order for ₹$totalAmount');

      final authService = getIt<AuthService>();
      final userApiService = getIt<UserApiService>();
      final token = authService.authToken;

      if (token == null) {
        throw Exception('Authentication required');
      }

      // Use order number in receipt for tracking
      final receipt = 'order_$orderNumber'.length > 40 ? 'order_$orderNumber'.substring(0, 40) : 'order_$orderNumber';

      final orderData = await userApiService.createRazorpayOrder(
        token,
        amount: totalAmount,
        receipt: receipt,
        purpose: 'product_purchase',
        orderType: 'order',
        orderId: orderId, // server charges this order's own total and links it
      );

      final razorpayOrderId = orderData['id'] as String;
      final payableAmount = (orderData['amount'] as num) / 100; // server-computed, in paise
      debugPrint('✅ Razorpay order created: $razorpayOrderId');

      // Store the pending order ID and number for use in callbacks
      final capturedOrderId = orderId; // For API calls
      final capturedOrderNumber = orderNumber; // For user display
      final capturedOrder = pendingOrder;

      // Initialize Razorpay with callbacks
      _razorpayService.initializeRazorpay(
        onPaymentSuccess: (PaymentSuccessResponse response) async {
          debugPrint('🎉 Payment successful: ${response.paymentId}');
          if (!mounted) return;
          showAmLoading(context, 'Confirming payment…');
          var loadingOpen = true;
          void closeLoading() {
            if (loadingOpen && mounted) hideAmLoading(context);
            loadingOpen = false;
          }

          try {
            // Step 3: Verify payment with backend
            final updateResult = await _verifyPayment(response);

            if (updateResult) {
              debugPrint('✅ Order payment status updated successfully');

              // Fetch the complete order with resolved product details
              final completeOrder = await _fetchCompleteOrderDetails(capturedOrder.id ?? '');

              // Send order confirmation email after successful payment (use complete order data)
              if (_currentUser?.email?.isNotEmpty == true) {
                _sendOrderConfirmationEmail(completeOrder ?? capturedOrder);
              }

              // Clear cart after successful payment
              await _cartService.clearCart();
              closeLoading();
              if (mounted) _navigateToOrderSuccess(completeOrder ?? capturedOrder);
            } else {
              // Payment succeeded but order update failed - needs manual intervention
              debugPrint('⚠️ Payment succeeded but order update failed');

              // Fetch the complete order with resolved product details for success screen
              final completeOrder = await _fetchCompleteOrderDetails(capturedOrder.id ?? '');

              // Still send email since payment was successful (use complete order data)
              if (_currentUser?.email?.isNotEmpty == true) {
                _sendOrderConfirmationEmail(completeOrder ?? capturedOrder);
              }

              // Still clear cart and navigate to success as payment was successful
              await _cartService.clearCart();
              closeLoading();
              if (mounted) {
                showAmToast(
                  context,
                  'Payment received for order #$capturedOrderNumber. If anything looks wrong, contact support with this number.',
                  tone: AmTone.warn,
                  duration: const Duration(seconds: 10),
                );
                _navigateToOrderSuccess(completeOrder ?? capturedOrder);
              }
            }
          } finally {
            closeLoading();
          }
        },
        onPaymentError: (PaymentFailureResponse response) {
          debugPrint('❌ Payment failed: ${response.message}');
          // Update order status to payment_failed
          _updateOrderStatusForFailure(capturedOrderId, response.message ?? 'Unknown error');

          if (mounted) {
            final cancelled = (response.message ?? '').toLowerCase().contains('cancel');
            showAmResult(
              context,
              success: false,
              title: cancelled ? 'Payment cancelled' : 'Payment failed',
              message: cancelled ? 'No money was taken. Your cart is still here.' : (response.message?.isNotEmpty == true ? response.message! : 'Something went wrong. Please try again.'),
              button: 'Try again',
              onButton: () {
                if (mounted && !_isProcessing) _placeOrder();
              },
              secondary: 'Close',
            );
          }
        },
        onExternalWallet: (ExternalWalletResponse response) {
          debugPrint('📱 External wallet: ${response.walletName}');
        },
      );

      // Create payment options with real Razorpay order ID
      final options = _razorpayService.createPaymentOptions(
        amount: payableAmount,
        orderId: razorpayOrderId, // Use real Razorpay order ID
        userEmail: _currentUser?.email ?? '',
        userContact: _currentUser?.phone ?? '',
        customerName: _currentUser?.name ?? 'Customer',
        description: 'Order #$orderNumber - ${widget.cart.items.length} items',
      );

      // Open checkout
      debugPrint('🚀 Opening Razorpay checkout with order: $razorpayOrderId');
      _razorpayService.openCheckout(options);
    } catch (e) {
      debugPrint('❌ Razorpay payment setup failed: $e');

      // If order was created but payment setup failed, update its status
      if (pendingOrder != null) {
        final failedOrderId = pendingOrder.id ?? ''; // Use internal ID for API call
        if (failedOrderId.isNotEmpty) {
          _updateOrderStatusForFailure(failedOrderId, e.toString());
        }
      }

      throw Exception('Payment setup failed: $e');
    }
  }

  Future<bool> _verifyPayment(PaymentSuccessResponse response) async {
    try {
      await getIt<UserApiService>().verifyRazorpayPayment(orderId: response.orderId ?? '', paymentId: response.paymentId ?? '', signature: response.signature ?? '');
      return true;
    } catch (e) {
      debugPrint('❌ Payment verification error: $e');
      return false;
    }
  }

  Future<void> _updateOrderStatusForFailure(String orderId, String error) async {
    try {
      await _ordersApiService.updateOrderStatus(orderId: orderId, status: 'payment_failed');
    } catch (e) {
      debugPrint('❌ Failed to update order status for failure: $e');
    }
  }

  Future<Order?> _createOrder(Address shippingAddress, PaymentMethod paymentMethod, {Map<String, dynamic>? paymentDetails}) async {
    try {
      // Prepare order items
      final orderItems = widget.cart.items.map((item) => item.toJson()).toList();

      // Create order via API - use custom user_id, not MongoDB ObjectId
      final userId = _currentUser!.id; // Use the id field which contains custom user_id
      debugPrint('🛒 Creating order for user_id: $userId');
      final result = await _ordersApiService.createOrder(userId: userId, items: orderItems, shippingAddress: shippingAddress, paymentMethod: paymentMethod.name, paymentDetails: paymentDetails);

      if (result['success']) {
        final order = result['order'] as Order;

        // For wallet payments, get complete order details and send email immediately since payment is instant
        if (paymentMethod.name == 'wallet' && _currentUser?.email?.isNotEmpty == true) {
          // Fetch complete order with resolved product details for email
          final completeOrder = await _fetchCompleteOrderDetails(order.id ?? '');
          _sendOrderConfirmationEmail(completeOrder ?? order);
        }
        // For Razorpay payments, don't send email here - send it after payment success
        // Wallet orders are paid on creation; Razorpay orders clear the cart after payment succeeds
        if (paymentMethod == PaymentMethod.wallet) {
          await _cartService.clearCart();
          await _walletService.refreshBalance();
        }
        return order;
      } else {
        // Check if it's a product not found error
        final errorMessage = result['error'] ?? 'Failed to create order';
        if (errorMessage.contains('Product') && errorMessage.contains('not found')) {
          // Remove invalid products from cart and show a more user-friendly error
          debugPrint('⚠️ Some products in cart are no longer available');

          // Extract product ID from error message if possible
          final invalidProductId = ValidationPatterns.extractProductId(errorMessage);
          if (invalidProductId != null) {
            debugPrint('🗑️ Removing invalid product: $invalidProductId');
            await _cartService.removeFromCart(invalidProductId);
          }

          throw Exception('Some items in your cart are no longer available. Please review your cart and try again.');
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      debugPrint('❌ Error creating order: $e');
      rethrow;
    }
  }

  Future<Order?> _fetchCompleteOrderDetails(String orderId) async {
    try {
      debugPrint('🔍 Fetching complete order details for order ID: $orderId');
      final userId = _currentUser!.id;
      final result = await _ordersApiService.getOrders(userId: userId);

      if (result['success'] && result['orders'] is List<Order>) {
        final orders = result['orders'] as List<Order>;
        // Find the order by ID
        final completeOrder = orders.firstWhere(
          (order) => order.id == orderId || order.orderNumber == orderId,
          orElse: () => orders.first, // Fallback to most recent order
        );
        debugPrint('✅ Complete order details fetched with ${completeOrder.items.length} items');
        return completeOrder;
      } else {
        debugPrint('❌ Failed to fetch complete order details');
        return null;
      }
    } catch (e) {
      debugPrint('❌ Error fetching complete order details: $e');
      return null;
    }
  }

  void _sendOrderConfirmationEmail(Order order) async {
    try {
      final token = _authService.authToken;
      if (token != null && _currentUser != null) {
        debugPrint('📧 Sending order confirmation email...');
        final result = await _emailService.sendOrderConfirmationEmail(order: order, user: _currentUser!, authToken: token);

        if (result.isSuccess) {
          debugPrint('✅ Order confirmation email sent successfully');
        } else {
          debugPrint('❌ Failed to send order confirmation email: ${result.message}');
        }
      }
    } catch (e) {
      debugPrint('❌ Error sending order confirmation email: $e');
    }
  }

  Future<void> _showInsufficientBalanceDialog(double requiredAmount) async {
    final shortfall = requiredAmount - _walletService.currentBalance;
    final addMoney = await showAmDialog(
      context,
      icon: Icons.account_balance_wallet_outlined,
      tone: AmTone.warn,
      title: 'Not enough balance',
      message: 'This order costs ₹${requiredAmount.toStringAsFixed(2)}. Your balance is ₹${_walletService.currentBalance.toStringAsFixed(2)}. Add ₹${shortfall.toStringAsFixed(2)} to continue.',
      primary: 'Add money',
      secondary: 'Cancel',
    );
    // Navigate to wallet screen to add money
    if (addMoney == true && mounted) Navigator.of(context).pushReplacementNamed('/wallet');
  }

  void _navigateToOrderSuccess(Order order) {
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (context) => OrderSuccessScreen(order: order)));
  }

  static const _over = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute);

  Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(14)}) => Container(
    padding: padding,
    decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final summary = _cartService.getCartSummary();

    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: const Text(
          'Checkout',
          style: TextStyle(color: B.ink, fontSize: 17, fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        backgroundColor: B.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.chevron_left, color: B.ink, size: 28),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('DELIVER TO', style: _over),
              const SizedBox(height: 8),
              _buildDeliveryAddressSection(),
              const SizedBox(height: 18),
              const Text('PAY WITH', style: _over),
              const SizedBox(height: 8),
              _buildPaymentMethodSection(),
              const SizedBox(height: 18),
              const Text('ORDER SUMMARY', style: _over),
              const SizedBox(height: 8),
              _buildOrderSummary(summary),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildPlaceOrderButton(summary),
    );
  }

  Widget _buildOrderSummary(Map<String, dynamic> summary) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...widget.cart.items.map((item) => _buildOrderItem(item)),
          _buildSummaryRow('Items', summary['formatted_subtotal']),
          _buildSummaryRow('Delivery', summary['formatted_shipping']),
          _buildSummaryRow('GST (${summary['gst_rate']?.toStringAsFixed(0) ?? '18'}%)', summary['formatted_tax']),
          _buildSummaryRow('Total', summary['formatted_total'], isTotal: true),
        ],
      ),
    );
  }

  Widget _buildOrderItem(CartItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: B.yellow50, borderRadius: BorderRadius.circular(12)),
            child: _buildProductImage(item),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: B.ink),
                ),
                Text('${item.quantity} × ${item.formattedUnitPrice}', style: const TextStyle(fontSize: 12, color: B.mute)),
              ],
            ),
          ),
          Text(
            item.formattedTotalPrice,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: B.ink),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {bool isTotal = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: B.line)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 13, color: isTotal ? B.ink : B.mute, fontWeight: isTotal ? FontWeight.w700 : FontWeight.w400),
          ),
          Text(
            value,
            style: TextStyle(fontSize: 13, color: B.ink, fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryAddressSection() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTextField(
            controller: _nameController,
            label: 'Full name',
            validator: (value) {
              if (value?.isEmpty ?? true) return 'Please enter your full name';
              return null;
            },
          ),
          const SizedBox(height: 12),
          _buildTextField(
            controller: _emailController,
            label: 'Email',
            keyboardType: TextInputType.emailAddress,
            validator: (value) {
              if (value?.isEmpty ?? true) return 'Please enter your email';
              if (!value!.contains('@')) return 'Please enter a valid email';
              return null;
            },
          ),
          const SizedBox(height: 12),
          _buildTextField(
            controller: _phoneController,
            label: 'Phone number',
            keyboardType: TextInputType.phone,
            validator: (value) {
              if (value?.isEmpty ?? true) return 'Please enter your phone number';
              if (value!.length < 10) return 'Please enter a valid phone number';
              return null;
            },
          ),
          const SizedBox(height: 12),
          _buildTextField(
            controller: _addressController,
            label: 'Address',
            maxLines: 2,
            validator: (value) {
              if (value?.isEmpty ?? true) return 'Please enter your address';
              return null;
            },
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildTextField(
                  controller: _cityController,
                  label: 'City',
                  validator: (value) {
                    if (value?.isEmpty ?? true) return 'Please enter city';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildTextField(
                  controller: _stateController,
                  label: 'State',
                  validator: (value) {
                    if (value?.isEmpty ?? true) return 'Please enter state';
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildTextField(
            controller: _pincodeController,
            label: 'PIN code',
            keyboardType: TextInputType.number,
            validator: (value) {
              if (value?.isEmpty ?? true) return 'Please enter pincode';
              if (value!.length != 6) return 'PIN code has 6 digits';
              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({required TextEditingController controller, required String label, TextInputType? keyboardType, int? maxLines, String? Function(String?)? validator}) {
    return AmField(label: label, controller: controller, keyboardType: keyboardType, maxLines: maxLines ?? 1, validator: validator);
  }

  Widget _buildPaymentMethodSection() {
    return AmGroup(
      children: [_buildPaymentOption(PaymentMethod.wallet, 'Wallet', Icons.account_balance_wallet_outlined), _buildPaymentOption(PaymentMethod.razorpay, 'UPI, card or net banking', Icons.payment)],
    );
  }

  Widget _buildPaymentOption(PaymentMethod method, String title, IconData icon) {
    final isSelected = _selectedPaymentMethod == method;
    final summary = _cartService.getCartSummary();
    final totalAmount = summary['total'] as double;
    final hasEnoughBalance = method == PaymentMethod.wallet ? _walletService.currentBalance >= totalAmount : true;
    final subtitle = method == PaymentMethod.wallet ? 'Balance ₹${_walletService.currentBalance.toStringAsFixed(0)}${hasEnoughBalance ? '' : ' · not enough'}' : 'Razorpay';

    return Semantics(
      selected: isSelected,
      button: true,
      child: InkWell(
        onTap: hasEnoughBalance
            ? () {
                setState(() {
                  _selectedPaymentMethod = method;
                });
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: isSelected ? B.red : B.faint, width: isSelected ? 6 : 1.5),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: hasEnoughBalance ? B.ink : B.faint),
                    ),
                    Text(subtitle, style: TextStyle(fontSize: 12, color: hasEnoughBalance ? B.mute : B.red)),
                  ],
                ),
              ),
              Icon(icon, size: 20, color: hasEnoughBalance ? B.ink2 : B.faint),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceOrderButton(Map<String, dynamic> summary) {
    return AmDock(
      white: true,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total', style: TextStyle(fontSize: 13, color: B.mute)),
              Text(
                '${summary['formatted_total']}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.ink),
              ),
            ],
          ),
        ),
        AmButton('Place order', loading: _isProcessing, onPressed: _placeOrder),
      ],
    );
  }

  Widget _buildProductImage(CartItem item) {
    debugPrint('🖼️ Checkout image URL: ${item.productImage}');

    // If cart item doesn't have an image, show placeholder
    if (item.productImage == null || item.productImage!.isEmpty) {
      debugPrint('🖼️ No image URL for checkout item ${item.productName}, showing placeholder');
      return _buildPlaceholderImage();
    }

    return Image.network(
      item.productImage!,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        debugPrint('❌ Failed to load checkout image: $error for URL: ${item.productImage}');
        return _buildPlaceholderImage();
      },
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return Center(
          child: CircularProgressIndicator(
            value: loadingProgress.expectedTotalBytes != null ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes! : null,
            strokeWidth: 2,
            color: B.red,
          ),
        );
      },
    );
  }

  Widget _buildPlaceholderImage() {
    return const Center(child: Icon(Icons.shopping_bag_outlined, size: 20, color: B.warnInk));
  }
}
