import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../services/api/seller_api_service.dart';
import '../bookings/puja_services.dart' show BookingsMessage, BookingsTopBar, rupees;
import 'seller_home.dart' show SellerHeader, sellerErrorView;

const _steps = ['pending', 'packed', 'shipped', 'delivered'];
int _rank(dynamic s) => _steps.indexOf('${s ?? 'pending'}').clamp(0, 3);
final _date = DateFormat('d MMM y, h:mm a');

List<Map<String, dynamic>> _items(Map<String, dynamic> o) => [for (final i in (o['items'] as List? ?? [])) Map<String, dynamic>.from(i)];

/// Least-advanced step among the seller's items in this order.
String _orderStep(Map<String, dynamic> o) {
  final items = _items(o);
  return items.isEmpty ? 'pending' : _steps[items.map((i) => _rank(i['fulfilment_status'])).reduce((a, b) => a < b ? a : b)];
}

class _StepChip extends StatelessWidget {
  final String step;
  final bool closed;
  const _StepChip(this.step, {this.closed = false});

  @override
  Widget build(BuildContext context) {
    final (label, color) = closed
        ? ('Cancelled', AD.mutedFg)
        : switch (step) {
            'pending' => ('To pack', const Color(0xFFB7791F)),
            'packed' => ('Packed', const Color(0xFF1E6FD9)),
            'shipped' => ('Shipped', AD.astro),
            _ => ('Delivered', AD.success),
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

class SellerOrdersTab extends StatefulWidget {
  final VoidCallback onNotApproved;
  const SellerOrdersTab({super.key, required this.onNotApproved});

  @override
  State<SellerOrdersTab> createState() => _SellerOrdersTabState();
}

class _SellerOrdersTabState extends State<SellerOrdersTab> {
  static const _tabs = [('ship', 'To ship'), ('shipped', 'Shipped'), ('delivered', 'Delivered')];
  String _tab = 'ship';
  late Future<List<Map<String, dynamic>>> _future = _load();

  /// "To ship" = orders with items still pending or packed (one list, newest first).
  Future<List<Map<String, dynamic>>> _load() async {
    if (_tab != 'ship') return SellerApi.orders(_tab);
    final r = await Future.wait([SellerApi.orders('pending'), SellerApi.orders('packed')]);
    final byId = {for (final o in [...r[0], ...r[1]]) '${o['_id']}': o};
    return byId.values.toList()..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future.catchError((_) => <Map<String, dynamic>>[]);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AD.offer,
      onRefresh: _refresh,
      child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
        const SliverToBoxAdapter(child: SellerHeader(title: 'Orders', subtitle: 'Pack, ship and deliver your items')),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          sliver: SliverToBoxAdapter(
            child: AccountSegments(
              options: [for (final t in _tabs) t.$1],
              labels: [for (final t in _tabs) t.$2],
              value: _tab,
              onChanged: (v) {
                _tab = v;
                _refresh();
              },
            ),
          ),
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
                    icon: Icons.local_shipping_outlined,
                    text: switch (_tab) {
                      'ship' => 'Nothing to ship. New paid orders for your products appear here.',
                      'shipped' => 'No orders on the way.',
                      _ => 'No delivered orders yet.',
                    },
                    action: 'Refresh',
                    onAction: _refresh,
                  ),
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

  Widget _card(Map<String, dynamic> o) {
    final items = _items(o);
    final created = DateTime.tryParse('${o['created_at']}')?.toLocal();
    final units = items.fold<int>(0, (s, i) => s + ((i['quantity'] as num?)?.toInt() ?? 0));
    return Material(
      color: AD.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AD.border)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => SellerOrderScreen(orderId: '${o['_id']}')));
          _refresh();
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text('#${o['order_number'] ?? ''}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AD.mutedFg))),
              _StepChip(_orderStep(o), closed: o['can_fulfil'] == false),
            ]),
            const SizedBox(height: 6),
            Text(items.map((i) => '${i['quantity']} × ${i['product_name']}').join(', '),
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AD.ink)),
            const SizedBox(height: 4),
            Text(
              [
                '${(o['customer'] as Map?)?['name'] ?? ''}',
                '$units item${units == 1 ? '' : 's'} · ${rupees((o['seller_total'] as num?)?.toDouble() ?? 0)}',
                if (created != null) _date.format(created),
              ].where((s) => s.isNotEmpty).join(' · '),
              style: const TextStyle(fontSize: 13, color: AD.mutedFg),
            ),
          ]),
        ),
      ),
    );
  }
}

