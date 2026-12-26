import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/booking.dart';
import '../../services/api/bookings_api_service.dart';
import '../../services/service_locator.dart';
import '../../services/wallet/wallet_service.dart';
import '../wallet/wallet.dart';
import 'booking_call.dart';
import 'puja_services.dart';
import '../../common/utils/format.dart';

/// Status badge shared by the customer and pandit booking cards.
class BookingStatusChip extends StatelessWidget {
  final String status;
  final String? label;
  const BookingStatusChip(this.status, {super.key, this.label});

  static AmTone toneFor(String s) => switch (s) {
        'pending' => AmTone.warn,
        'assigned' => AmTone.dark, // was blue
        'confirmed' || 'completed' => AmTone.success,
        'cancelled' => AmTone.danger,
        _ => AmTone.neutral,
      };

  @override
  Widget build(BuildContext context) =>
      AmBadge(label ?? '${status[0].toUpperCase()}${status.substring(1)}', tone: toneFor(status));
}

final bookingDateFormat = DateFormat('EEE, d MMM y · h:mm a');

class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key});

  /// Route name used when the puja catalogue opens this screen, so "Browse pujas" goes back instead of stacking a second catalogue.
  static const fromCatalogue = 'my-bookings-from-catalogue';

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  late Future<List<Booking>> _future = BookingsApi.myBookings();
  final Set<String> _busy = {};
  bool _past = false;

  // Open bookings whose time has passed are Past too, not Upcoming
  static bool _isPast(Booking b) => b.status == 'completed' || b.status == 'cancelled' || b.scheduledAt.isBefore(DateTime.now());

  Future<void> _refresh() async {
    setState(() => _future = BookingsApi.myBookings());
    await _future.catchError((_) => <Booking>[]);
  }

  void _snack(String m, {bool error = false, bool ok = false}) {
    if (mounted) showAmToast(context, m, tone: error ? AmTone.danger : (ok ? AmTone.success : AmTone.neutral));
  }

  Future<void> _cancel(Booking b) async {
    final paid = b.paymentStatus == 'paid';
    final ok = await amConfirm(
      context,
      title: 'Cancel ${b.bookingId}?',
      message: paid
          ? '${b.serviceName} will be cancelled and ${rupees(b.amount)} will be refunded to your Astromate wallet straight away.'
          : '${b.serviceName} will be cancelled. Nothing was charged for it.',
      confirm: 'Cancel booking',
      cancel: 'Keep booking',
      destructive: true,
      icon: Icons.event_busy_outlined,
    );
    if (!ok || !mounted) return;
    setState(() => _busy.add(b.bookingId));
    try {
      final msg = await BookingsApi.cancel(b.bookingId);
      getIt<WalletService>().loadWalletBalance();
      _snack(msg, ok: true);
      await _refresh();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(b.bookingId));
    }
  }

  /// Customer reports lateness / a no-show; the team calls them and can cancel + refund.
  Future<void> _report(Booking b) async {
    final c = TextEditingController();
    var reason = 'late';
    final send = await showAmSheet<bool>(
      context,
      title: 'Report a problem',
      child: (_) => StatefulBuilder(
        builder: (ctx, set) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Tell us what happened with ${b.serviceName}. If they didn\'t come, our team confirms it and refunds you to your wallet.',
              style: const TextStyle(fontSize: 13.5, color: B.mute, height: 1.4)),
          const SizedBox(height: 12),
          AmSegmented<String>(options: const [('late', 'Running late'), ('no_show', "Didn't come"), ('other', 'Other')], value: reason, onChanged: (v) => set(() => reason = v)),
          const SizedBox(height: 12),
          AmField(label: 'Details (optional)', controller: c, maxLines: 3, maxLength: 500, hint: 'e.g. Phone switched off, not reachable'),
          const SizedBox(height: 16),
          AmButton('Send report', kind: AmButtonKind.danger, onPressed: () => Navigator.pop(ctx, true)),
          const SizedBox(height: 6),
          AmButton('Not now', kind: AmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
        ]),
      ),
    );
    final message = c.text.trim();
    Future.delayed(const Duration(seconds: 1), c.dispose); // after the sheet's exit animation
    if (send != true || !mounted) return;
    setState(() => _busy.add(b.bookingId));
    try {
      _snack(await BookingsApi.report(b.bookingId, reason, message), ok: true);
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
      _snack('${rupees(b.amount)} paid from your wallet', ok: true);
      await _refresh();
    } on InsufficientBalance catch (e) {
      if (!mounted) return;
      final top = await showAmDialog(
        context,
        icon: Icons.account_balance_wallet_outlined,
        tone: AmTone.warn,
        title: 'Not enough balance',
        message: '$e Add ${rupees(e.shortfall.ceilToDouble())} to your wallet, then tap Pay again.',
        primary: 'Add money',
        secondary: 'Not now',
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
      backgroundColor: B.bg,
      body: SafeArea(
        child: Column(children: [
          const BookingsTopBar('My bookings'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: AmSegmented<bool>(options: const [(false, 'Upcoming'), (true, 'Past')], value: _past, onChanged: (v) => setState(() => _past = v)),
          ),
          Expanded(
            child: RefreshIndicator(
              color: B.red,
              onRefresh: _refresh,
              child: FutureBuilder<List<Booking>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator(color: B.red));
                  }
                  if (snap.hasError) {
                    return BookingsMessage(
                        icon: Icons.wifi_off, text: snap.error.toString().replaceFirst('Exception: ', ''), action: 'Try again', onAction: _refresh);
                  }
                  final all = snap.data!;
                  final list = all.where((b) => _isPast(b) == _past).toList();
                  if (all.isNotEmpty && list.isEmpty) {
                    return BookingsMessage(icon: Icons.event_note, text: _past ? 'No past bookings yet.' : 'No upcoming bookings.', action: 'Refresh', onAction: _refresh);
                  }
                  if (list.isEmpty) {
                    return BookingsMessage(
                      icon: Icons.event_note,
                      text: 'No bookings yet. Book a puja, mantra jaap or price plan consultation.',
                      action: 'Browse pujas',
                      onAction: () => ModalRoute.of(context)?.settings.name == MyBookingsScreen.fromCatalogue
                          ? Navigator.pop(context)
                          : Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PujaServicesScreen())),
                    );
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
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
      padding: const EdgeInsets.all(14),
      decoration: B.card(B.rCard),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('${b.bookingId} · ${b.typeLabel}', style: const TextStyle(fontSize: 11.5, color: B.mute, fontFeatures: [FontFeature.tabularFigures()])),
          const Spacer(),
          BookingStatusChip(b.status),
        ]),
        const SizedBox(height: 4),
        Text(b.serviceName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink)),
        Text(bookingDateFormat.format(b.scheduledAt), style: const TextStyle(fontSize: 13, color: B.mute)),
        if (b.address != null) _line(Icons.location_on_outlined, b.address!),
        // username only (assigned_username from the server)
        _line(Icons.person_outline, b.assignedName ?? (b.type == 'consultation' ? 'Assigning an astrologer' : 'Assigning a pandit')),
        _line(
          Icons.account_balance_wallet_outlined,
          '${rupees(b.amount)} · ${switch (b.paymentStatus) { 'paid' => 'Paid from wallet', 'refunded' => 'Refunded to wallet', _ => 'Not paid yet' }}',
        ),
        if (b.status == 'cancelled' && b.cancelReason != null) _line(Icons.info_outline, b.cancelReason!),
        if (b.startedAt != null && b.status == 'confirmed') _line(Icons.play_circle_outline, 'Started at ${DateFormat('h:mm a').format(b.startedAt!)}'),
        if (b.issueStatus == 'open') ...[
          const SizedBox(height: 10),
          const AmNote('You reported a problem. Our team will contact you shortly.', icon: Icons.support_agent),
        ] else if (b.isLate) ...[
          const SizedBox(height: 10),
          AmNote("${b.assignedName ?? (b.type == 'consultation' ? 'Your astrologer' : 'Your pandit')} hasn't started yet. You can call them, or tell us."),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: AmButton('Call in app', kind: AmButtonKind.outline, small: true, icon: const Icon(Icons.call),
                onPressed: () => startBookingCall(context, b, b.assignedName ?? (b.type == 'consultation' ? 'your astrologer' : 'your pandit')))),
            if (b.canReport) ...[
              const SizedBox(width: 10),
              Expanded(child: AmButton('Report issue', kind: AmButtonKind.danger, small: true, icon: const Icon(Icons.flag_outlined), onPressed: busy ? null : () => _report(b))),
            ],
          ]),
          const SizedBox(height: 8),
          const Row(children: [
            Icon(Icons.lock_outline, size: 13, color: B.mute),
            SizedBox(width: 6),
            Expanded(child: Text('Free call through Astromate. Your number stays private.', style: TextStyle(fontSize: 11.5, color: B.mute))),
          ]),
        ],
        if (b.canPay || b.customerCanCancel) ...[
          const SizedBox(height: 12),
          if (busy)
            const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: B.red)))
          else
            Row(children: [
              if (b.customerCanCancel) Expanded(child: AmButton('Cancel', kind: AmButtonKind.danger, small: true, onPressed: () => _cancel(b))),
              if (b.canPay && b.customerCanCancel) const SizedBox(width: 10),
              if (b.canPay) Expanded(child: AmButton('Pay ${rupees(b.amount)}', small: true, onPressed: () => _pay(b))),
            ]),
        ],
      ]),
    );
  }

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16, color: B.mute),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, color: B.ink2))),
        ]),
      );
}
