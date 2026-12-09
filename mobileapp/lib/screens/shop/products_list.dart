import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/widgets/product_card.dart';
import '../../services/api/products_api_service.dart';
import '../../services/service_locator.dart';
import '../../services/cart/cart_service.dart';
import '../../models/product.dart';
import 'product_details.dart';
import 'cart.dart';

class ProductsListScreen extends StatefulWidget {
  final String? initialSearch; // e.g. the home "Gemstone" tile opens the store searched for gems
  const ProductsListScreen({super.key, this.initialSearch});

  @override
  State<ProductsListScreen> createState() => _ProductsListScreenState();
}

class _ProductsListScreenState extends State<ProductsListScreen> {
  late final ProductsApiService _productsApiService;
  late final CartService _cartService;
  
  List<Product> _products = [];
  List<Product> _filteredProducts = [];
  bool _isLoading = true;
  String _selectedCategory = 'All';
  bool _isGridView = true;
  String _sortBy = 'default';
  
  final TextEditingController _searchController = TextEditingController();
  // Built from the loaded products so no chip leads to an empty list
  List<String> _categories = ['All'];
  final Map<String, String> _sortOptions = {
    'default': 'Relevance',
    'name_asc': 'Name (A-Z)',
    'name_desc': 'Name (Z-A)',
    'price_asc': 'Price (Low to High)',
    'price_desc': 'Price (High to Low)',
  };

  @override
  void initState() {
    super.initState();
    _productsApiService = getIt<ProductsApiService>();
    _cartService = getIt<CartService>();
    _cartService.addListener(_onCartChanged);
    _searchController.text = widget.initialSearch ?? '';
    _loadProducts();
  }

  @override
  void dispose() {
    _cartService.removeListener(_onCartChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onCartChanged() {
    if (mounted) {
      setState(() {}); // Rebuild to update cart icon badge
    }
  }

  /// [spinner] false on pull-to-refresh, which shows its own indicator.
  Future<void> _loadProducts({bool spinner = true}) async {
    if (spinner) setState(() => _isLoading = true);
    // ponytail: one page of 200 so search, chips and sort run locally over the whole shop; page it when the shop outgrows that
    final result = await _productsApiService.getProducts(limit: 200);
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (result['success'] != true) {
      showAmToast(context, 'Could not load products.', tone: AmTone.danger, actionLabel: 'Retry', onAction: _loadProducts);
      return;
    }
    final products = result['products'] as List<Product>;
    _products = products;
    _categories = ['All', ...{for (final p in products) if (p.category.trim().isNotEmpty) p.category.trim()}];
    if (!_categories.contains(_selectedCategory)) _selectedCategory = 'All';
    _filterProducts(); // keeps the search (e.g. from the home tile), category and sort across reloads
  }

  void _filterProducts() {
    setState(() {
      _filteredProducts = _products.where((product) {
        final matchesSearch = _searchController.text.isEmpty || 
            product.name.toLowerCase().contains(_searchController.text.toLowerCase()) ||
            product.description.toLowerCase().contains(_searchController.text.toLowerCase());
            
        final matchesCategory = _selectedCategory == 'All' || 
            product.category.toLowerCase() == _selectedCategory.toLowerCase();
            
        return matchesSearch && matchesCategory;
      }).toList();
      
      // Apply sorting
      _sortProducts();
    });
  }
  
  void _sortProducts() {
    switch (_sortBy) {
      case 'name_asc':
        _filteredProducts.sort((a, b) => a.name.compareTo(b.name));
        break;
      case 'name_desc':
        _filteredProducts.sort((a, b) => b.name.compareTo(a.name));
        break;
      case 'price_asc':
        _filteredProducts.sort((a, b) => a.price.compareTo(b.price));
        break;
      case 'price_desc':
        _filteredProducts.sort((a, b) => b.price.compareTo(a.price));
        break;
      default:
        // Keep default order
        break;
    }
  }

  void _onCategorySelected(String category) {
    _selectedCategory = category;
    _filterProducts();
  }

  void _navigateToProductDetails(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProductDetailsScreen(product: product),
      ),
    );
  }

  void _openCart() => Navigator.push(context, MaterialPageRoute(builder: (context) => const CartScreen()));

