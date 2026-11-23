import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../services/api/seller_api_service.dart';
import '../bookings/puja_services.dart' show BookingsMessage, rupees;
import 'seller_home.dart' show SellerHeader, sellerErrorView;

/// Review state of a seller product as a coloured chip: Pending / Live / Rejected / Hidden.
(String, Color) _productStatus(Map<String, dynamic> p) {
  if (p['is_active'] == false) return ('Hidden', AD.mutedFg);
  return switch (p['approval_status']) {
    'pending' => ('In review', const Color(0xFFB7791F)),
    'rejected' => ('Rejected', AD.primary),
    _ => ('Live', AD.success),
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

  Future<void> _refresh() async {
    setState(() => _future = SellerApi.products());
    await _future.catchError((_) => <Map<String, dynamic>>[]);
  }

  void _snack(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? AD.primary : null));

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => SellerProductForm(product: p)));
    if (saved == true) _refresh();
  }

  Future<void> _remove(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${p['name']}?'),
        content: const Text('It will be hidden from the shop. Past orders are not affected, and you can show it again later.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove', style: TextStyle(color: AD.primary))),
        ],
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AD.offer,
      onRefresh: _refresh,
      child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
        const SliverToBoxAdapter(child: SellerHeader(title: 'Products', subtitle: 'New products go live after our team approves them')),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          sliver: SliverToBoxAdapter(child: AstroButton('Add a product', icon: Icons.add, onPressed: () => _edit())),
        ),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator(color: AD.astro)));
            }
            if (snap.hasError) {
              return SliverToBoxAdapter(child: sellerErrorView(snap.error!, onRetry: _refresh, onNotApproved: widget.onNotApproved));
            }
            final list = snap.data!;
            if (list.isEmpty) {
              return SliverToBoxAdapter(
                child: SizedBox(
                  height: 320,
                  child: BookingsMessage(
                      icon: Icons.inventory_2_outlined, text: 'No products yet. Add your first product to start selling.', action: 'Add a product', onAction: _edit),
                ),
              );
            }
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
              sliver: SliverList.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, i) => _card(list[i]),
              ),
            );
          },
        ),
      ]),
    );
  }

  Widget _card(Map<String, dynamic> p) {
    final (label, color) = _productStatus(p);
    final busy = _busy.contains('${p['product_id']}');
    final img = p['featured_image'] as String?;
    final note = '${p['approval_note'] ?? ''}'.trim();
    final hidden = p['is_active'] == false;
    return Material(
      color: AD.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AD.border)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: busy ? null : () => _edit(p),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: img == null
                      ? Container(color: AD.muted, child: const Icon(Icons.image_outlined, color: AD.mutedFg))
                      : Image.network(img, fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(color: AD.muted, child: const Icon(Icons.broken_image_outlined, color: AD.mutedFg))),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p['name'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AD.ink)),
                  const SizedBox(height: 4),
                  Text('${rupees((p['price'] as num?)?.toDouble() ?? 0)} · Stock ${p['stock_quantity'] ?? 0} · ${p['category'] ?? ''}',
                      style: const TextStyle(fontSize: 13, color: AD.mutedFg)),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                    child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
                  ),
                ]),
              ),
              if (busy)
                const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
              else
                PopupMenuButton<String>(
                  tooltip: 'Product actions',
                  icon: const Icon(Icons.more_vert, color: AD.mutedFg, semanticLabel: 'Product actions'),
                  onSelected: (v) => switch (v) {
                    'edit' => _edit(p),
                    'show' => _run(p, () => SellerApi.saveProduct('${p['product_id']}', {'is_active': true}), 'Product is visible again'),
                    _ => _remove(p),
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    hidden
                        ? const PopupMenuItem(value: 'show', child: Text('Show in shop again'))
                        : const PopupMenuItem(value: 'remove', child: Text('Remove from shop', style: TextStyle(color: AD.primary))),
                  ],
                ),
            ]),
            if (p['approval_status'] == 'rejected' && !hidden) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AD.primary.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(10)),
                child: Text('Not approved${note.isEmpty ? '' : ': $note'}. Edit and save to send it for review again.',
                    style: const TextStyle(fontSize: 13, color: AD.ink)),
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
  late final _brand = TextEditingController(text: _p['brand'] as String?);
  late final _sku = TextEditingController(text: _p['sku'] as String?);
  late String? _category = _p['category'] as String?;
  late final List<(String, String)> _images = _initialImages(); // (media_id, url); first one is the main photo
  List<String>? _categories;
  bool _categoriesFailed = false;
  bool _uploading = false;
  bool _saving = false;
  bool _imagesTouched = false; // only send photos when changed: a photo change sends a live product back to review

  bool get _isEdit => widget.product != null;

  static String _num(dynamic v) => v == null ? '' : (v is num && v % 1 == 0 ? '${v.toInt()}' : '$v');

  List<(String, String)> _initialImages() {
    final out = <(String, String)>[];
    final main = _p['image_id'], mainUrl = _p['featured_image'];
    if (main != null && mainUrl != null) out.add(('$main', '$mainUrl'));
    final ids = (_p['images'] as List?) ?? [], urls = (_p['gallery_images'] as List?) ?? [];
    if (ids.length == urls.length) {
      for (var i = 0; i < ids.length; i++) {
        out.add(('${ids[i]}', '${urls[i]}'));
      }
    }
    return out;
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
    for (final c in [_name, _desc, _price, _mrp, _stock, _brand, _sku]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? AD.primary : null));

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
      'brand': opt(_brand),
      'sku': opt(_sku),
      if (_imagesTouched || !_isEdit) ...{
        'image_id': _images.isEmpty ? null : _images.first.$1,
        'images': [for (final i in _images.skip(1)) i.$1],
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

  @override
  Widget build(BuildContext context) {
    final approved = _isEdit && _p['approval_status'] == 'approved';
    return Form(
      key: _form,
      child: AccountScaffold(title: _isEdit ? 'Edit product' : 'Add product', children: [
        if (approved)
          const Text('This product is live. Changing its name, price or photos sends it back for review, and it is hidden until approved.',
              style: TextStyle(fontSize: 13, color: AC.mute)),
        AccountPanel(children: [
          const Text('Photos', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AC.accent)),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (var i = 0; i < _images.length; i++) _thumb(i),
            if (_images.length < _maxImages)
              Semantics(
                button: true,
                label: 'Add photo',
                child: InkWell(
                  onTap: _uploading ? null : _addImage,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(color: AD.muted, borderRadius: BorderRadius.circular(12), border: Border.all(color: AC.line)),
                    child: _uploading
                        ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                        : const Icon(Icons.add_a_photo_outlined, color: AC.accent),
                  ),
                ),
              ),
          ]),
          const Text('The first photo is the main one customers see. Use clear photos on a plain background.',
              style: TextStyle(fontSize: 11, color: AC.mute)),
        ]),
        AccountPanel(children: [
          AccountField(
            label: 'Product name',
            child: TextFormField(
              controller: _name,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              decoration: AC.input(hint: 'e.g. 5 Mukhi Rudraksha Mala'),
              validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the product name' : null,
            ),
          ),
          AccountField(label: 'Category', child: _categoryField()),
          AccountField(
            label: 'Description',
            child: TextFormField(
              controller: _desc,
              maxLines: 5,
              minLines: 3,
              maxLength: 5000,
              textCapitalization: TextCapitalization.sentences,
              decoration: AC.input(hint: 'Material, size, benefits, what is in the box…'),
            ),
          ),
        ]),
        AccountPanel(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: AccountField(
                label: 'Selling price',
                child: TextFormField(
                  controller: _price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                  decoration: AC.input(prefix: '₹ '),
                  validator: (v) => (double.tryParse((v ?? '').trim()) ?? 0) > 0 ? null : 'Enter a price',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AccountField(
                label: 'MRP (optional)',
                child: TextFormField(
                  controller: _mrp,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                  decoration: AC.input(prefix: '₹ '),
                  validator: (v) {
                    if ((v ?? '').trim().isEmpty) return null;
                    final mrp = double.tryParse(v!.trim()) ?? 0, price = double.tryParse(_price.text.trim()) ?? 0;
                    return mrp < price ? 'Must be at least the price' : null;
                  },
                ),
              ),
            ),
          ]),
          AccountField(
            label: 'Stock available',
            child: TextFormField(
              controller: _stock,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              decoration: AC.input(hint: 'How many you can ship'),
              validator: (v) => int.tryParse((v ?? '').trim()) == null ? 'Enter the stock (0 or more)' : null,
            ),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: AccountField(label: 'Brand (optional)', child: TextFormField(controller: _brand, decoration: AC.input()))),
            const SizedBox(width: 12),
            Expanded(child: AccountField(label: 'SKU (optional)', child: TextFormField(controller: _sku, decoration: AC.input()))),
          ]),
        ]),
        AstroButton(_saving ? 'Saving…' : (_isEdit ? 'Save changes' : 'Submit for review'), onPressed: _saving || _uploading ? null : _save),
        const SizedBox(height: 8),
      ]),
    );
  }

  Widget _categoryField() {
    if (_categoriesFailed) {
      return Row(children: [
        const Expanded(child: Text('Could not load categories.', style: TextStyle(color: AC.mute))),
        TextButton(onPressed: _loadCategories, child: const Text('Retry')),
      ]);
    }
    if (_categories == null) return const LinearProgressIndicator();
    return DropdownButtonFormField<String>(
      initialValue: _category,
      isExpanded: true,
      decoration: AC.input(hint: 'Choose a category'),
      items: [for (final c in _categories!) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))],
      onChanged: (v) => setState(() => _category = v),
      validator: (v) => v == null ? 'Choose a category' : null,
    );
  }

  Widget _thumb(int i) => Stack(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(_images[i].$2, width: 84, height: 84, fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(width: 84, height: 84, color: AD.muted, child: const Icon(Icons.broken_image_outlined))),
        ),
        if (i == 0)
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: AD.astro, borderRadius: BorderRadius.circular(6)),
              child: const Text('Main', style: TextStyle(color: AD.white, fontSize: 10, fontWeight: FontWeight.w700)),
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
            icon: const CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: AD.white, semanticLabel: 'Remove photo')),
          ),
        ),
      ]);
}
