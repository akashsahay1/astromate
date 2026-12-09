import 'package:material_ui/material_ui.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../models/order.dart';
import '../../services/service_locator.dart';
import '../../services/api/orders_api_service.dart';
import 'order_details.dart';
import 'products_list.dart';

class OrdersListScreen extends StatefulWidget {
  const OrdersListScreen({super.key});

  @override
  State<OrdersListScreen> createState() => _OrdersListScreenState();
}

class _OrdersListScreenState extends State<OrdersListScreen> {
  late final OrdersApiService _ordersApiService;
  final ScrollController _scrollController = ScrollController();

  List<Order> _allOrders = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _loadFailed = false;
  int _currentPage = 1;
  static const int _pageSize = 10;

  @override
  void initState() {
    super.initState();
    _ordersApiService = getIt<OrdersApiService>();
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

  /// [spinner] false on pull-to-refresh, which shows its own indicator.
  Future<void> _loadOrders({bool spinner = true}) async {
    if (spinner) setState(() => _isLoading = true);
    final result = await _ordersApiService.getOrders(limit: _pageSize, page: 1);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _loadFailed = result['success'] != true;
      _allOrders = result['orders'] as List<Order>;
      _currentPage = 1;
      _hasMore = _allOrders.length >= _pageSize;
    });
    if (_loadFailed) showAmToast(context, result['error'] ?? 'Could not load orders', tone: AmTone.danger);
  }

  Future<void> _loadMoreOrders() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() => _isLoadingMore = true);
    final result = await _ordersApiService.getOrders(limit: _pageSize, page: _currentPage + 1);
    if (!mounted) return;
    setState(() {
      _isLoadingMore = false;
      final List<Order> newOrders = result['orders'];
      _allOrders.addAll(newOrders);
      if (newOrders.isNotEmpty) _currentPage++;
      // stop on failure too, or every scroll event would fire another request
      _hasMore = result['success'] == true && newOrders.length >= _pageSize;
    });
  }

  Future<void> _navigateToOrderDetails(Order order) async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (context) => OrderDetailsScreen(order: order)));
    if (changed == true && mounted) _loadOrders(); // cancelled there
  }

  Future<void> _cancelOrder(Order order) async {
    if (await cancelOrderFlow(context, order) && mounted) _loadOrders();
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
          icon: const Icon(Icons.chevron_left, size: 28, color: B.ink),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : RefreshIndicator(
                  onRefresh: () => _loadOrders(spinner: false),
                  color: B.red,
                  child: _allOrders.isEmpty
                      // scrollable so pull-to-refresh also works here (the retry after a failed load)
                      ? ListView(children: [const SizedBox(height: 120), _buildEmptyState()])
                      : ListView.builder(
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
    if (_loadFailed) {
      return Center(
        child: AmEmpty(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load your orders',
          text: 'Check your connection and try again',
          action: AmButton('Try again', expand: false, onPressed: _loadOrders),
        ),
      );
    }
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
