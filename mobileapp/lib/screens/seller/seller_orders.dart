import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/api/seller_api_service.dart';
import '../../common/widgets/role_widgets.dart';
import '../../common/utils/format.dart';

const _steps = ['pending', 'packed', 'shipped', 'delivered'];
int _rank(dynamic s) => _steps.indexOf('${s ?? 'pending'}').clamp(0, 3);
final _date = DateFormat('d MMM y, h:mm a');

List<Map<String, dynamic>> _items(Map<String, dynamic> o) => [for (final i in (o['items'] as List? ?? [])) Map<String, dynamic>.from(i)];

/// Least-advanced step among the seller's items in this order.
String _orderStep(Map<String, dynamic> o) {
  final items = _items(o);
  return items.isEmpty ? 'pending' : _steps[items.map((i) => _rank(i['fulfilment_status'])).reduce((a, b) => a < b ? a : b)];
}

/// Cancelled or refunded: the seller must not ship it (same rule as the server's `can_fulfil`).
bool _closed(Map<String, dynamic> o) => o['can_fulfil'] == false;

/// Fulfilment step as a badge (packed is near-black: the brand has no blue).
AmBadge _stepBadge(String step, {Map<String, dynamic>? closedOrder}) => closedOrder != null
    ? AmBadge(closedOrder['status'] == 'refunded' || closedOrder['payment_status'] == 'refunded' ? 'Refunded' : 'Cancelled', tone: AmTone.danger)
    : switch (step) {
        'pending' => const AmBadge('To pack', tone: AmTone.warn),
        'packed' => const AmBadge('Packed', tone: AmTone.dark),
        'shipped' => const AmBadge('Shipped'),
        _ => const AmBadge('Delivered', tone: AmTone.success),
      };

class SellerOrdersTab extends StatefulWidget {
  final VoidCallback onNotApproved;
  const SellerOrdersTab({super.key, required this.onNotApproved});

  @override
  State<SellerOrdersTab> createState() => _SellerOrdersTabState();
}

class _SellerOrdersTabState extends State<SellerOrdersTab> {
  static const _tabs = [('ship', 'To ship'), ('shipped', 'Shipped'), ('delivered', 'Done')];
  String _tab = 'ship';
  late Future<List<Map<String, dynamic>>> _future = _load();

