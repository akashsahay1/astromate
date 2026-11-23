import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../models/booking.dart';
import '../../services/api/bookings_api_service.dart';
import '../../services/service_locator.dart';
import '../../services/wallet/wallet_service.dart';
import '../wallet/wallet.dart';
import 'puja_services.dart';

/// Status chip colours shared by the customer and pandit booking cards.
class BookingStatusChip extends StatelessWidget {
  final String status;
  final String? label;
  const BookingStatusChip(this.status, {super.key, this.label});

  static Color colorFor(String s) => switch (s) {
        'pending' => const Color(0xFFB7791F),
        'assigned' => const Color(0xFF1E6FD9),
        'confirmed' => AD.astro,
        'completed' => AD.success,
        _ => AD.mutedFg, // cancelled
      };

  @override
  Widget build(BuildContext context) {
    final c = colorFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Text(label ?? '${status[0].toUpperCase()}${status.substring(1)}',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c)),
    );
  }
}

final bookingDateFormat = DateFormat('EEE, d MMM y · h:mm a');

class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key});

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  late Future<List<Booking>> _future = BookingsApi.myBookings();
  final Set<String> _busy = {};

  Future<void> _refresh() async {
    setState(() => _future = BookingsApi.myBookings());
    await _future.catchError((_) => <Booking>[]);
  }

  void _snack(String m, {bool error = false}) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? AD.primary : null));

  Future<void> _cancel(Booking b) async {
    final paid = b.paymentStatus == 'paid';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Cancel ${b.bookingId}?'),
        content: Text(paid
            ? '${b.serviceName} will be cancelled and ${rupees(b.amount)} will be refunded to your Astromate wallet straight away.'
            : '${b.serviceName} will be cancelled. Nothing was charged for it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep booking')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel booking', style: TextStyle(color: AD.primary))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy.add(b.bookingId));
    try {
      final msg = await BookingsApi.cancel(b.bookingId);
      getIt<WalletService>().loadWalletBalance();
      _snack(msg);
      await _refresh();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(b.bookingId));
    }
  }

  Future<void> _pay(Booking b) async {
    setState(() => _busy.add(b.bookingId));
    try {
      await BookingsApi.pay(b.bookingId);
      getIt<WalletService>().loadWalletBalance();
      _snack('${rupees(b.amount)} paid from your wallet');
      await _refresh();
    } on InsufficientBalance catch (e) {
      if (!mounted) return;
      final top = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Not enough balance'),
          content: Text('$e Add ${rupees(e.shortfall.ceilToDouble())} to your wallet, then tap Pay again.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add money')),
          ],
        ),
      );
      if (top == true && mounted) {
        await Navigator.push(context,
            MaterialPageRoute(builder: (_) => WalletScreen(topUpAmount: e.shortfall.ceilToDouble().clamp(10, 50000))));
      }
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(b.bookingId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AC.sheet,
      body: SafeArea(
        child: Column(children: [
          const BookingsTopBar('My bookings'),
          Expanded(
            child: RefreshIndicator(
              color: AD.offer,
              onRefresh: _refresh,
              child: FutureBuilder<List<Booking>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator(color: AD.astro));
                  }
                  if (snap.hasError) {
                    return BookingsMessage(
                        icon: Icons.wifi_off, text: snap.error.toString().replaceFirst('Exception: ', ''), action: 'Try again', onAction: _refresh);
                  }
                  final list = snap.data!;
                  if (list.isEmpty) {
                    return BookingsMessage(
                      icon: Icons.event_note,
                      text: 'No bookings yet. Book a puja, mantra jaap or price plan consultation.',
                      action: 'Browse pujas',
                      onAction: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PujaServicesScreen())),
                    );
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _card(list[i]),
                  );
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _card(Booking b) {
    final busy = _busy.contains(b.bookingId);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AD.card(radius: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(b.bookingId, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AD.mutedFg)),
          const SizedBox(width: 8),
          Text('· ${b.typeLabel}', style: const TextStyle(fontSize: 13, color: AD.mutedFg)),
          const Spacer(),
          BookingStatusChip(b.status),
        ]),
        const SizedBox(height: 8),
        Text(b.serviceName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AD.ink)),
        const SizedBox(height: 6),
        _line(Icons.event, bookingDateFormat.format(b.scheduledAt)),
        if (b.address != null) _line(Icons.location_on_outlined, b.address!),
        _line(Icons.self_improvement, '${b.type == 'consultation' ? 'Astrologer' : 'Pandit'}: ${b.assignedName ?? 'being assigned'}'),
        _line(
          Icons.account_balance_wallet_outlined,
          '${rupees(b.amount)} · ${switch (b.paymentStatus) { 'paid' => 'Paid from wallet', 'refunded' => 'Refunded to wallet', _ => 'Not paid yet' }}',
        ),
        if (b.status == 'cancelled' && b.cancelReason != null) _line(Icons.info_outline, b.cancelReason!),
        if (b.canPay || b.customerCanCancel) ...[
          const SizedBox(height: 12),
          if (busy)
            const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: AD.astro)))
          else
            Row(children: [
              if (b.canPay) ...[
                Expanded(child: AstroButton('Pay ${rupees(b.amount)}', height: 42, onPressed: () => _pay(b))),
                const SizedBox(width: 10),
              ],
              if (b.customerCanCancel)
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _cancel(b),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AD.primary,
                      side: const BorderSide(color: Color(0xFFEFC9C6)),
                      minimumSize: const Size.fromHeight(42),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
            ]),
        ],
      ]),
    );
  }

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16, color: AD.mutedFg),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5, color: AD.ink))),
        ]),
      );
}
