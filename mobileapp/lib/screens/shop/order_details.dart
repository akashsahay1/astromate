import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../models/order.dart';
import '../../services/service_locator.dart';
import '../../services/api/orders_api_service.dart';
import '../../services/wallet/wallet_service.dart';
import '../../common/utils/format.dart' show rupees;

/// Shared cancel flow (orders list and order details): asks for a reason, cancels on the server and
/// says what happens to the money. Returns true when the order was cancelled.
Future<bool> cancelOrderFlow(BuildContext context, Order order) async {
  final reason = await showAmSheet<String>(context, title: 'Cancel order #${order.orderNumber ?? ''}?', child: (_) => const _CancelOrderSheet());
  if (reason == null || !context.mounted) return false;
  showAmLoading(context, 'Cancelling your order…'); // also blocks a second tap
  final r = await getIt<OrdersApiService>().cancelOrder(orderId: order.id ?? '', reason: reason);
  if (!context.mounted) return r['success'] == true;
  hideAmLoading(context);
  if (r['success'] != true) {
    showAmToast(context, r['error'] ?? 'Could not cancel this order. Please try again.', tone: AmTone.danger);
    return false;
  }
  final refunded = (r['refunded_to_wallet'] as num?) ?? 0;
  if (refunded > 0) WalletService.instance.loadWalletBalance();
  showAmToast(
    context,
    refunded > 0
        ? 'Order cancelled. ${rupees(refunded)} is back in your wallet.'
        : order.paymentStatus == PaymentStatus.completed
            ? 'Order cancelled. Your refund is on its way.'
            : 'Order cancelled',
    tone: AmTone.success,
  );
  return true;
}

class OrderDetailsScreen extends StatefulWidget {
  final Order order;

