import 'package:material_ui/material_ui.dart';
import 'package:confetti/confetti.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../models/order.dart';

class OrderSuccessScreen extends StatefulWidget {
  final Order order;
  /// false when the payment went through but our server couldn't verify it yet: don't claim "confirmed"
  final bool confirmed;

  const OrderSuccessScreen({
    super.key,
    required this.order,
    this.confirmed = true,
  });

  @override
  State<OrderSuccessScreen> createState() => _OrderSuccessScreenState();
}

class _OrderSuccessScreenState extends State<OrderSuccessScreen> {
  late ConfettiController _confettiController;

  @override
  void initState() {
    super.initState();
    _confettiController = ConfettiController(duration: const Duration(seconds: 2));

    // Start confetti animation after a short delay
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted && widget.confirmed) {
        _confettiController.play();
      }
    });
  }

  @override
  void dispose() {
    _confettiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    // Back goes home, not to the emptied cart or the finished checkout
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.popUntil(context, (route) => route.isFirst);
      },
      child: Scaffold(
      backgroundColor: B.bg,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                      child: Column(
                        children: [
                          Container(
                            width: 96,
                            height: 96,
                            decoration: const BoxDecoration(color: B.success50, shape: BoxShape.circle),
                            child: const Icon(Icons.check_rounded, size: 48, color: B.success),
                          ),
                          const SizedBox(height: 14),
                          const Text('Order placed', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: B.ink)),
                          const SizedBox(height: 8),
                          Text.rich(
                            TextSpan(children: [
                              const TextSpan(text: 'Order '),
                              if (o.orderNumber != null)
                                TextSpan(text: '${o.orderNumber} ', style: const TextStyle(fontWeight: FontWeight.w700, color: B.ink)),
                              TextSpan(text: widget.confirmed
                                  ? "is confirmed. We'll notify you when it ships."
                                  : 'is being confirmed. Your payment was received; contact support with this number if it stays pending.'),
                            ]),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 14, color: B.mute, height: 1.45),
                          ),
                          const SizedBox(height: 18),
                          _ticket([
                            ('Total', '${o.formattedTotal} via ${o.paymentMethodDisplayName}'),
                            ('Payment', o.paymentStatusDisplayName),
                            ('Deliver to', o.shippingAddress.shortAddress),
                            if (o.trackingNumber != null) ('Tracking', o.trackingNumber!),
                            if (o.paymentId != null) ('Payment ID', o.paymentId!),
                          ]),
                        ],
                      ),
                    ),
                  ),
                ),
                AmDock(children: [
                  AmButton('Track order', onPressed: () {
                    Navigator.pushNamedAndRemoveUntil(context, '/orders', (route) => route.isFirst); // home isn't registered as '/home', so withName removed everything
                  }),
                  const SizedBox(height: 8),
                  AmButton('Continue shopping', kind: AmButtonKind.outline, onPressed: () {
                    Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
                  }),
                ]),
              ],
            ),
          ),

          // Confetti animation
          Align(
            alignment: Alignment.topCenter,
            child: ConfettiWidget(
              confettiController: _confettiController,
              blastDirection: 3.14159 / 2, // downwards
              blastDirectionality: BlastDirectionality.explosive,
              particleDrag: 0.05,
              emissionFrequency: 0.05,
              numberOfParticles: 50,
              gravity: 0.05,
              shouldLoop: false,
              colors: const [B.yellow, B.red, B.yellow600, B.success, Colors.white],
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _ticket(List<(String, String)> rows) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: B.card(B.rCard),
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: B.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rows[i].$1, style: const TextStyle(fontSize: 13, color: B.mute)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(rows[i].$2,
                      textAlign: TextAlign.right,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.ink)),
                ),
              ]),
            ),
          ],
        ]),
      );
}