/// One order: customer contact, ship-to address, the seller's items, and the next fulfilment step.
class SellerOrderScreen extends StatefulWidget {
  final String orderId;
  const SellerOrderScreen({super.key, required this.orderId});

  @override
  State<SellerOrderScreen> createState() => _SellerOrderScreenState();
}

class _SellerOrderScreenState extends State<SellerOrderScreen> {
  late Future<Map<String, dynamic>> _future = SellerApi.order(widget.orderId);
  bool _busy = false;

  void _reload() => setState(() => _future = SellerApi.order(widget.orderId));

  void _snack(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? AD.primary : null));

  Future<void> _open(Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      _snack('Could not open ${uri.scheme == 'tel' ? 'the dialler' : 'maps'}', error: true);
    }
  }

  static String _address(Map a) => [
        a['address_line_1'],
        a['address_line_2'],
        a['landmark'],
        a['city'],
        a['state'],
        a['pincode'] ?? a['postal_code'],
        a['country'],
      ].map((v) => '${v ?? ''}'.trim()).where((v) => v.isNotEmpty).join(', ');

  Future<void> _advance(Map<String, dynamic> o, String to) async {
    final items = _items(o).where((i) => _rank(i['fulfilment_status']) < _rank(to)).toList();
    String? tracking, courier;
    if (to == 'shipped') {
      final r = await _askTracking(items);
      if (r == null) return;
      (tracking, courier) = r;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(to == 'packed' ? 'Mark as packed?' : 'Mark as delivered?'),
          content: Text(to == 'packed'
              ? 'Confirm the items are packed and ready to hand to the courier.'
              : 'Confirm the customer has received the parcel. This cannot be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not yet')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(to == 'packed' ? 'Mark packed' : 'Mark delivered')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      final updated = await SellerApi.fulfil('${o['_id']}', to,
          tracking: tracking, courier: courier, productIds: [for (final i in items) '${i['product_id']}']);
      if (!mounted) return;
      setState(() => _future = Future.value(updated));
      _snack('Marked $to');
    } on SellerApiError catch (e) {
      if (!mounted) return;
      if (e.code == 'ORDER_CHANGED' || e.code == 'INVALID_TRANSITION') _reload(); // someone else moved it; show the latest
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<(String, String?)?> _askTracking(List<Map<String, dynamic>> items) {
    final known = items.map((i) => i['tracking_number']).whereType<String>().firstOrNull;
    final tracking = TextEditingController(text: known);
    final courier = TextEditingController(text: items.map((i) => i['courier']).whereType<String>().firstOrNull);
    return showDialog<(String, String?)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Mark as shipped'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('The customer is emailed the tracking number.'),
              const SizedBox(height: 12),
              TextField(
                controller: courier,
                textCapitalization: TextCapitalization.words,
                maxLength: 100,
                decoration: AC.input(hint: 'Courier (e.g. Delhivery, India Post)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: tracking,
                autofocus: true,
                maxLength: 100,
                onChanged: (_) => set(() {}),
                decoration: AC.input(hint: 'Tracking / AWB number'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            TextButton(
              onPressed: tracking.text.trim().length < 3
                  ? null
                  : () => Navigator.pop(ctx, (tracking.text.trim(), courier.text.trim().isEmpty ? null : courier.text.trim())),
              child: const Text('Mark shipped'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      tracking.dispose();
      courier.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AC.sheet,
      body: SafeArea(
        child: Column(children: [
          const BookingsTopBar('Order'),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator(color: AD.astro));
                if (snap.hasError) {
                  return BookingsMessage(icon: Icons.wifi_off, text: '${snap.error}', action: 'Try again', onAction: _reload);
                }
                return _body(snap.data!);
              },
            ),
          ),
        ]),
      ),
    );
  }

  Widget _body(Map<String, dynamic> o) {
    final items = _items(o);
    final customer = Map<String, dynamic>.from(o['customer'] as Map? ?? {});
    final phone = '${customer['phone'] ?? ''}'.trim();
    final address = _address(o['shipping_address'] as Map? ?? {});
    final step = _orderStep(o);
    final closed = o['can_fulfil'] == false;
    final created = DateTime.tryParse('${o['created_at']}')?.toLocal();
    final tracking = items.map((i) => i['tracking_number']).whereType<String>().toSet();
    final couriers = items.map((i) => i['courier']).whereType<String>().toSet();

    return ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
      AccountPanel(children: [
        Row(children: [
          Expanded(child: Text('#${o['order_number'] ?? ''}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AD.ink))),
          _StepChip(step, closed: closed),
        ]),
        if (created != null) Text('Placed ${_date.format(created)}', style: const TextStyle(fontSize: 13, color: AD.mutedFg)),
        if (closed) const Text('This order was cancelled or refunded. Do not ship it.', style: TextStyle(fontSize: 14, color: AD.primary)),
      ]),
      AccountPanel(children: [
        const Text('Ship to', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AC.accent)),
        Row(children: [
          const Icon(Icons.person_outline, size: 18, color: AD.mutedFg),
          const SizedBox(width: 8),
          Expanded(child: Text('${customer['name'] ?? ''}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AD.ink))),
        ]),
        if (phone.isNotEmpty)
          Row(children: [
            const Icon(Icons.phone_outlined, size: 18, color: AD.mutedFg),
            const SizedBox(width: 8),
            Expanded(child: Text(phone, style: const TextStyle(fontSize: 14, color: AD.ink))),
            IconButton(
              tooltip: 'Call customer',
              onPressed: () => _open(Uri(scheme: 'tel', path: phone)),
              icon: const Icon(Icons.call, color: AD.astro, semanticLabel: 'Call customer'),
            ),
          ]),
        if (address.isNotEmpty)
          Row(children: [
            const Icon(Icons.location_on_outlined, size: 18, color: AD.mutedFg),
            const SizedBox(width: 8),
            Expanded(child: Text(address, style: const TextStyle(fontSize: 14, height: 1.35, color: AD.ink))),
            IconButton(
              tooltip: 'Open address in maps',
              onPressed: () => _open(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}')),
              icon: const Icon(Icons.map_outlined, color: AD.astro, semanticLabel: 'Open address in maps'),
            ),
          ]),
      ]),
      AccountPanel(children: [
        const Text('Your items', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AC.accent)),
        for (final i in items)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${i['product_name']}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AD.ink)),
                Text('${i['quantity']} × ${rupees((i['price'] as num?)?.toDouble() ?? 0)}', style: const TextStyle(fontSize: 13, color: AD.mutedFg)),
              ]),
            ),
            const SizedBox(width: 8),
            _StepChip('${i['fulfilment_status'] ?? 'pending'}'),
          ]),
        const Divider(height: 1, color: AC.line),
        Row(children: [
          const Expanded(child: Text('Total for your items', style: TextStyle(fontWeight: FontWeight.w700, color: AD.ink))),
          Text(rupees((o['seller_total'] as num?)?.toDouble() ?? 0), style: const TextStyle(fontWeight: FontWeight.w800, color: AD.astro)),
        ]),
        if (tracking.isNotEmpty)
          Text('Tracking: ${tracking.join(', ')}${couriers.isEmpty ? '' : ' (${couriers.join(', ')})'}',
              style: const TextStyle(fontSize: 13, color: AD.ink)),
      ]),
      if (!closed && step != 'delivered')
        _busy
            ? const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(color: AD.astro)))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (step == 'pending') ...[
                  AstroButton('Mark packed', icon: Icons.inventory_2_outlined, onPressed: () => _advance(o, 'packed')),
                  const SizedBox(height: 10),
                ],
                if (step == 'pending' || step == 'packed') AstroButton('Mark shipped', icon: Icons.local_shipping_outlined,
                    color: step == 'packed' ? AD.astro : AD.mutedFg, onPressed: () => _advance(o, 'shipped')),
                if (step == 'shipped') AstroButton('Mark delivered', icon: Icons.task_alt, color: AD.success, onPressed: () => _advance(o, 'delivered')),
              ]),
    ]);
  }
}
