import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/product.dart';
import '../../services/service_locator.dart';
import '../../services/cart/cart_service.dart';
import 'cart.dart';

class ProductDetailsScreen extends StatefulWidget {
  final Product product;

  const ProductDetailsScreen({
    super.key,
    required this.product,
  });

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  late final CartService _cartService;
  int _quantity = 1;
  bool _isAddingToCart = false;

  @override
  void initState() {
    super.initState();
    _cartService = getIt<CartService>();
  }

  // How many more fit: stock minus what is already in the cart (the server refuses more)
  int get _room => widget.product.stockQuantity - _cartService.getQuantity(widget.product.id);

  /// Add to cart, then show a toast or (Buy now: there is no standalone checkout route) open the cart.
  Future<void> _add({bool openCart = false}) async {
    if (_isAddingToCart || !widget.product.isInStock) return;
    setState(() => _isAddingToCart = true);
    final ok = await _cartService.addToCart(widget.product, _quantity);
    if (!mounted) return;
    setState(() => _isAddingToCart = false);
    if (!ok) {
      showAmToast(context, _cartService.error ?? 'Could not add to cart. Please try again.', tone: AmTone.danger);
    } else if (openCart) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen()));
    } else {
      showAmToast(context, '${widget.product.name} added to cart', tone: AmTone.success, actionLabel: 'View cart',
          onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        backgroundColor: B.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Padding(padding: const EdgeInsets.all(8), child: _roundIcon(Icons.chevron_left, 'Back', () => Navigator.pop(context))),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _roundIcon(Icons.shopping_cart_outlined, 'Cart', () => Navigator.push(context, MaterialPageRoute(builder: (context) => const CartScreen())), size: 20),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            height: 260,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(B.rCard),
              gradient: const RadialGradient(center: Alignment(0, -0.2), radius: 0.8, colors: [B.yellow100, B.yellow50]),
            ),
            child: _buildProductImage(),
          ),
          const SizedBox(height: 14),
          Text(p.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: B.ink)),
          const SizedBox(height: 6),
          Row(children: [
            Text(p.formattedPrice, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.red)),
            const SizedBox(width: 8),
            AmBadge(p.stockText, tone: p.isInStock ? AmTone.success : AmTone.danger),
            if (p.category.trim().isNotEmpty) ...[const SizedBox(width: 6), AmBadge(p.category)],
          ]),
          if (p.isInStock) ...[
            const SizedBox(height: 12),
            AmNote('${p.stockQuantity} items available', icon: Icons.local_shipping_outlined, tone: AmTone.neutral),
          ],
          if (p.description.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text('Description', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
            const SizedBox(height: 6),
            Text(p.description, style: const TextStyle(fontSize: 13.5, color: B.ink2, height: 1.5)),
          ],
          const SizedBox(height: 18),
          _buildProductDetails(),
        ],
      ),
      bottomNavigationBar: !p.isInStock
          ? null
          : AmDock(white: true, children: [
              Row(children: [
                _qtyStepper(),
                const SizedBox(width: 10),
                Expanded(
                  child: AmButton('Add to cart', loading: _isAddingToCart, onPressed: _isAddingToCart ? null : _add, icon: const Icon(Icons.shopping_cart_outlined)),
                ),
              ]),
              const SizedBox(height: 8),
              AmButton('Buy now', kind: AmButtonKind.outline, small: true, onPressed: _isAddingToCart ? null : () => _add(openCart: true)),
            ]),
    );
  }

  Widget _roundIcon(IconData icon, String label, VoidCallback onTap, {double size = 24}) => Material(
        color: B.surface,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 38, height: 38, child: Icon(icon, size: size, color: B.ink, semanticLabel: label)),
        ),
      );

  Widget _qtyStepper() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(color: B.fill, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _buildQuantityButton(icon: Icons.remove, onPressed: _quantity > 1 ? () => setState(() => _quantity--) : null),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('$_quantity', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
          _buildQuantityButton(
            icon: Icons.add,
            onPressed: _quantity < _room ? () => setState(() => _quantity++) : null,
          ),
        ]),
      );

  Widget _buildProductImage() {
    if (widget.product.fixedImageUrl?.isNotEmpty == true) {
      return Image.network(
        widget.product.fixedImageUrl!,
        fit: BoxFit.contain,
        width: double.infinity,
        errorBuilder: (context, error, stackTrace) => _buildPlaceholderImage(),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: CircularProgressIndicator(
              color: B.red,
              value: loadingProgress.expectedTotalBytes != null
                  ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!
                  : null,
            ),
          );
        },
      );
    }
    return _buildPlaceholderImage();
  }

  Widget _buildPlaceholderImage() => const Center(child: Icon(Icons.shopping_bag_outlined, size: 64, color: B.warnInk));

  Widget _buildQuantityButton({required IconData icon, required VoidCallback? onPressed}) => Material(
        color: B.surface,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onPressed,
          child: SizedBox(width: 30, height: 30, child: Icon(icon, size: 16, color: onPressed != null ? B.ink : B.faint)),
        ),
      );

  Widget _buildProductDetails() => AmGroup(header: 'Product details', children: [
        AmRow(title: 'Category', value: widget.product.category, trailing: const SizedBox.shrink()),
        AmRow(title: 'Added', value: _formatDate(widget.product.createdAt), trailing: const SizedBox.shrink()),
        AmRow(title: 'Updated', value: _formatDate(widget.product.updatedAt), trailing: const SizedBox.shrink()),
      ]);

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}
