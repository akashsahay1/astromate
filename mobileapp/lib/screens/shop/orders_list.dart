import 'package:material_ui/material_ui.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../config/config.dart';
import '../../models/order.dart';
import '../../models/enums.dart' hide PaymentStatus;
import '../../services/service_locator.dart';
import '../../services/api/orders_api_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/local/local_storage_service.dart';
import 'order_details.dart';
import 'products_list.dart';

class OrdersListScreen extends StatefulWidget {
  const OrdersListScreen({super.key});

  @override
  State<OrdersListScreen> createState() => _OrdersListScreenState();
}

class _OrdersListScreenState extends State<OrdersListScreen> {
  late final OrdersApiService _ordersApiService;
  late final LocalStorageService _localStorage;
  late final AuthService _authService;
  final ScrollController _scrollController = ScrollController();

  List<Order> _allOrders = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _currentPage = 1;
  static const int _pageSize = 10;

  @override
  void initState() {
    super.initState();
    _ordersApiService = getIt<OrdersApiService>();
    _localStorage = getIt<LocalStorageService>();
    _authService = getIt<AuthService>();
    _scrollController.addListener(_onScroll);
    _loadOrders();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMoreOrders();
    }
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _currentPage = 1;
      _hasMore = true;
    });

    try {
      // Get custom user ID from local storage (not MongoDB ObjectId)
      final userId = _localStorage.getUserId() ?? (throw StateError('Please sign in again'));
      debugPrint('🔍 Loading orders for user_id: $userId (page: $_currentPage)');
      debugPrint('🌐 API call: ${Config.baseUrl}/api/orders?userId=$userId');

      // Fetch orders from API - use actual user role
      final userType = _authService.currentUser?.role.value ?? 'customer';
      final result = await _ordersApiService.getOrders(
        userId: userId,
        userType: userType,
        limit: _pageSize,
        page: _currentPage,
      );

      if (result['success']) {
        final List<Order> orders = result['orders'];
        _allOrders = orders;
        _hasMore = orders.length >= _pageSize;
        debugPrint('✅ API Success: Loaded ${orders.length} orders (hasMore: $_hasMore)');
      } else {
        _allOrders = [];
        _hasMore = false;
        debugPrint('❌ API Failed: ${result['error']}');
        if (mounted) {
          showAmToast(context, result['error'] ?? 'Could not load orders', tone: AmTone.danger);
        }
      }
    } catch (e) {
      debugPrint('❌ Exception loading orders: $e');
      _allOrders = [];
      _hasMore = false;
      if (mounted) showAmToast(context, 'Could not load orders', tone: AmTone.danger);
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMoreOrders() async {
    if (_isLoadingMore || !_hasMore) return;

    setState(() {
      _isLoadingMore = true;
    });

    try {
      final userId = _localStorage.getUserId() ?? (throw StateError('Please sign in again'));
      final userType = _authService.currentUser?.role.value ?? 'customer';
      final nextPage = _currentPage + 1;

      debugPrint('🔍 Loading more orders (page: $nextPage)');

      final result = await _ordersApiService.getOrders(
        userId: userId,
        userType: userType,
        limit: _pageSize,
        page: nextPage,
      );

      if (result['success']) {
        final List<Order> newOrders = result['orders'];
        if (newOrders.isNotEmpty) {
          _allOrders.addAll(newOrders);
          _currentPage = nextPage;
          _hasMore = newOrders.length >= _pageSize;
          debugPrint('✅ Loaded ${newOrders.length} more orders (total: ${_allOrders.length}, hasMore: $_hasMore)');
        } else {
          _hasMore = false;
          debugPrint('📭 No more orders to load');
        }
      }
    } catch (e) {
      debugPrint('❌ Error loading more orders: $e');
    } finally {
      setState(() {
        _isLoadingMore = false;
      });
    }
  }

  void _navigateToOrderDetails(Order order) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OrderDetailsScreen(order: order),
      ),
    );
  }

  Future<void> _cancelOrder(Order order) async {
    if (!order.canBeCancelled) {
      showAmToast(context, 'This order cannot be cancelled', tone: AmTone.danger);
      return;
    }

    final result = await showAmSheet<Map<String, dynamic>>(
      context,
      title: 'Cancel order #${order.orderNumber ?? ''}?',
      child: (_) => const _CancelOrderSheet(),
    );

    if (result != null && result['cancelled'] == true) {
      // Call API to cancel order
      try {
        final userId = _localStorage.getUserId() ?? (throw StateError('Please sign in again'));
        final cancelResult = await _ordersApiService.cancelOrder(
          orderId: order.id ?? '',
          userId: userId,
          reason: result['reason'] ?? 'Cancelled by customer',
        );
        
        if (!mounted) return;
        if (cancelResult['success']) {
          // Update local state
          setState(() {
            final index = _allOrders.indexWhere((o) => o.id == order.id);
            if (index >= 0) {
              _allOrders[index] = Order(
                id: order.id,
                orderNumber: order.orderNumber,
                userId: order.userId,
                items: order.items,
                subtotal: order.subtotal,
                shippingCost: order.shippingCost,
                taxAmount: order.taxAmount,
                totalAmount: order.totalAmount,
                status: OrderStatus.cancelled,
                paymentStatus: order.paymentStatus,
                paymentMethod: order.paymentMethod,
                paymentId: order.paymentId,
                razorpayOrderId: order.razorpayOrderId,
                shippingAddress: order.shippingAddress,
                billingAddress: order.billingAddress,
                orderDate: order.orderDate,
                expectedDeliveryDate: order.expectedDeliveryDate,
                deliveredDate: order.deliveredDate,
                trackingNumber: order.trackingNumber,
                notes: order.notes,
                createdAt: order.createdAt,
                updatedAt: DateTime.now(),
              );
            }
          });

          if (mounted) {
            showAmToast(context, 'Order cancelled successfully', tone: AmTone.success);
          }
        } else {
          throw Exception(cancelResult['error'] ?? 'Failed to cancel order');
        }
      } catch (e) {
        if (mounted) {
          showAmToast(context, 'Could not cancel this order. Please try again.', tone: AmTone.danger);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: const Text('My orders', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: B.ink)),
        centerTitle: true,
        backgroundColor: B.bg,
        surfaceTintColor: B.bg,
        foregroundColor: B.ink,
        elevation: 0,
        leading: IconButton(tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: B.ink),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : _allOrders.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  onRefresh: _loadOrders,
                  color: B.red,
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: _allOrders.length + (_hasMore ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _allOrders.length) {
                        // Loading indicator at the bottom
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: _isLoadingMore
                                ? const CircularProgressIndicator(color: B.red)
                                : const SizedBox.shrink(),
                          ),
                        );
                      }
                      return Padding(
                        padding: EdgeInsets.only(bottom: index < _allOrders.length - 1 ? 10 : 0),
                        child: _buildOrderCard(_allOrders[index]),
                      );
                    },
                  ),
                ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: AmEmpty(
        icon: Icons.shopping_bag_outlined,
        title: 'No orders yet',
        text: "You haven't placed any orders yet",
        action: AmButton('Start shopping', expand: false, onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (context) => const ProductsListScreen()));
        }),
      ),
    );
  }

  Widget _buildOrderCard(Order order) {
    final summary = order.items.length == 1
        ? order.items.first.productName
        : '${order.totalItems} item${order.totalItems > 1 ? 's' : ''}';
    return Material(
      color: B.surface,
      borderRadius: BorderRadius.circular(B.rCard),
      child: InkWell(
        borderRadius: BorderRadius.circular(B.rCard),
        onTap: () => _navigateToOrderDetails(order),
        child: Ink(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text(order.orderNumber ?? 'Order',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
                ),
                _buildStatusChip(order),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(
                  child: Text('$summary · ${order.formattedOrderDate}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: B.mute)),
                ),
                const SizedBox(width: 8),
                Text(order.formattedTotal, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: B.ink)),
              ]),
              if (order.canBeCancelled) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AmButton('Cancel order', kind: AmButtonKind.danger, small: true, expand: false, onPressed: () => _cancelOrder(order)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip(Order order) {
    final tone = switch (order.status) {
      OrderStatus.pending || OrderStatus.confirmed || OrderStatus.processing => AmTone.warn,
      OrderStatus.shipped || OrderStatus.outForDelivery => AmTone.dark,
      OrderStatus.delivered => AmTone.success,
      OrderStatus.cancelled || OrderStatus.refunded => AmTone.danger,
    };
    return AmBadge(order.statusDisplayName, tone: tone);
  }
}

class _CancelOrderSheet extends StatefulWidget {
  const _CancelOrderSheet();

  @override
  State<_CancelOrderSheet> createState() => _CancelOrderSheetState();
}

class _CancelOrderSheetState extends State<_CancelOrderSheet> {
  final TextEditingController _reasonController = TextEditingController();
  String _selectedReason = '';
  static const _other = 'Other';

  final List<String> _commonReasons = const [
    'Changed my mind',
    'Found a better price',
    'Ordered by mistake',
    'Product no longer needed',
    'Delivery taking too long',
    _other,
  ];

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  String get _reason => _selectedReason == _other ? _reasonController.text.trim() : _selectedReason;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Why are you cancelling?', style: TextStyle(color: B.mute, fontSize: 13.5)),
        const SizedBox(height: 10),
        AmChips(
          options: _commonReasons,
          selected: {if (_selectedReason.isNotEmpty) _selectedReason},
          onToggle: (r) => setState(() => _selectedReason = r),
        ),
        if (_selectedReason == _other) ...[
          const SizedBox(height: 14),
          AmField(
            label: 'Your reason',
            controller: _reasonController,
            hint: 'Tell us why',
            maxLines: 2,
            onChanged: (_) => setState(() {}),
          ),
        ],
        const SizedBox(height: 20),
        AmButton(
          'Yes, cancel order',
          kind: AmButtonKind.danger,
          onPressed: _reason.isEmpty
              ? null
              : () => Navigator.of(context).pop({
                    'cancelled': true,
                    'reason': _reason,
                  }),
        ),
        const SizedBox(height: 6),
        AmButton('Keep order', kind: AmButtonKind.text, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
