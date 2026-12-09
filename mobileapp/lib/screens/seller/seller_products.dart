import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/api/seller_api_service.dart';
import '../../common/widgets/role_widgets.dart';
import '../../common/utils/format.dart';

/// Review state of a seller product as a badge: In review / Live / Not approved / Hidden.
AmBadge _productStatus(Map<String, dynamic> p) {
  if (p['is_active'] == false) return const AmBadge('Hidden');
  return switch (p['approval_status']) {
    'pending' => const AmBadge('In review', tone: AmTone.warn),
    'rejected' => const AmBadge('Not approved', tone: AmTone.danger),
    _ => const AmBadge('Live', tone: AmTone.success),
  };
}

class SellerProductsTab extends StatefulWidget {
  final VoidCallback onNotApproved;
  const SellerProductsTab({super.key, required this.onNotApproved});

  @override
  State<SellerProductsTab> createState() => _SellerProductsTabState();
}

class _SellerProductsTabState extends State<SellerProductsTab> {
  late Future<List<Map<String, dynamic>>> _future = SellerApi.products();
  final Set<String> _busy = {};
  String _filter = 'all';

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _future = SellerApi.products());
    await _future.catchError((_) => <Map<String, dynamic>>[]);
  }

  void _snack(String m, {bool error = false}) {
    if (mounted) showAmToast(context, m, tone: error ? AmTone.danger : AmTone.success);
  }

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => SellerProductForm(product: p)));
    if (saved == true) _refresh();
  }

  Future<void> _remove(Map<String, dynamic> p) async {
    final ok = await amConfirm(context,
        title: 'Remove ${p['name']}?',
        message: 'It will be hidden from the shop. Past orders stay as they are, and you can show it again later.',
        confirm: 'Remove',
        cancel: 'Keep it',
        destructive: true);
    if (ok == true) await _run(p, () => SellerApi.deleteProduct('${p['product_id']}'), 'Product removed from the shop');
  }

  Future<void> _run(Map<String, dynamic> p, Future<void> Function() call, String done) async {
    final id = '${p['product_id']}';
    setState(() => _busy.add(id));
    try {
      await call();
      _snack(done);
      await _refresh();
    } catch (e) {
      if (e is SellerApiError && e.notApproved) widget.onNotApproved();
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  bool _matches(Map<String, dynamic> p) => switch (_filter) {
        'live' => p['is_active'] != false && p['approval_status'] != 'pending' && p['approval_status'] != 'rejected',
        'review' => p['is_active'] != false && p['approval_status'] == 'pending',
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      RefreshIndicator(
        color: B.red,
        onRefresh: _refresh,
        child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
          const SliverToBoxAdapter(child: SellerHeader(title: 'Products', subtitle: 'New products go live after our team approves them')),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            sliver: SliverToBoxAdapter(
              child: AmSegmented(
                options: const [('all', 'All'), ('live', 'Live'), ('review', 'In review')],
                value: _filter,
                onChanged: (v) => setState(() => _filter = v),
              ),
            ),
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator(color: B.red)));
              }
              if (snap.hasError) {
                return SliverToBoxAdapter(child: sellerErrorView(snap.error!, onRetry: _refresh, onNotApproved: widget.onNotApproved));
              }
              final all = snap.data!;
              final list = all.where(_matches).toList();
              if (list.isEmpty) {
                return SliverToBoxAdapter(
                  child: all.isEmpty
                      ? AmEmpty(
                          icon: Icons.inventory_2_outlined,
                          title: 'No products yet',
                          text: 'Add your first product to start selling.',
                          action: AmButton('Add a product', small: true, expand: false, icon: const Icon(Icons.add), onPressed: _edit),
                        )
                      : const AmEmpty(icon: Icons.inventory_2_outlined, title: 'Nothing here', text: 'No products match this filter.'),
                );
              }
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                sliver: SliverList.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _card(list[i]),
                ),
              );
            },
          ),
        ]),
      ),
      Positioned(
        right: 20,
        bottom: 16,
        child: FloatingActionButton(
          heroTag: 'seller-add-product',
          tooltip: 'Add a product',
          backgroundColor: B.red,
          foregroundColor: Colors.white,
          shape: const CircleBorder(),
          onPressed: () => _edit(),
          child: const Icon(Icons.add),
        ),
      ),
    ]);
  }

  Widget _card(Map<String, dynamic> p) {
    final busy = _busy.contains('${p['product_id']}');
    final img = p['featured_image'] as String?;
    final note = '${p['approval_note'] ?? ''}'.trim();
    final hidden = p['is_active'] == false;
    return Material(
      color: B.surface,
      borderRadius: BorderRadius.circular(B.rCard),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy ? null : () => _edit(p),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 0, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(B.rField),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: img == null
                      ? Container(color: B.fill, child: const Icon(Icons.image_outlined, color: B.faint))
                      : Image.network(img, fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(color: B.fill, child: const Icon(Icons.broken_image_outlined, color: B.faint))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p['name'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink)),
                  const SizedBox(height: 2),
                  Text('${rupees((p['price'] as num?)?.toDouble() ?? 0)} · Stock ${p['stock_quantity'] ?? 0} · ${p['category'] ?? ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: B.mute)),
                ]),
              ),
              const SizedBox(width: 8),
              _productStatus(p),
              if (busy)
                const Padding(
                    padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: B.red)))
              else
                PopupMenuButton<String>(
                  tooltip: 'Product actions',
                  icon: const Icon(Icons.more_vert, color: B.mute, semanticLabel: 'Product actions'),
                  onSelected: (v) => switch (v) {
                    'edit' => _edit(p),
                    'show' => _run(p, () => SellerApi.saveProduct('${p['product_id']}', {'is_active': true}), 'Product is visible again'),
                    _ => _remove(p),
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    hidden
                        ? const PopupMenuItem(value: 'show', child: Text('Show in shop again'))
                        : const PopupMenuItem(value: 'remove', child: Text('Remove from shop', style: TextStyle(color: B.red))),
                  ],
                ),
            ]),
            if (p['approval_status'] == 'rejected' && !hidden) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: AmNote('Not approved${note.isEmpty ? '' : ': $note'}. Edit and save to send it for review again.',
                    icon: Icons.error_outline, tone: AmTone.danger),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Add (product == null) or edit a seller product. Pops `true` after a successful save.
