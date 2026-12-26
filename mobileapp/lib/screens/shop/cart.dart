import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/cart.dart';
import '../../services/cart/cart_service.dart';
import '../../services/service_locator.dart';
import 'products_list.dart';
import 'checkout.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  late final CartService _cartService;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _cartService = getIt<CartService>();
    _cartService.addListener(_onCartChanged);
  }

  @override
  void dispose() {
    _cartService.removeListener(_onCartChanged);
    super.dispose();
  }

  void _onCartChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _updateQuantity(String productId, int quantity) async {
    setState(() {
      _isUpdating = true;
    });

    final ok = await _cartService.updateQuantity(productId, quantity);
    if (!mounted) return;
    setState(() => _isUpdating = false);
    if (!ok) showAmToast(context, _cartService.error ?? 'Could not update quantity. Please try again.', tone: AmTone.danger);
  }

  Future<bool> _confirm(String title, String body, String action) =>
      amConfirm(context, title: title, message: body, confirm: action, destructive: true, icon: Icons.delete_outline);

  Future<void> _removeFromCart(String productId) async {
    final result = await _confirm('Remove item?', 'This item will be removed from your cart.', 'Remove');

    if (result) {
      setState(() {
        _isUpdating = true;
      });

      final ok = await _cartService.removeFromCart(productId);
      if (!mounted) return;
      setState(() => _isUpdating = false);
      if (!ok) showAmToast(context, _cartService.error ?? 'Could not remove item. Please try again.', tone: AmTone.danger);
    }
  }

  Future<void> _clearCart() async {
    final result = await _confirm('Clear cart?', 'All items will be removed from your cart.', 'Clear all');

    if (result) {
      setState(() {
        _isUpdating = true;
      });

      final ok = await _cartService.clearCart();
      if (!mounted) return;
      setState(() => _isUpdating = false);
      if (!ok) showAmToast(context, _cartService.error ?? 'Could not clear cart. Please try again.', tone: AmTone.danger);
    }
  }

  void _proceedToCheckout() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const CheckoutScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: Text('Cart (${_cartService.totalItems})', style: const TextStyle(color: B.ink, fontSize: 17, fontWeight: FontWeight.w600)),
        centerTitle: true,
        backgroundColor: B.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.chevron_left, color: B.ink, size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_cartService.isNotEmpty)
            IconButton(icon: const Icon(Icons.delete_sweep_outlined, color: B.ink), onPressed: _clearCart, tooltip: 'Clear cart'),
        ],
      ),
      body: _cartService.isEmpty
          ? _buildEmptyCartState()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                for (final item in _cartService.items) ...[_buildCartItemCard(item), const SizedBox(height: 10)],
                const SizedBox(height: 4),
                _buildSummaryTicket(),
              ],
            ),
      bottomNavigationBar: _cartService.isEmpty
          ? null
          : AmDock(children: [
              AmButton('Checkout · ${_cartService.getCartSummary()['formatted_total']}', loading: _isUpdating, onPressed: _proceedToCheckout),
            ]),
    );
  }

  Widget _buildEmptyCartState() => Center(
        child: AmEmpty(
          icon: Icons.shopping_cart_outlined,
          title: 'Your cart is empty',
          text: 'Add some products to get started',
          action: AmButton(
            'Continue shopping',
            expand: false,
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ProductsListScreen())),
          ),
        ),
      );

  Widget _buildCartItemCard(CartItem item) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: B.card(B.rCard),
      child: Row(children: [
        Container(
          width: 64,
          height: 64,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const RadialGradient(center: Alignment(0, -0.2), radius: 0.8, colors: [B.yellow100, B.yellow50]),
          ),
          child: cartItemImage(item, iconSize: 26),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.productName, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: B.ink)),
            const SizedBox(height: 2),
            Text(item.formattedTotalPrice, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: B.red)),
            if (item.quantity > 1) Text('${item.formattedUnitPrice} each', style: const TextStyle(fontSize: 11.5, color: B.mute)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          _buildQuantityControls(item),
          const SizedBox(height: 4),
          InkWell(
            onTap: _isUpdating ? null : () => _removeFromCart(item.productId),
            borderRadius: BorderRadius.circular(8),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text('Remove', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: B.red)),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _buildQuantityControls(CartItem item) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _buildQuantityButton(
          icon: Icons.remove,
          onPressed: item.quantity > 1 ? () => _updateQuantity(item.productId, item.quantity - 1) : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text('${item.quantity}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: B.ink)),
        ),
        _buildQuantityButton(icon: Icons.add, onPressed: () => _updateQuantity(item.productId, item.quantity + 1)),
      ]),
    );
  }

  Widget _buildQuantityButton({required IconData icon, required VoidCallback? onPressed}) {
    final on = onPressed != null && !_isUpdating;
    return Material(
      color: B.surface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: _isUpdating ? null : onPressed,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(width: 26, height: 26, child: Icon(icon, size: 15, color: on ? B.ink : B.faint)),
      ),
    );
  }

  Widget _buildSummaryTicket() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: B.card(B.rCard),
        child: Column(children: [
          ...cartSummaryRows(_cartService.getCartSummary(), firstLine: false),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Paying from your wallet? No GST is added: it was paid when you recharged.', style: TextStyle(fontSize: 11.5, color: B.mute)),
          ),
        ]),
      );
}

/// A cart line's product photo, or the bag placeholder when it has none or fails (cart and checkout).
Widget cartItemImage(CartItem item, {BoxFit fit = BoxFit.contain, double iconSize = 20}) {
  final placeholder = Center(child: Icon(Icons.shopping_bag_outlined, size: iconSize, color: B.warnInk));
  final url = item.productImage;
  if (url == null || url.isEmpty) return placeholder;
  return netImage(
    url,
    fit: fit,
    errorBuilder: (context, error, stackTrace) => placeholder,
  );
}

/// Items / Delivery / GST / Total rows of a [CartService.getCartSummary] (cart and checkout).
List<Widget> cartSummaryRows(Map<String, dynamic> summary, {bool firstLine = true}) {
  Widget row(String label, String value, {bool isTotal = false, bool line = true}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: line ? const BoxDecoration(border: Border(top: BorderSide(color: B.line))) : null,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: TextStyle(fontSize: 13, color: isTotal ? B.ink : B.mute, fontWeight: isTotal ? FontWeight.w700 : FontWeight.w400)),
          Text(value, style: TextStyle(fontSize: 13, color: B.ink, fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500)),
        ]),
      );
  return [
    row('Items', summary['formatted_subtotal'], line: firstLine),
    row('Delivery', summary['formatted_shipping']),
    summary['wallet'] == true
        ? row('GST', 'Paid at wallet recharge')
        : row('GST (${(summary['gst_rate'] as double).toStringAsFixed(0)}%)', summary['formatted_tax']),
    row('Total', summary['formatted_total'], isTotal: true),
  ];
}