  Future<void> _pickSort() async {
    final picked = await showAmSheet<String>(
      context,
      title: 'Sort by',
      child: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (final e in _sortOptions.entries)
          ListTile(
            title: Text(e.value, style: TextStyle(fontWeight: e.key == _sortBy ? FontWeight.w600 : FontWeight.w400)),
            trailing: e.key == _sortBy ? const Icon(Icons.check, color: B.red) : null,
            onTap: () => Navigator.pop(ctx, e.key),
          ),
      ]),
    );
    if (picked != null) {
      setState(() {
        _sortBy = picked;
        _sortProducts();
      });
    }
  }

  Widget _headerIcon(IconData icon, String label, VoidCallback onTap) => Material(
        color: B.surface,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 38, height: 38, child: Icon(icon, size: 20, color: B.ink, semanticLabel: label)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: const Text('Astromate store', style: TextStyle(color: B.ink, fontSize: 17, fontWeight: FontWeight.w600)),
        centerTitle: true,
        backgroundColor: B.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: B.ink,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.chevron_left, color: B.ink, size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            tooltip: 'Change view',
            icon: Icon(_isGridView ? Icons.view_list : Icons.grid_view, color: B.ink),
            onPressed: () => setState(() => _isGridView = !_isGridView),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Stack(clipBehavior: Clip.none, children: [
              _headerIcon(Icons.shopping_cart_outlined, 'Cart', _openCart),
              if (_cartService.totalItems > 0)
                Positioned(
                  right: -4,
                  top: -2,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      constraints: const BoxConstraints(minWidth: 18),
                      decoration: BoxDecoration(color: B.red, borderRadius: BorderRadius.circular(99)),
                      child: Text('${_cartService.totalItems}',
                          textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
            ]),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(children: [
              Expanded(
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rField), boxShadow: B.sh1),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => _filterProducts(),
                    cursorColor: B.red,
                    style: const TextStyle(fontSize: 14, color: B.ink),
                    decoration: InputDecoration(
                      hintText: 'Search rudraksha, gemstones…',
                      hintStyle: const TextStyle(color: B.mute, fontSize: 14),
                      prefixIcon: const Icon(Icons.search, color: B.mute, size: 20),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.clear, color: B.faint, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                _filterProducts();
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(color: _sortBy == 'default' ? B.surface : B.ink, borderRadius: BorderRadius.circular(B.rField), boxShadow: B.sh1),
                child: IconButton(
                  tooltip: 'Sort: ${_sortOptions[_sortBy]}',
                  icon: Icon(Icons.swap_vert, color: _sortBy == 'default' ? B.ink : Colors.white, size: 20),
                  onPressed: _pickSort,
                ),
              ),
            ]),
          ),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _categories.length,
              separatorBuilder: (context, index) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final category = _categories[index];
                final on = _selectedCategory == category;
                return Center(
                  child: Semantics(
                    selected: on,
                    button: true,
                    child: GestureDetector(
                      onTap: () => _onCategorySelected(category),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(color: on ? B.ink : B.fill, borderRadius: BorderRadius.circular(99)),
                        child: Text(category, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: on ? Colors.white : B.ink)),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: B.red))
                : RefreshIndicator(
                    onRefresh: () => _loadProducts(spinner: false),
                    color: B.red,
                    child: _filteredProducts.isEmpty
                        ? _buildEmptyState()
                        : _isGridView
                            ? _buildGridView()
                            : _buildListView(),
                  ),
          ),
        ],
      ),
    );
  }

  // Scrollable so pull-to-refresh works here too (the retry after a failed load)
  Widget _buildEmptyState() => ListView(children: const [
        SizedBox(height: 80),
        AmEmpty(icon: Icons.shopping_bag_outlined, title: 'No products found', text: 'Try a different search or category, or pull to refresh'),
      ]);

  Widget _buildGridView() {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.56,
      ),
      itemCount: _filteredProducts.length,
      itemBuilder: (context, index) => ProductCard(
        product: _filteredProducts[index],
        onTap: () => _navigateToProductDetails(_filteredProducts[index]),
        isGridView: true,
      ),
    );
  }

  Widget _buildListView() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: _filteredProducts.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) => ProductCard(
        product: _filteredProducts[index],
        onTap: () => _navigateToProductDetails(_filteredProducts[index]),
        isGridView: false,
      ),
    );
  }

}