class SellerProductForm extends StatefulWidget {
  final Map<String, dynamic>? product;
  const SellerProductForm({super.key, this.product});

  @override
  State<SellerProductForm> createState() => _SellerProductFormState();
}

class _SellerProductFormState extends State<SellerProductForm> {
  static const _maxImages = 6;
  final _form = GlobalKey<FormState>();
  late final Map<String, dynamic> _p = widget.product ?? {};
  late final _name = TextEditingController(text: _p['name'] as String?);
  late final _desc = TextEditingController(text: _p['description'] as String?);
  late final _price = TextEditingController(text: _num(_p['price']));
  late final _mrp = TextEditingController(text: _num(_p['compare_price']));
  late final _stock = TextEditingController(text: _num(_p['stock_quantity']));
  late final _weight = TextEditingController(text: _num(_p['weight']));
  late final _brand = TextEditingController(text: _p['brand'] as String?);
  late final _sku = TextEditingController(text: _p['sku'] as String?);
  late String? _category = _p['category'] as String?;
  late final List<(String, String)> _images = _initialImages(); // (media_id, url); first one is the main photo
  List<String>? _categories;
  bool _categoriesFailed = false;
  bool _uploading = false;
  bool _saving = false;
  bool _categoryMissing = false;
  bool _imagesTouched = false; // only send photos when changed: a photo change sends a live product back to review

  bool get _isEdit => widget.product != null;

  static String _num(dynamic v) => v == null ? '' : (v is num && v % 1 == 0 ? '${v.toInt()}' : '$v');

