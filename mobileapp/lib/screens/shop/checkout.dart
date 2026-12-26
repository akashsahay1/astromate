import 'package:material_ui/material_ui.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/cart.dart';
import 'cart.dart' show cartItemImage, cartSummaryRows;
import '../../models/order.dart';
import '../../models/address.dart';
import '../../services/cart/cart_service.dart';
import '../../services/service_locator.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/orders_api_service.dart';
import '../../services/api/user_api_service.dart';
import '../../services/wallet/wallet_service.dart';
import '../../services/payment/razorpay_service.dart';
import '../../config/payment_config.dart';
import '../../models/user.dart' as app_user;
import '../../common/utils/validation_patterns.dart';
import 'order_success.dart';
import '../../common/utils/format.dart' show rupees;

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late final CartService _cartService;
  late final AuthService _authService;
  late final OrdersApiService _ordersApiService;
  late final WalletService _walletService;
  late final RazorpayService _razorpayService;

  final _formKey = GlobalKey<FormState>();
  bool _isProcessing = false;
  bool _razorpayOpen = false; // keeps Place order busy until the Razorpay sheet reports back
  app_user.User? _currentUser;
  PaymentMethod _selectedPaymentMethod = PaymentMethod.wallet;

  // Form controllers
  final _nameController = TextEditingController();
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
    _loadUserData();
    _walletService.loadWalletBalance(); // the screen listens to _walletService
  }

  void _loadUserData() {
    final u = _currentUser = _authService.currentUser;
    if (u == null) return;
    _nameController.text = u.name;
    _phoneController.text = u.phone ?? '';
    _addressController.text = u.address ?? '';
    _cityController.text = u.city ?? '';
    _stateController.text = u.state ?? '';
    _pincodeController.text = u.zip ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _pincodeController.dispose();
    super.dispose();
  }

  // Wallet pays the price before GST (GST was paid at recharge); UPI/card pays price + GST
  double get _total => _cartService.getCartSummary(wallet: _method == PaymentMethod.wallet)['total'] as double;
  bool get _walletEnough => _walletService.currentBalance >= (_cartService.getCartSummary(wallet: true)['total'] as double);
  // Wallet is the default, but not when it cannot cover the order
  PaymentMethod get _method => _selectedPaymentMethod == PaymentMethod.wallet && !_walletEnough ? PaymentMethod.razorpay : _selectedPaymentMethod;

  Future<void> _placeOrder() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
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

      if (_method == PaymentMethod.wallet) {
        await _processWalletPayment(shippingAddress);
      } else {
        await _processRazorpayPayment(shippingAddress);
      }
    } catch (e) {
      if (mounted) {
        showAmResult(context, success: false, title: 'Order not placed', message: _plainError(e), button: 'OK');
      }
    } finally {
      if (mounted && !_razorpayOpen) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  /// Only our own `Exception('…')` messages are meant for the user; anything else gets a plain sentence.
  static String _plainError(Object e) {
    final msg = e.toString();
    return e is Exception && msg.startsWith('Exception: ') ? msg.substring(11) : 'Something went wrong. Please try again.';
  }

  Future<void> _processWalletPayment(Address shippingAddress) async {
    showAmLoading(context, 'Placing your order…');
    Order? orderResult;
    Order? completeOrder;
    try {
      orderResult = await _createOrder(shippingAddress, PaymentMethod.wallet);
      // The list endpoint resolves product names and images for the success screen
      completeOrder = await _fetchCompleteOrderDetails(orderResult.id ?? '');
    } finally {
      // Closed once on success and on error (the error is shown by _placeOrder)
      if (mounted) hideAmLoading(context);
    }
    if (mounted) _navigateToOrderSuccess(completeOrder ?? orderResult);
  }

  Future<void> _processRazorpayPayment(Address shippingAddress) async {
    if (PaymentConfig.instance.razorpayKeyId?.isEmpty ?? true) {
      await PaymentConfig.instance.initialize();
    }

    // Step 1: the order is created first (awaiting payment); the server prices it
    final pendingOrder = await _createOrder(shippingAddress, PaymentMethod.razorpay);
    final orderId = pendingOrder.id;
    if (orderId == null) throw Exception('Could not place the order. Please try again.');
    final orderNumber = pendingOrder.orderNumber ?? '';

    try {
      if (_authService.authToken == null) throw Exception('Please sign in again.');

      // Step 2: Razorpay order for this order's own total
      final receipt = 'order_$orderNumber';
      final orderData = await getIt<UserApiService>().createRazorpayOrder(
        amount: pendingOrder.totalAmount,
        receipt: receipt.length > 40 ? receipt.substring(0, 40) : receipt,
        purpose: 'product_purchase',
        orderType: 'order',
        orderId: orderId, // server charges this order's own total and links it
      );
      final razorpayOrderId = orderData['id'] as String;
      final payableAmount = (orderData['amount'] as num) / 100; // server-computed, in paise

      _razorpayService.initializeRazorpay(
        onPaymentSuccess: (PaymentSuccessResponse response) async {
          // Verify even if this screen was closed meanwhile; only the UI below needs it mounted
          final loading = mounted;
          if (loading) showAmLoading(context, 'Confirming payment…');
          final verified = await _verifyPayment(response);
          final completeOrder = await _fetchCompleteOrderDetails(orderId);
          await _cartService.clearCart();
          _razorpayOpen = false;
          if (!mounted) return;
          if (loading) hideAmLoading(context);
          setState(() => _isProcessing = false);
          if (!verified) {
            showAmToast(
              context,
              'Payment received for order #$orderNumber. If anything looks wrong, contact support with this number.',
              tone: AmTone.warn,
              duration: const Duration(seconds: 10),
            );
          }
          _navigateToOrderSuccess(completeOrder ?? pendingOrder, confirmed: verified);
        },
        onPaymentError: (PaymentFailureResponse response) {
          _ordersApiService.markPaymentFailed(orderId);
          _razorpayOpen = false;
          if (!mounted) return;
          setState(() => _isProcessing = false);
          final cancelled = response.code == Razorpay.PAYMENT_CANCELLED;
          showAmResult(
            context,
            success: false,
            title: cancelled ? 'Payment cancelled' : 'Payment failed',
            message: cancelled ? 'No money was taken. Your cart is still here.' : 'The payment did not go through. No money was taken.',
            button: 'Try again',
            onButton: () {
              if (mounted && !_isProcessing) _placeOrder();
            },
            secondary: 'Close',
          );
        },
        onExternalWallet: (ExternalWalletResponse response) {},
      );

      // Prices may have changed since the item was added to the cart; the server's amount wins
      if ((payableAmount - _total).abs() >= 0.01 && mounted) {
        showAmToast(context, 'Prices have changed. You will pay ${rupees(payableAmount)}.', tone: AmTone.warn);
      }

      _razorpayService.openCheckout(_razorpayService.createPaymentOptions(
        amount: payableAmount,
        orderId: razorpayOrderId,
        userEmail: _currentUser?.email ?? '',
        userContact: _phoneController.text.trim(),
        customerName: _nameController.text.trim(),
        description: 'Order #$orderNumber - ${_cartService.items.length} items',
      ));
      _razorpayOpen = true;
    } catch (e) {
      _ordersApiService.markPaymentFailed(orderId);
      if (e is Exception && e.toString().startsWith('Exception: Please sign in')) rethrow;
      throw Exception('Could not start the payment. Please try again.');
    }
  }

  Future<bool> _verifyPayment(PaymentSuccessResponse response) async {
    try {
      await getIt<UserApiService>().verifyRazorpayPayment(orderId: response.orderId ?? '', paymentId: response.paymentId ?? '', signature: response.signature ?? '');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Order> _createOrder(Address shippingAddress, PaymentMethod paymentMethod) async {
    final result = await _ordersApiService.createOrder(
      items: [for (final item in _cartService.items) {'product_id': item.productId, 'quantity': item.quantity}],
      shippingAddress: shippingAddress,
      paymentMethod: paymentMethod.name,
    );

    if (result['success'] != true) {
      final String errorMessage = result['error'] ?? 'Could not place the order';
      if (errorMessage.contains('Product') && errorMessage.contains('not found')) {
        // Drop the product that is no longer sold so the next try can go through
        final invalidProductId = ValidationPatterns.extractProductId(errorMessage);
        if (invalidProductId != null) await _cartService.removeFromCart(invalidProductId);
        throw Exception('Some items in your cart are no longer available. Please review your cart and try again.');
      }
      throw Exception(errorMessage);
    }

    // Wallet orders are paid on creation; Razorpay orders clear the cart after payment succeeds
    if (paymentMethod == PaymentMethod.wallet) {
      await _cartService.clearCart();
      await _walletService.loadWalletBalance();
    }
    return result['order'] as Order;
  }

  /// The new order as the list endpoint returns it (product names and images resolved), or null.
  Future<Order?> _fetchCompleteOrderDetails(String orderId) async {
    final result = await _ordersApiService.getOrders();
    if (result['success'] != true) return null;
    // null if not found: the caller falls back to the order it already has
    return (result['orders'] as List<Order>).where((order) => order.id == orderId).firstOrNull;
  }

  Future<void> _showInsufficientBalanceDialog(double requiredAmount) async {
    final shortfall = requiredAmount - _walletService.currentBalance;
    final addMoney = await showAmDialog(
      context,
      icon: Icons.account_balance_wallet_outlined,
      tone: AmTone.warn,
      title: 'Not enough balance',
      message: 'This order costs ${rupees(requiredAmount)}. Your balance is ${rupees(_walletService.currentBalance)}. Add ${rupees(shortfall)} to continue.',
      primary: 'Add money',
      secondary: 'Cancel',
    );
    // Top up and come back to this checkout; the balance updates through the listener
    if (addMoney == true && mounted) {
      await Navigator.of(context).pushNamed('/wallet');
      _walletService.loadWalletBalance();
    }
  }

  void _navigateToOrderSuccess(Order order, {bool confirmed = true}) {
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (context) => OrderSuccessScreen(order: order, confirmed: confirmed)));
  }

  static const _over = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute);

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _walletService, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final summary = _cartService.getCartSummary(wallet: _method == PaymentMethod.wallet);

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
    return AmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._cartService.items.map(_buildOrderItem),
          ...cartSummaryRows(summary),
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
            child: cartItemImage(item),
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

  Widget _buildDeliveryAddressSection() {
    return AmCard(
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
            controller: _phoneController,
            label: 'Phone number',
            keyboardType: TextInputType.phone,
            validator: (value) {
              if (value?.isEmpty ?? true) return 'Please enter your phone number';
              if (value!.replaceAll(ValidationPatterns.nonDigitsPattern, '').length < 10) return 'Please enter a valid phone number';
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
              if (value!.length != 6 || !ValidationPatterns.isDigitsOnly(value)) return 'PIN code has 6 digits';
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
    final isSelected = _method == method;
    final hasEnoughBalance = method != PaymentMethod.wallet || _walletEnough;
    final subtitle = method == PaymentMethod.wallet ? 'Balance ${rupees(_walletService.currentBalance)}${hasEnoughBalance ? '' : ' · not enough'}' : 'Razorpay';

    return Semantics(
      selected: isSelected,
      button: true,
      child: InkWell(
        onTap: hasEnoughBalance ? () => setState(() => _selectedPaymentMethod = method) : () => _showInsufficientBalanceDialog(_total),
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
}