  /// "To ship" = open orders with items still pending or packed (one list, newest first). Cancelled but
  /// paid orders (refund pending) are left out, as in the dashboard's to-fulfil count.
  Future<List<Map<String, dynamic>>> _load() async {
    if (_tab != 'ship') return SellerApi.orders(_tab);
    final r = await Future.wait([SellerApi.orders('pending'), SellerApi.orders('packed')]);
    final byId = {for (final o in [...r[0], ...r[1]]) if (!_closed(o)) '${o['_id']}': o};
    return byId.values.toList()..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _future = _load());
    await _future.catchError((_) => <Map<String, dynamic>>[]);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: B.red,
      onRefresh: _refresh,
      child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
        const SliverToBoxAdapter(child: SellerHeader(title: 'Orders', subtitle: 'Pack, ship and deliver your items')),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          sliver: SliverToBoxAdapter(
            child: AmSegmented(
              options: _tabs,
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
              return const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator(color: B.red)));
            }
            if (snap.hasError) {
              return SliverToBoxAdapter(child: sellerErrorView(snap.error!, onRetry: _refresh, onNotApproved: widget.onNotApproved));
            }
            final list = snap.data!;
            if (list.isEmpty) {
              return SliverToBoxAdapter(
                child: AmEmpty(
                  icon: Icons.local_shipping_outlined,
                  title: switch (_tab) {
                    'ship' => 'Nothing to ship',
                    'shipped' => 'No orders on the way',
                    _ => 'No delivered orders yet',
                  },
                  text: _tab == 'ship' ? 'New paid orders for your products appear here.' : null,
                  action: AmButton('Refresh', kind: AmButtonKind.outline, small: true, expand: false, onPressed: _refresh),
                ),
              );
            }
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverList.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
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
    final city = '${(o['shipping_address'] as Map?)?['city'] ?? ''}'.trim();
    return Material(
      color: B.surface,
      borderRadius: BorderRadius.circular(B.rCard),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => SellerOrderScreen(orderId: '${o['_id']}')));
          _refresh();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('#${o['order_number'] ?? ''}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.ink))),
              _stepBadge(_orderStep(o), closedOrder: _closed(o) ? o : null),
            ]),
            const SizedBox(height: 4),
            Text(
              ['${(o['customer'] as Map?)?['name'] ?? ''}', city].where((s) => s.isNotEmpty).join(' · '),
              style: const TextStyle(fontSize: 13, color: B.ink2),
            ),
            Text(items.map((i) => '${i['quantity']} × ${i['product_name']}').join(', '),
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: B.mute)),
            Text(
              [
                '$units item${units == 1 ? '' : 's'} · ${rupees((o['seller_total'] as num?)?.toDouble() ?? 0)}',
                if (created != null) _date.format(created),
              ].join(' · '),
              style: const TextStyle(fontSize: 12.5, color: B.mute),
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
  late Future<Map<String, dynamic>> _future = _fetch();
  final _tracking = TextEditingController();
  final _courier = TextEditingController();
  bool _trackingError = false;
  bool _busy = false;

  /// Loads the order and fills the courier/tracking fields from what was entered before.
  Future<Map<String, dynamic>> _fetch() async {
    final o = await SellerApi.order(widget.orderId);
    final items = _items(o);
    _tracking.text = items.map((i) => i['tracking_number']).whereType<String>().firstOrNull ?? '';
    _courier.text = items.map((i) => i['courier']).whereType<String>().firstOrNull ?? '';
    return o;
  }

  void _reload() => setState(() => _future = _fetch());

  @override
  void dispose() {
    _tracking.dispose();
    _courier.dispose();
    super.dispose();
  }

  void _snack(String m, {bool error = false}) {
    if (mounted) showAmToast(context, m, tone: error ? AmTone.danger : AmTone.success);
  }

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
      // The customer sees it on their order, so it is required (the server only needs it non-empty)
      if (_tracking.text.trim().isEmpty) {
        setState(() => _trackingError = true);
        _snack('Enter the tracking number first', error: true);
        return;
      }
      tracking = _tracking.text.trim();
      courier = _courier.text.trim().isEmpty ? null : _courier.text.trim();
    } else {
      final ok = await amConfirm(context,
          title: to == 'packed' ? 'Mark as packed?' : 'Mark as delivered?',
          message: to == 'packed'
              ? 'Confirm the items are packed and ready for the courier.'
              : 'Confirm the customer has the parcel. This cannot be undone.',
          confirm: to == 'packed' ? 'Mark packed' : 'Mark delivered',
          cancel: 'Not yet');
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snap) {
            final o = snap.data;
            final title = o == null ? 'Order' : '#${o['order_number'] ?? ''}';
            return Column(children: [
              BookingsTopBar(title),
              Expanded(
                child: snap.connectionState != ConnectionState.done
                    ? const Center(child: CircularProgressIndicator(color: B.red))
                    : snap.hasError
                        ? AmEmpty(
                            icon: Icons.wifi_off,
                            title: 'Could not load the order',
                            text: '${snap.error}',
                            action: AmButton('Try again', kind: AmButtonKind.outline, small: true, expand: false, onPressed: _reload),
                          )
                        : _body(o!),
              ),
              if (snap.connectionState == ConnectionState.done && o != null) ?_dock(o),
            ]);
          },
        ),
      ),
    );
  }

  Widget? _dock(Map<String, dynamic> o) {
    final step = _orderStep(o);
    if (_closed(o) || step == 'delivered') {
      // SafeArea(bottom: false) above, so keep clear of the home indicator when there is no dock
      return SizedBox(height: MediaQuery.of(context).padding.bottom);
    }
    return AmDock(white: true, children: [
      if (step == 'pending') ...[
        AmButton('Mark packed', kind: AmButtonKind.outline, icon: const Icon(Icons.inventory_2_outlined), onPressed: _busy ? null : () => _advance(o, 'packed')),
        const SizedBox(height: 10),
      ],
      if (step == 'pending' || step == 'packed')
        AmButton('Mark shipped', icon: const Icon(Icons.local_shipping_outlined), loading: _busy, onPressed: () => _advance(o, 'shipped')),
      if (step == 'shipped')
        AmButton('Mark delivered', icon: const Icon(Icons.task_alt), loading: _busy, onPressed: () => _advance(o, 'delivered')),
    ]);
  }

  Widget _body(Map<String, dynamic> o) {
    final items = _items(o);
    final customer = Map<String, dynamic>.from(o['customer'] as Map? ?? {});
    final phone = '${customer['phone'] ?? ''}'.trim();
    final address = _address(o['shipping_address'] as Map? ?? {});
    final step = _orderStep(o);
    final closed = _closed(o);
    final created = DateTime.tryParse('${o['created_at']}')?.toLocal();
    final tracking = items.map((i) => i['tracking_number']).whereType<String>().toSet();
    final couriers = items.map((i) => i['courier']).whereType<String>().toSet();
    final canShip = !closed && (step == 'pending' || step == 'packed');
    final card = B.card(B.rCard);

    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      Row(children: [
        Expanded(
          child: Text(created == null ? '' : 'Placed ${_date.format(created)}', style: const TextStyle(fontSize: 13, color: B.mute)),
        ),
        _stepBadge(step, closedOrder: closed ? o : null),
      ]),
      if (closed) ...[
        const SizedBox(height: 10),
        const AmNote('This order was cancelled or refunded. Do not ship it.', icon: Icons.block, tone: AmTone.danger),
      ],
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: card,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(
                  child: Text('${i['product_name']} × ${i['quantity']}', style: const TextStyle(fontSize: 14, color: B.ink)),
                ),
                if (items.length > 1) ...[_stepBadge('${i['fulfilment_status'] ?? 'pending'}'), const SizedBox(width: 8)],
                Text(rupees((i['total_price'] as num?)?.toDouble() ?? 0),
                    style: const TextStyle(fontSize: 14, color: B.ink, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
            ),
          const Divider(height: 8, color: B.line),
          const SizedBox(height: 4),
          Row(children: [
            const Expanded(child: Text('Total for your items', style: TextStyle(fontWeight: FontWeight.w600, color: B.ink))),
            Text(rupees((o['seller_total'] as num?)?.toDouble() ?? 0), style: const TextStyle(fontWeight: FontWeight.w700, color: B.ink)),
          ]),
          if (tracking.isNotEmpty && !canShip) ...[
            const SizedBox(height: 8),
            Text('Tracking: ${tracking.join(', ')}${couriers.isEmpty ? '' : ' (${couriers.join(', ')})'}',
                style: const TextStyle(fontSize: 13, color: B.mute)),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        decoration: card,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.location_on_outlined, size: 18, color: B.ink)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${customer['name'] ?? ''}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.ink)),
              if (address.isNotEmpty) Text(address, style: const TextStyle(fontSize: 13, height: 1.4, color: B.ink2)),
              if (phone.isNotEmpty) Text(phone, style: const TextStyle(fontSize: 13, color: B.ink2)),
            ]),
          ),
          if (phone.isNotEmpty)
            IconButton(
              tooltip: 'Call customer',
              onPressed: () => _open(Uri(scheme: 'tel', path: phone)),
              icon: const Icon(Icons.call_outlined, color: B.red, semanticLabel: 'Call customer'),
            ),
          if (address.isNotEmpty)
            IconButton(
              tooltip: 'Open address in maps',
              onPressed: () => _open(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}')),
              icon: const Icon(Icons.map_outlined, color: B.red, semanticLabel: 'Open address in maps'),
            ),
        ]),
      ),
      if (canShip) ...[
        const SizedBox(height: 16),
        AmField(label: 'Courier', controller: _courier, hint: 'e.g. Delhivery, India Post', maxLength: 100, textCapitalization: TextCapitalization.words),
        const SizedBox(height: 14),
        AmField(
          label: 'Tracking number',
          controller: _tracking,
          hint: 'e.g. 1489 2201 7731',
          maxLength: 100,
          helper: _trackingError ? null : 'The customer sees the tracking number on their order.',
          onChanged: (_) {
            if (_trackingError) setState(() => _trackingError = false);
          },
        ),
        if (_trackingError)
          const Padding(
            padding: EdgeInsets.only(left: 2, top: 6),
            child: Text('Enter the tracking number to mark it shipped', style: TextStyle(fontSize: 12, color: B.red, fontWeight: FontWeight.w500)),
          ),
      ],
    ]);
  }
}