  const OrderDetailsScreen({
    super.key,
    required this.order,
  });

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen> {
  Future<void> _cancelOrder() async {
    // true tells the orders list to reload
    if (await cancelOrderFlow(context, widget.order) && mounted) Navigator.pop(context, true);
  }

  void _copyTrackingNumber(String tracking) {
    Clipboard.setData(ClipboardData(text: tracking));
    showAmToast(context, 'Tracking number copied', tone: AmTone.success, duration: const Duration(seconds: 2));
  }

  void _copyPaymentId() {
    if (widget.order.paymentId != null) {
      Clipboard.setData(ClipboardData(text: widget.order.paymentId!));
      showAmToast(context, 'Payment ID copied', tone: AmTone.success, duration: const Duration(seconds: 2));
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: Text(o.orderNumber ?? 'Order', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: B.ink)),
        centerTitle: true,
        backgroundColor: B.bg,
        surfaceTintColor: B.bg,
        foregroundColor: B.ink,
        elevation: 0,
        leading: IconButton(tooltip: 'Back',
          icon: const Icon(Icons.chevron_left, size: 28, color: B.ink),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          AmCard(child: _buildTimeline()),
          const SizedBox(height: 12),
          AmCard(child: _buildItemsAndTotal()),
          const SizedBox(height: 12),
          AmCard(child: _buildDeliveryAddress()),
          const SizedBox(height: 12),
          AmCard(child: _buildPaymentInfo()),
          if (o.notes != null) ...[
            const SizedBox(height: 12),
            AmNote(o.notes!, icon: Icons.sticky_note_2_outlined, tone: AmTone.neutral),
          ],
          if (o.canBeCancelled) ...[
            const SizedBox(height: 16),
            AmButton('Cancel order', kind: AmButtonKind.danger, onPressed: _cancelOrder),
          ],
        ],
      ),
    );
  }

  static const _title = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: B.ink);

  Widget _buildTimeline() {
    final o = widget.order;
    if (o.isCancelled || o.status == OrderStatus.refunded) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('Order status', style: _title)),
          AmBadge(o.statusDisplayName, tone: AmTone.danger),
        ]),
        const SizedBox(height: 8),
        Text('Placed on ${o.formattedOrderDate}', style: const TextStyle(fontSize: 12.5, color: B.mute)),
      ]);
    }
    final reached = switch (o.status) {
      OrderStatus.pending => 0,
      OrderStatus.confirmed || OrderStatus.processing => 1,
      OrderStatus.shipped || OrderStatus.outForDelivery => 2,
      _ => 3,
    };
    final d = o.deliveredDate;
    final steps = [
      ('Ordered', o.formattedOrderDate),
      ('Packed', reached >= 1 ? 'Done' : 'Pending'),
      (o.status == OrderStatus.outForDelivery ? 'Out for delivery' : 'Shipped',
          o.trackingNumber != null ? 'Tracking ${o.trackingNumber}' : (reached >= 2 ? 'Done' : 'Pending')),
      ('Delivered', d != null ? '${d.day}/${d.month}/${d.year}' : (reached >= 3 ? 'Done' : 'Pending')),
    ];
    return Column(children: [
      for (var k = 0; k < steps.length; k++)
        Padding(
          padding: EdgeInsets.only(bottom: k < steps.length - 1 ? 10 : 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: k <= reached ? B.success : null,
                border: k <= reached ? null : Border.all(color: B.line, width: 2),
              ),
              child: k <= reached ? const Icon(Icons.check, size: 13, color: Colors.white) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(steps[k].$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.ink)),
                Text(steps[k].$2, style: const TextStyle(fontSize: 11.5, color: B.mute)),
              ]),
            ),
            if (k == 2 && o.trackingNumber != null)
              IconButton(
                icon: const Icon(Icons.copy, size: 16, color: B.mute),
                onPressed: () => _copyTrackingNumber(o.trackingNumber!),
                tooltip: 'Copy tracking number',
                visualDensity: VisualDensity.compact,
              ),
          ]),
        ),
    ]);
  }

  Widget _buildItemsAndTotal() {
    final o = widget.order;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < o.items.length; i++) ...[
        _kv('${o.items[i].productName} × ${o.items[i].quantity}', o.items[i].formattedTotalPrice, top: i > 0),
        if (o.items[i].fulfilmentStatus != null) _itemShipping(o.items[i]),
      ],
      _kv('Subtotal', o.formattedSubtotal),
      _kv('Shipping', o.formattedShipping),
      if (o.gstMode == 'exclusive') _kv('GST (${(o.gstRate ?? 18).round()}%)', o.formattedTax),
      if (o.gstMode == 'wallet') _kv('GST', 'Paid at wallet recharge'),
      _kv('Total', o.formattedTotal, bold: true),
      // older orders: GST inside the total, at the rate saved with the order
      if (o.gstMode == null)
        _kv(o.totalAmount > o.taxAmount ? 'Includes GST (${(o.taxAmount / (o.totalAmount - o.taxAmount) * 100).round()}%)' : 'Includes GST', o.formattedTax),
    ]);
  }

  /// A seller-fulfilled item ships on its own: its status and the tracking the seller entered.
  Widget _itemShipping(OrderItem item) {
    final status = item.fulfilmentStatus!;
    final tracking = item.trackingNumber;
    final text = '${status[0].toUpperCase()}${status.substring(1)}'
        '${tracking != null ? ' · ${item.courier ?? 'Tracking'} $tracking' : ''}';
    return InkWell(
      onTap: tracking == null ? null : () => _copyTrackingNumber(tracking),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          const Icon(Icons.local_shipping_outlined, size: 14, color: B.mute),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 11.5, color: B.mute))),
          if (tracking != null) const Icon(Icons.copy, size: 13, color: B.mute),
        ]),
      ),
    );
  }

  Widget _kv(String k, String v, {bool bold = false, bool top = true}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(border: top ? const Border(top: BorderSide(color: B.line, width: 0.8)) : null),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text(k, style: TextStyle(fontSize: 13, color: bold ? B.ink : B.mute, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
          ),
          const SizedBox(width: 10),
          Text(v, style: TextStyle(fontSize: 13, color: B.ink, fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        ]),
      );

  Widget _buildDeliveryAddress() {
    final a = widget.order.shippingAddress;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.location_on_outlined, size: 18, color: B.mute),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${a.addressTypeDisplayName} · ${a.fullName}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.ink)),
          const SizedBox(height: 2),
          Text('${a.fullAddress} · ${a.phoneNumber}', style: const TextStyle(fontSize: 12.5, color: B.mute, height: 1.4)),
        ]),
      ),
    ]);
  }

  Widget _buildPaymentInfo() {
    final o = widget.order;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Payment', style: _title),
      const SizedBox(height: 4),
      _kv('Method', o.paymentMethodDisplayName, top: false),
      _kv('Status', o.paymentStatusDisplayName),
      if (o.paymentId != null)
        InkWell(
          onTap: _copyPaymentId,
          child: Row(children: [
            Expanded(child: _kv('Payment ID', o.paymentId!)),
            const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.copy, size: 14, color: B.mute)),
          ]),
        ),
    ]);
  }
}

class _CancelOrderSheet extends StatefulWidget {
  const _CancelOrderSheet();

  @override
  State<_CancelOrderSheet> createState() => _CancelOrderSheetState();
}

class _CancelOrderSheetState extends State<_CancelOrderSheet> {
  final TextEditingController _reasonController = TextEditingController();
  String _selectedReason = '';
  static const _other = 'Other';

  final List<String> _commonReasons = const [
    'Changed my mind',
    'Found a better price',
    'Ordered by mistake',
    'Product no longer needed',
    'Delivery taking too long',
    _other,
  ];

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  String get _reason => _selectedReason == _other ? _reasonController.text.trim() : _selectedReason;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Why are you cancelling?', style: TextStyle(color: B.mute, fontSize: 13.5)),
        const SizedBox(height: 10),
        AmChips(
          options: _commonReasons,
          selected: {if (_selectedReason.isNotEmpty) _selectedReason},
          onToggle: (r) => setState(() => _selectedReason = r),
        ),
        if (_selectedReason == _other) ...[
          const SizedBox(height: 14),
          AmField(
            label: 'Your reason',
            controller: _reasonController,
            hint: 'Tell us why',
            maxLines: 2,
            onChanged: (_) => setState(() {}),
          ),
        ],
        const SizedBox(height: 20),
        AmButton(
          'Yes, cancel order',
          kind: AmButtonKind.danger,
          onPressed: _reason.isEmpty
              ? null
              : () => Navigator.of(context).pop(_reason),
        ),
        const SizedBox(height: 6),
        AmButton('Keep order', kind: AmButtonKind.text, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