  /// (media_id, url) pairs, cover first. `gallery_images` is aligned with `images` (null where the file is
  /// missing): such ids are kept with no URL (a broken thumbnail) rather than silently deleted on the next
  /// save. A legacy product with only `image_url` gets an id-less cover.
  List<(String, String)> _initialImages() {
    final mainId = _p['image_id'], mainUrl = _p['featured_image'];
    final ids = [for (final i in (_p['images'] as List?) ?? []) '$i'];
    final urls = [for (final u in (_p['gallery_images'] as List?) ?? []) '${u ?? ''}'];
    return [
      if (mainId != null || mainUrl != null) ('${mainId ?? ''}', '${mainUrl ?? ''}'),
      for (var i = 0; i < ids.length; i++) (ids[i], ids.length == urls.length ? urls[i] : ''),
    ];
  }

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    setState(() => _categoriesFailed = false);
    try {
      final c = await SellerApi.categories();
      if (mounted) setState(() => _categories = {...c, ?_category}.toList());
    } catch (_) {
      if (mounted) setState(() => _categoriesFailed = true);
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _desc, _price, _mrp, _stock, _weight, _brand, _sku]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String m, {bool error = false}) {
    if (mounted) showAmToast(context, m, tone: error ? AmTone.danger : AmTone.success);
  }

  Future<void> _addImage() async {
    final XFile? f;
    try {
      f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    } catch (_) {
      _snack('Could not open your photos. Check the app\'s photo permission in Settings.', error: true);
      return;
    }
    if (f == null) return;
    setState(() => _uploading = true);
    try {
      final img = await SellerApi.upload(f.path);
      if (mounted) {
        setState(() {
          _images.add(img);
          _imagesTouched = true;
        });
      }
    } catch (e) {
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _categoryMissing = _category == null);
    if (!_form.currentState!.validate()) return;
    if (_category == null) return _snack('Choose a category', error: true);
    String? opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'description': _desc.text.trim(),
      'category': _category,
      'price': double.parse(_price.text.trim()),
      'compare_price': _mrp.text.trim().isEmpty ? null : double.parse(_mrp.text.trim()),
      'stock_quantity': int.parse(_stock.text.trim()),
      'weight': _weight.text.trim().isEmpty ? null : double.parse(_weight.text.trim()),
      'brand': opt(_brand),
      'sku': opt(_sku),
      if (_imagesTouched || !_isEdit) ...{
        'image_id': (_images.firstOrNull?.$1 ?? '').isEmpty ? null : _images.first.$1,
        'images': [for (final i in _images.skip(1)) if (i.$1.isNotEmpty) i.$1],
      },
    };
    setState(() => _saving = true);
    try {
      final msg = await SellerApi.saveProduct(_isEdit ? '${_p['product_id']}' : null, body);
      if (!mounted) return;
      _snack(msg);
      Navigator.pop(context, true);
    } catch (e) {
      _snack('$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static final _decimal = [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))];

  @override
  Widget build(BuildContext context) {
    final approved = _isEdit && _p['approval_status'] == 'approved';
    return Scaffold(
      backgroundColor: B.bg,
      body: SafeArea(
        bottom: false,
        child: Form(
          key: _form,
          child: Column(children: [
            BookingsTopBar(_isEdit ? 'Edit product' : 'New product'),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                if (approved) ...[
                  const AmNote('This product is live. Changing its name, price or photos sends it back for review, and it is hidden until approved.'),
                  const SizedBox(height: 16),
                ],
                SizedBox(
                  height: 80,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (var i = 0; i < _images.length; i++) ...[_thumb(i), const SizedBox(width: 8)],
                    if (_images.length < _maxImages) _addTile(),
                  ]),
                ),
                const SizedBox(height: 6),
                const Text('The first photo is the cover customers see. Use clear photos on a plain background.',
                    style: TextStyle(fontSize: 12, color: B.mute)),
                const SizedBox(height: 16),
                AmField(
                  label: 'Product name',
                  controller: _name,
                  hint: 'e.g. 5 Mukhi Rudraksha Mala',
                  maxLength: 200,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the product name' : null,
                ),
                const SizedBox(height: 14),
                _categoryField(),
                const SizedBox(height: 14),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: AmField(
                      label: 'Price',
                      controller: _price,
                      hint: '0',
                      prefix: const AmPrefixText('₹'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: _decimal,
                      validator: (v) => (double.tryParse((v ?? '').trim()) ?? 0) > 0 ? null : 'Enter a price',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AmField(
                      label: 'MRP (optional)',
                      controller: _mrp,
                      hint: '0',
                      prefix: const AmPrefixText('₹'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: _decimal,
                      validator: (v) {
                        if ((v ?? '').trim().isEmpty) return null;
                        final mrp = double.tryParse(v!.trim()) ?? 0, price = double.tryParse(_price.text.trim()) ?? 0;
                        return mrp < price ? 'Must be at least the price' : null;
                      },
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: AmField(
                      label: 'Stock',
                      controller: _stock,
                      hint: 'How many',
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                      validator: (v) => int.tryParse((v ?? '').trim()) == null ? 'Enter the stock (0 or more)' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AmField(
                      label: 'Weight (g)',
                      controller: _weight,
                      hint: 'Optional',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: _decimal,
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                AmField(
                  label: 'Description',
                  controller: _desc,
                  hint: 'Material, size, benefits, what is in the box…',
                  maxLines: 5,
                  maxLength: 5000,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 14),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: AmField(label: 'Brand (optional)', controller: _brand, hint: 'Brand')),
                  const SizedBox(width: 12),
                  Expanded(child: AmField(label: 'SKU (optional)', controller: _sku, hint: 'SKU')),
                ]),
              ]),
            ),
            AmDock(children: [
              AmButton(_isEdit ? 'Save changes' : 'Submit for review', loading: _saving, onPressed: _uploading ? null : _save),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _categoryField() {
    if (_categoriesFailed) {
      return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        const AmNote('Could not load categories.', icon: Icons.wifi_off, tone: AmTone.danger),
        AmButton('Retry', kind: AmButtonKind.text, small: true, expand: false, onPressed: _loadCategories),
      ]);
    }
    if (_categories == null) return const LinearProgressIndicator(color: B.red, backgroundColor: B.fill);
    return AmSelect<String>(
      label: 'Category',
      value: _category,
      options: _categories!,
      labelOf: (c) => c,
      hint: 'Choose a category',
      errorText: _categoryMissing && _category == null ? 'Choose a category' : null,
      onChanged: (v) => setState(() => _category = v),
    );
  }

  Widget _addTile() => Semantics(
        button: true,
        label: 'Add photo',
        child: InkWell(
          onTap: _uploading ? null : _addImage,
          borderRadius: BorderRadius.circular(B.rField),
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rField), border: Border.all(color: B.line, width: 1.5)),
            child: _uploading
                ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: B.red)))
                : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.photo_camera_outlined, color: B.ink, size: 20),
                    SizedBox(height: 2),
                    Text('Add', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: B.ink)),
                  ]),
          ),
        ),
      );

  Widget _thumb(int i) => Stack(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(B.rField),
          child: Image.network(_images[i].$2, width: 80, height: 80, fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(width: 80, height: 80, color: B.fill, child: const Icon(Icons.broken_image_outlined, color: B.faint))),
        ),
        if (i == 0)
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: B.ink, borderRadius: BorderRadius.circular(6)),
              child: const Text('Cover', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
            ),
          ),
        Positioned(
          right: 0,
          top: 0,
          child: IconButton(
            tooltip: 'Remove photo',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() {
              _images.removeAt(i);
              _imagesTouched = true;
            }),
            icon: CircleAvatar(radius: 11, backgroundColor: B.ink.withValues(alpha: 0.55), child: const Icon(Icons.close, size: 13, color: Colors.white, semanticLabel: 'Remove photo')),
          ),
        ),
      ]);
}
