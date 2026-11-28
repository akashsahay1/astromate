import 'package:material_ui/material_ui.dart';
import '../design/brand.dart';
import '../../models/product.dart';
import '../../services/cart/cart_service.dart';
import '../../services/service_locator.dart';

class ProductCard extends StatefulWidget {
  final Product product;
  final VoidCallback? onTap;
  final bool isGridView;
  final bool isHorizontalScroll;

  const ProductCard({super.key, required this.product, this.onTap, this.isGridView = true, this.isHorizontalScroll = false});

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  late final CartService _cartService;
  bool _showQuantityControls = false;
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

  Future<void> _addToCart() async {
    // Prevent adding more than 99 items or multiple rapid taps
    if (_cartQuantity >= 99 || _isUpdating) return;

    // Show quantity controls immediately when Add to Cart is tapped
    if (_cartQuantity == 0 && !_showQuantityControls) {
      setState(() {
        _showQuantityControls = true;
      });
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      await _cartService.addToCart(widget.product, 1);
    } catch (e) {
      // If API fails and item wasn't in cart, hide quantity controls
      if (_cartQuantity == 0 && mounted) {
        setState(() {
          _showQuantityControls = false;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  Future<void> _removeFromCart() async {
    try {
      await _cartService.decrementQuantity(widget.product.id);
      // Hide quantity controls when cart becomes empty - check after API call
      if (mounted && _cartService.getQuantity(widget.product.id) == 0) {
        setState(() {
          _showQuantityControls = false;
        });
      }
    } catch (e) {
      // Silent error handling - cart badge will reflect the actual state
      debugPrint('Error updating cart: $e');
    }
  }

  int get _cartQuantity => _cartService.getQuantity(widget.product.id);

  Widget _buildProductImage() {
    if (widget.product.fixedImageUrl?.isNotEmpty == true) {
      return Image.network(
        widget.product.fixedImageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          debugPrint('❌ Failed to load product image: $error');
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

    return _buildPlaceholderImage();
  }

  Widget _buildPlaceholderImage() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: B.yellow50,
      child: const Icon(Icons.shopping_bag_outlined, size: 32, color: B.warnInk),
    );
  }

  Widget _buildCartControls() {
    return SizedBox(
      height: 36, // Fixed height to prevent layout changes
      child: _cartQuantity > 0 || _showQuantityControls ? _buildQuantityControls() : _buildAddToCartButton(),
    );
  }

  Widget _qtyButton(IconData icon, VoidCallback? onTap, String label) => Semantics(
        button: true,
        label: label,
        child: Material(
          color: onTap == null ? B.fill : B.red50,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 36, height: 36, child: Icon(icon, size: 16, color: onTap == null ? B.faint : B.red)),
          ),
        ),
      );

  Widget _buildQuantityControls() {
    // Get the actual quantity to display (use 1 as minimum when showing controls)
    final displayQuantity = _cartQuantity > 0 ? _cartQuantity : 1;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _qtyButton(Icons.remove, _removeFromCart, 'Remove one'),
        Expanded(
          child: Center(
            child: Text(
              displayQuantity.toString(),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink),
            ),
          ),
        ),
        _qtyButton(Icons.add, _cartQuantity < 99 ? _addToCart : null, 'Add one'), // Cap at 99
      ],
    );
  }

  Widget _buildAddToCartButton() {
    final inStock = widget.product.isInStock;
    return SizedBox(
      width: double.infinity,
      height: 36,
      child: TextButton(
        onPressed: (inStock && !_isUpdating) ? _addToCart : null,
        style: TextButton.styleFrom(
          backgroundColor: B.red,
          foregroundColor: Colors.white,
          disabledBackgroundColor: B.fill,
          disabledForegroundColor: B.faint,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontFamily: B.font, fontSize: 13, fontWeight: FontWeight.w600),
        ),
        child: _isUpdating
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (inStock) ...[const Icon(Icons.add, size: 16), const SizedBox(width: 4)],
                Text(inStock ? 'Add' : 'Out of stock'),
              ]),
      ),
    );
  }

  static final _cardDecoration = BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1);

  @override
  Widget build(BuildContext context) {
    // ponytail: isHorizontalScroll has no callers; it uses the grid card too
    return widget.isGridView ? _buildGridCard() : _buildListCard();
  }

  Widget _buildGridCard() {
    final p = widget.product;
    return Container(
      decoration: _cardDecoration,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: GestureDetector(
              onTap: widget.onTap,
              child: SizedBox(width: double.infinity, child: _buildProductImage()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (p.category.isNotEmpty) Text(p.category, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: B.mute)),
                GestureDetector(
                  onTap: widget.onTap,
                  child: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: B.ink, height: 1.25)),
                ),
                const SizedBox(height: 6),
                Row(children: [
                  Text(p.formattedPrice, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: B.ink)),
                  const Spacer(),
                  if (!p.isInStock) const Text('Out of stock', style: TextStyle(fontSize: 11, color: B.red)),
                ]),
                const SizedBox(height: 8),
                _buildCartControls(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListCard() {
    final p = widget.product;
    return Container(
      decoration: _cardDecoration,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          GestureDetector(
            onTap: widget.onTap,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(width: 84, height: 84, child: _buildProductImage()),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (p.category.isNotEmpty) Text(p.category, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: B.mute)),
                GestureDetector(
                  onTap: widget.onTap,
                  child: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink, height: 1.25)),
                ),
                if (p.shortDescription.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(p.shortDescription, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: B.mute)),
                ],
                const SizedBox(height: 8),
                Row(children: [
                  Text(p.formattedPrice, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: B.ink)),
                  const Spacer(),
                  if (!p.isInStock) const Text('Out of stock', style: TextStyle(fontSize: 11, color: B.red)),
                  if (p.isInStock) SizedBox(width: 116, child: _buildCartControls()),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
