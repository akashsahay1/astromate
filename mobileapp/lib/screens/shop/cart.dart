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
    // Listen to cart changes
    _cartService.addListener(_onCartChanged);
    
    // Debug existing cart items
    debugPrint('🛒 Current cart items:');
    for (final item in _cartService.items) {
      debugPrint('🛒 Item: ${item.productName}, image: ${item.productImage}');
      if (item.productImage == null || item.productImage!.isEmpty) {
        debugPrint('🛒 ⚠️ Cart item ${item.productName} has no image URL!');
      }
    }
    
    // Show option to clear cart if items have missing images
    _checkForMissingImages();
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

    try {
      await _cartService.updateQuantity(productId, quantity);
    } catch (e) {
      if (mounted) {
        showAmToast(context, 'Could not update quantity. Please try again.', tone: AmTone.danger);
      }
    } finally {
      setState(() {
        _isUpdating = false;
      });
    }
  }

  Future<bool> _confirm(String title, String body, String action) =>
      amConfirm(context, title: title, message: body, confirm: action, destructive: true, icon: Icons.delete_outline);

  Future<void> _removeFromCart(String productId) async {
    final result = await _confirm('Remove item?', 'This item will be removed from your cart.', 'Remove');

    if (result) {
      setState(() {
        _isUpdating = true;
      });

      try {
        await _cartService.removeFromCart(productId);
      } catch (e) {
        if (mounted) {
          showAmToast(context, 'Could not remove item. Please try again.', tone: AmTone.danger);
        }
      } finally {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  Future<void> _clearCart() async {
    final result = await _confirm('Clear cart?', 'All items will be removed from your cart.', 'Clear all');

    if (result) {
      setState(() {
        _isUpdating = true;
      });

      try {
        await _cartService.clearCart();
      } catch (e) {
        if (mounted) {
          showAmToast(context, 'Could not clear cart. Please try again.', tone: AmTone.danger);
        }
      } finally {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  void _proceedToCheckout() {
    final validation = _cartService.validateCart();
    
    if (!validation['is_valid']) {
      showAmToast(context, 'Cart validation failed: ${validation['errors'].join(', ')}', tone: AmTone.danger);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CheckoutScreen(cart: _cartService.cart),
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
      decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
      child: Row(children: [
        Container(
          width: 64,
          height: 64,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const RadialGradient(center: Alignment(0, -0.2), radius: 0.8, colors: [Color(0xFFFFF3D1), B.yellow50]),
          ),
          child: _buildProductImage(item),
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

  Widget _buildProductImage(CartItem item) {
    debugPrint('🖼️ Cart image URL: ${item.productImage}');
    
    // If cart item doesn't have an image, show placeholder
    if (item.productImage == null || item.productImage!.isEmpty) {
      debugPrint('🖼️ No image URL for cart item ${item.productName}, showing placeholder');
      return _buildPlaceholderImage();
    }
    
    return Image.network(
      item.productImage!,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        debugPrint('❌ Failed to load cart image: $error for URL: ${item.productImage}');
        return _buildPlaceholderImage();
      },
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return Center(
          child: CircularProgressIndicator(
            value: loadingProgress.expectedTotalBytes != null 
                ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes! 
                : null,
            strokeWidth: 2,
            color: B.red,
          ),
        );
      },
    );
  }

  Widget _buildPlaceholderImage() {
    return const Center(child: Icon(Icons.shopping_bag_outlined, size: 26, color: B.warnInk));
  }

  void _checkForMissingImages() {
    // No longer needed - CartService now automatically enriches items with missing images
    // This method can be removed in future cleanup
    debugPrint('🛒 Cart items will be automatically enriched with missing data by CartService');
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

  Widget _buildSummaryTicket() {
    final summary = _cartService.getCartSummary();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
      child: Column(children: [
        _buildSummaryRow('Items', summary['formatted_subtotal']),
        _buildSummaryRow('Delivery', summary['formatted_shipping']),
        _buildSummaryRow('GST (${summary['gst_rate']?.toStringAsFixed(0) ?? '18'}%)', summary['formatted_tax']),
        _buildSummaryRow('Total', summary['formatted_total'], isTotal: true),
      ]),
    );
  }

  Widget _buildSummaryRow(String label, String value, {bool isTotal = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: label == 'Items' ? null : const BoxDecoration(border: Border(top: BorderSide(color: B.line))),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: TextStyle(fontSize: 13, color: isTotal ? B.ink : B.mute, fontWeight: isTotal ? FontWeight.w700 : FontWeight.w400)),
        Text(value, style: TextStyle(fontSize: 13, color: B.ink, fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500)),
      ]),
    );
  }
}
