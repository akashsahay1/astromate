import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../models/cart.dart';
import '../../models/product.dart';
import '../local/local_storage_service.dart';
import '../api/cart_api_service.dart';
import '../api/products_api_service.dart';
import '../api/app_config_service.dart';
import '../auth/auth_service.dart';
import '../service_locator.dart';

/// The shopping cart. Signed in, every change goes to /api/cart first and only then to the local copy,
/// so a server refusal (out of stock, product removed) returns false with [error] set and nothing changes.
/// Signed out, the cart is local only.
class CartService extends ChangeNotifier {
  final LocalStorageService _localStorage;
  final CartApiService _cartApiService;
  final ProductsApiService _productsApiService;
  static const String _cartKey = 'shopping_cart';

  Cart _cart = Cart.empty();
  String? _error;
  double _gstRate = 18.0; // replaced by the admin-set rate (the one the server charges) in _loadGSTRate

  CartService(this._localStorage, this._cartApiService, this._productsApiService);

  // Initialize cart - call this after LocalStorageService is initialized
  Future<void> initialize() async {
    await _loadCart();
    await _loadGSTRate();
  }

  // Load GST rate from app configuration (same admin setting the server charges)
  Future<void> _loadGSTRate() async {
    _gstRate = await getIt<AppConfigService>().getGSTRate(); // falls back to 18 itself
  }

  // Getters
  Cart get cart => _cart;
  List<CartItem> get items => _cart.items;
  int get totalItems => _cart.totalItems;
  double get totalPrice => _cart.totalPrice;
  bool get isEmpty => _cart.isEmpty;
  bool get isNotEmpty => _cart.isNotEmpty;
  String? get error => _error;

  /// Logout: drop this user's cart (memory and the local copy) so the next user starts empty.
  Future<void> reset() async {
    _cart = Cart.empty();
    _error = null;
    await _localStorage.saveString(_cartKey, '');
    notifyListeners();
  }

  // Load cart from API or local storage
  Future<void> _loadCart() async {
    _error = null;
    if (_getUserId() != null) {
      final result = await _cartApiService.getCart();
      if (result['success'] == true) {
        _cart = Cart(items: await _withImages(result['cart_items'] as List<CartItem>));
        await _saveCartToLocal(); // Cache locally
      } else {
        await _loadCartFromLocal();
        _error = result['error'];
      }
    } else {
      await _loadCartFromLocal();
    }
    notifyListeners();
  }

  // Load cart from local storage (fallback)
  Future<void> _loadCartFromLocal() async {
    try {
      final cartJson = _localStorage.getString(_cartKey);
      if (cartJson != null && cartJson.isNotEmpty) {
        final List<dynamic> cartData = jsonDecode(cartJson);
        _cart = Cart.fromJson(cartData);
      } else {
        _cart = Cart.empty();
      }
    } catch (_) {
      _cart = Cart.empty();
    }
  }

  // Get current user ID from AuthService
  String? _getUserId() {
    try {
      return getIt<AuthService>().currentUser?.id;
    } catch (_) {
      return _localStorage.getString('user_id');
    }
  }

  // Save cart to local storage (for caching)
  Future<void> _saveCartToLocal() async {
    try {
      final cartJson = jsonEncode(_cart.toJson());
      await _localStorage.saveString(_cartKey, cartJson);
    } catch (_) {
      // the local copy is only a cache
    }
  }

  // Add product to cart
  Future<bool> addToCart(Product product, int quantity) async {
    if (quantity <= 0 || !product.isInStock) return false;
    _error = null;
    if (_getUserId() != null) {
      final result = await _cartApiService.addToCart(productId: product.id, quantity: quantity);
      if (result['success'] != true) {
        _error = result['error']?.toString() ?? 'Could not add the item to your cart';
        notifyListeners();
        return false;
      }
      await _loadCart(); // the server merged it with any existing line
      return true;
    }
    _cart.addItem(CartItem.fromProduct(product, quantity));
    await _saveCartToLocal();
    notifyListeners();
    return true;
  }

  // Remove item from cart
  Future<bool> removeFromCart(String productId) => _change(productId, 0);

  // Update item quantity (0 removes it)
  Future<bool> updateQuantity(String productId, int quantity) => quantity < 0 ? Future.value(false) : _change(productId, quantity);

  /// Change one item on the server first, then locally. On failure nothing changes and [error] says
  /// why (the old fallback changed only the local cart and reported success, so the server cart
  /// silently disagreed and items came back or vanished on the next load).
  Future<bool> _change(String productId, int quantity) async {
    _error = null;
    if (_getUserId() != null) {
      if (_cart.getItem(productId) == null) return false;
      final result = quantity == 0
          ? await _cartApiService.removeFromCart(productId: productId)
          : await _cartApiService.updateCartItem(productId: productId, quantity: quantity);
      if (result['success'] != true) {
        _error = result['error']?.toString() ?? 'Could not update your cart';
        notifyListeners();
        return false;
      }
    }
    quantity == 0 ? _cart.removeItem(productId) : _cart.updateQuantity(productId, quantity);
    await _saveCartToLocal();
    notifyListeners();
    return true;
  }

  Future<bool> decrementQuantity(String productId) => updateQuantity(productId, getQuantity(productId) - 1);

  // Clear entire cart
  Future<bool> clearCart() async {
    _error = null;
    if (_getUserId() != null) {
      final result = await _cartApiService.clearCart();
      if (result['success'] != true) {
        _error = result['error']?.toString() ?? 'Could not clear your cart';
        notifyListeners();
        return false;
      }
    }
    _cart.clear();
    await _saveCartToLocal();
    notifyListeners();
    return true;
  }

  // Get item quantity
  int getQuantity(String productId) => _cart.getItem(productId)?.quantity ?? 0;

  /// Totals for the cart and checkout screens. Same rule as the server (orders/route.ts): ₹50 shipping
  /// under ₹500; prices are before GST, so UPI/card adds GST on top and the wallet adds none (its GST was paid
  /// at recharge, admin/src/lib/gst.ts). The server recomputes from current prices when ordering.
  Map<String, dynamic> getCartSummary({bool wallet = false}) {
    final shipping = isEmpty || totalPrice >= 500 ? 0.0 : 50.0;
    final base = totalPrice + shipping;
    final tax = wallet ? 0.0 : (base * _gstRate).round() / 100;
    final total = base + tax;
    return {
      'subtotal': totalPrice,
      'shipping': shipping,
      'tax': tax,
      'total': total,
      'total_items': totalItems,
      'formatted_subtotal': '₹${totalPrice.toStringAsFixed(2)}',
      'formatted_shipping': '₹${shipping.toStringAsFixed(2)}',
      'formatted_tax': '₹${tax.toStringAsFixed(2)}',
      'formatted_total': '₹${total.toStringAsFixed(2)}',
      'gst_rate': _gstRate,
      'wallet': wallet,
    };
  }

  /// GET /api/cart sends only the raw `image_url`, which is often empty (products keep an image_id), so
  /// fill missing images from the product endpoint, which resolves it.
  Future<List<CartItem>> _withImages(List<CartItem> cartItems) => Future.wait(cartItems.map((item) async {
        if (item.productImage != null) return item;
        final result = await _productsApiService.getProduct(item.productId);
        final Product? product = result['product'];
        return product == null ? item : item.copyWith(productImage: product.fixedImageUrl);
      }));
}
