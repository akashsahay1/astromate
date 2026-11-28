import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../models/order.dart';
import '../../services/service_locator.dart';
import '../../services/api/orders_api_service.dart';
import '../../services/local/local_storage_service.dart';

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
  late final OrdersApiService _ordersApiService;
  late final LocalStorageService _localStorage;
  bool _isUpdating = false;
  
  @override
  void initState() {
    super.initState();
    _ordersApiService = getIt<OrdersApiService>();
    _localStorage = getIt<LocalStorageService>();
  }

  Future<void> _cancelOrder() async {
    if (!widget.order.canBeCancelled) {
      showAmToast(context, 'This order cannot be cancelled', tone: AmTone.danger);
      return;
    }

    final result = await amConfirm(
      context,
      title: 'Cancel this order?',
      message: 'Order #${widget.order.orderNumber} will be cancelled.',
      confirm: 'Yes, cancel',
      cancel: 'Keep order',
      destructive: true,
      icon: Icons.close_rounded,
    );

    if (result) {
      setState(() {
        _isUpdating = true;
      });

      try {
        // Call API to cancel order
        final userId = _localStorage.getString('user_id') ?? (throw StateError('Please sign in again'));
        final result = await _ordersApiService.cancelOrder(
          orderId: widget.order.id ?? '',
          userId: userId,
          reason: 'Cancelled by customer',
        );
        
        if (!result['success']) {
          throw Exception(result['error'] ?? 'Failed to cancel order');
        }
        
        if (mounted) {
          showAmToast(context, 'Order cancelled successfully', tone: AmTone.success);
          Navigator.pop(context); // Return to orders list
        }
      } catch (e) {
        if (mounted) {
          showAmToast(context, 'Could not cancel this order. Please try again.', tone: AmTone.danger);
        }
      } finally {
        if (mounted) {
          setState(() {
            _isUpdating = false;
          });
        }
      }
    }
  }

  void _copyTrackingNumber() {
    if (widget.order.trackingNumber != null) {
      Clipboard.setData(ClipboardData(text: widget.order.trackingNumber!));
      showAmToast(context, 'Tracking number copied', tone: AmTone.success, duration: const Duration(seconds: 2));
    }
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
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: B.ink),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _card(_buildTimeline()),
          const SizedBox(height: 12),
          _card(_buildItemsAndTotal()),
          const SizedBox(height: 12),
          _card(_buildDeliveryAddress()),
          const SizedBox(height: 12),
          _card(_buildPaymentInfo()),
          if (o.notes != null) ...[
            const SizedBox(height: 12),
            AmNote(o.notes!, icon: Icons.sticky_note_2_outlined, tone: AmTone.neutral),
          ],
          if (o.canBeCancelled) ...[
            const SizedBox(height: 16),
            AmButton('Cancel order', kind: AmButtonKind.danger, loading: _isUpdating, onPressed: _isUpdating ? null : _cancelOrder),
          ],
        ],
      ),
    );
  }

  Widget _card(Widget child) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
        child: child,
      );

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
      ('Delivered', d != null ? '${d.day}/${d.month}/${d.year}' : 'Expected ${o.formattedDeliveryDate}'),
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
                onPressed: _copyTrackingNumber,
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
      for (var i = 0; i < o.items.length; i++)
        _kv('${o.items[i].productName} × ${o.items[i].quantity}', o.items[i].formattedTotalPrice, top: i > 0),
      _kv('Subtotal', o.formattedSubtotal),
      _kv('Shipping', o.formattedShipping),
      _kv('GST (18%)', o.formattedTax),
      _kv('Total', o.formattedTotal, bold: true),
    ]);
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
