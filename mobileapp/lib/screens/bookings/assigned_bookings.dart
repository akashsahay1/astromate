import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../notifications/notifications.dart' show lightNotificationBell;
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/booking.dart';
import '../../services/api/bookings_api_service.dart';
import 'booking_call.dart';
import 'my_bookings.dart' show BookingStatusChip, bookingDateFormat;
import '../../common/utils/format.dart';

/// Bookings assigned to the signed-in pandit (puja / mantra jaap) or astrologer (consultation plans):
/// summary tiles, Assigned / Upcoming / Completed tabs, accept / decline / mark completed.
class AssignedBookingsView extends StatefulWidget {
  final String role; // 'pandit' | 'astrologer' (also the API prefix)
  // ponytail: [name] is unused; kept only so home.dart / pandit_home.dart still compile. Drop it with those callers.
  const AssignedBookingsView({super.key, required this.role});

  @override
  State<AssignedBookingsView> createState() => _AssignedBookingsViewState();
}

class _AssignedBookingsViewState extends State<AssignedBookingsView> {
  bool get _pandit => widget.role == 'pandit';
  static const _tabs = [('assigned', 'Assigned'), ('confirmed', 'Upcoming'), ('completed', 'Completed')];
  String _status = 'assigned';
  Map<String, dynamic>? _summary;
  late Future<List<Booking>> _future;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = BookingsApi.assignedBookings(widget.role, [_status]);
    BookingsApi.assignedSummary(widget.role)
        .then((s) {
          if (mounted) setState(() => _summary = s);
        })
        .catchError((_) {}); // tiles just stay blank; the list shows the error
  }

  Future<void> _refresh() async {
    setState(_reload);
    await _future.catchError((_) => <Booking>[]);
  }

  void _snack(String m, {bool error = false}) {
    if (mounted) showAmToast(context, m, tone: error ? AmTone.danger : AmTone.success);
  }

  int _count(String s) => ((_summary?['counts'] as Map?)?[s] as num?)?.toInt() ?? 0;

  Future<void> _act(Booking b, String action) async {
    // Busy before the dialog: a fast double tap otherwise opens two confirms and sends two PATCHes
    if (_busy.contains(b.bookingId)) return;
    setState(() => _busy.add(b.bookingId));
    try {
      await _confirmAndSend(b, action);
    } finally {
      if (mounted) setState(() => _busy.remove(b.bookingId));
    }
  }

  Future<void> _confirmAndSend(Booking b, String action) async {
    String? reason;
    if (action == 'decline') {
      reason = await _askReason(b);
      if (reason == null) return;
    } else {
      final ok = await amConfirm(
        context,
        title: switch (action) { 'accept' => 'Accept ${b.bookingId}?', 'start' => 'Start ${b.serviceName} now?', _ => 'Mark ${b.bookingId} completed?' },
        message: action == 'accept'
            ? (_pandit
                  ? 'You confirm you will perform ${b.serviceName} on ${bookingDateFormat.format(b.scheduledAt)} at the customer\'s address.'
                  : 'You confirm you will hold the ${b.serviceName} consultation with ${b.customerName} on ${bookingDateFormat.format(b.scheduledAt)}.')
            : action == 'start'
                ? 'This tells ${b.customerName} you have ${_pandit ? 'arrived and begun' : 'started'}. Reminders stop.'
                : 'Confirm that ${b.serviceName} for ${b.customerName} has been ${_pandit ? 'performed' : 'done'}.',
        confirm: switch (action) { 'accept' => 'Accept', 'start' => 'Start', _ => 'Mark completed' },
        cancel: 'Not yet',
        icon: switch (action) { 'accept' => Icons.event_available_outlined, 'start' => Icons.play_circle_outline, _ => Icons.task_alt_rounded },
      );
      if (!ok || !mounted) return;
    }
    try {
      await BookingsApi.assignedAction(widget.role, b.bookingId, action, reason: reason);
      _snack(switch (action) {
        'accept' => 'Booking accepted — it is now in Upcoming',
        'start' => 'Started — the customer can see it',
        'complete' => 'Marked completed',
        _ => 'Booking declined',
      });
      await _refresh();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<String?> _askReason(Booking b) {
    final c = TextEditingController();
    return showAmSheet<String>(
      context,
      title: 'Decline ${b.bookingId}?',
      child: (_) => StatefulBuilder(
        builder: (ctx, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('The booking goes back to our team to assign another ${widget.role}. Please tell us why.', style: const TextStyle(fontSize: 13.5, color: B.mute, height: 1.4)),
            const SizedBox(height: 12),
            AmField(label: 'Reason', controller: c, autofocus: true, maxLines: 3, maxLength: 300, onChanged: (_) => set(() {}), hint: 'e.g. Not available on this date'),
            const SizedBox(height: 16),
            AmButton('Decline', kind: AmButtonKind.danger, onPressed: c.text.trim().length < 3 ? null : () => Navigator.pop(ctx, c.text.trim())),
            const SizedBox(height: 6),
            AmButton('Keep it', kind: AmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
          ],
        ),
      ),
    // ponytail: dispose after the sheet's exit animation, which can still rebuild the field
    ).whenComplete(() => Future.delayed(const Duration(seconds: 1), c.dispose));
  }

  Future<void> _open(Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) _snack('Could not open ${uri.scheme == 'tel' ? 'the dialler' : 'maps'}', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final earnings = (_summary?['earnings'] as num?)?.toDouble();
    return RefreshIndicator(
      color: B.red,
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: SafeArea(bottom: false, child: BookingsTopBar('Assigned to you', back: Navigator.canPop(context), trailing: lightNotificationBell())),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  _pair(_tile('Earned', earnings == null ? '–' : rupees(earnings)), _tile('New', _summary == null ? '–' : '${_count('assigned')}')),
                  const SizedBox(height: 10),
                  _pair(_tile('Upcoming', _summary == null ? '–' : '${_count('confirmed')}'), _tile('Completed', _summary == null ? '–' : '${_count('completed')}')),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            sliver: SliverToBoxAdapter(
              child: AmSegmented<String>(
                options: _tabs,
                value: _status,
                onChanged: (v) => setState(() {
                  _status = v;
                  _reload();
                }),
              ),
            ),
          ),
          FutureBuilder<List<Booking>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator(color: B.red)),
                );
              }
              if (snap.hasError) {
                return SliverToBoxAdapter(
                  child: SizedBox(
                    height: 320,
                    child: BookingsMessage(icon: Icons.wifi_off, text: snap.error.toString().replaceFirst('Exception: ', ''), action: 'Try again', onAction: _refresh),
                  ),
                );
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return SliverToBoxAdapter(
                  child: SizedBox(
                    height: 320,
                    child: BookingsMessage(
                      icon: Icons.event_note,
                      text: switch (_status) {
                        'assigned' => _pandit ? 'No new bookings. Our team assigns pujas to you here.' : 'No new bookings. Our team assigns consultation plans to you here.',
                        'confirmed' => 'No upcoming bookings. Bookings you accept appear here.',
                        _ => 'No completed bookings yet.',
                      },
                      action: 'Refresh',
                      onAction: _refresh,
                    ),
                  ),
                );
              }
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                sliver: SliverList.separated(itemCount: list.length, separatorBuilder: (_, _) => const SizedBox(height: 10), itemBuilder: (_, i) => _card(list[i])),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _pair(Widget a, Widget b) => Row(children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]);

  Widget _tile(String label, String value) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: B.mute)),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink),
        ),
      ],
    ),
  );

  Widget _card(Booking b) {
    final busy = _busy.contains(b.bookingId);
    final started = !b.scheduledAt.isAfter(DateTime.now());
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: B.card(B.rCard),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('${b.bookingId} · ${b.typeLabel}', style: const TextStyle(fontSize: 11.5, color: B.mute)),
              const Spacer(),
              BookingStatusChip(
                b.status,
                label: switch (b.status) {
                  'confirmed' => 'Upcoming',
                  'assigned' => 'New',
                  _ => null,
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            b.serviceName,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: B.ink),
          ),
          Text(bookingDateFormat.format(b.scheduledAt), style: const TextStyle(fontSize: 13, color: B.mute)),
          _line(Icons.person_outline, b.customerName),
          if (b.address != null)
            _line(
              Icons.location_on_outlined,
              b.address!,
              action: _iconAction(Icons.map_outlined, 'Open address in maps', () => _open(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(b.address!)}'))),
            ),
          // No phone numbers: the expert calls the customer in the app (free, see booking_call.dart)
          if (b.status == 'assigned') _line(Icons.lock_outline, 'You can call the customer in the app after you accept'),
          if (b.status == 'confirmed')
            _line(
              Icons.lock_outline,
              'Call the customer in the app',
              action: _iconAction(Icons.call, 'Call ${b.customerName} in the app', () => startBookingCall(context, b, b.customerName)),
            ),
          if (b.notes != null) _line(Icons.sticky_note_2_outlined, b.notes!),
          const SizedBox(height: 4),
          b.paymentStatus == 'paid'
              ? Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 13, color: B.ink),
                    children: [
                      const TextSpan(text: 'You earn '),
                      TextSpan(
                        text: rupees(b.panditEarning),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const TextSpan(
                        text: ' · customer has paid',
                        style: TextStyle(color: B.mute),
                      ),
                    ],
                  ),
                )
              : const Text('Customer payment pending', style: TextStyle(fontSize: 13, color: B.warnInk)),
          if (b.status == 'assigned' || b.status == 'confirmed') ...[
            const SizedBox(height: 12),
            if (busy)
              const Center(
                child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: B.red)),
              )
            else if (b.status == 'assigned')
              Row(
                children: [
                  Expanded(
                    child: AmButton('Decline', kind: AmButtonKind.outline, small: true, onPressed: () => _act(b, 'decline')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: AmButton('Accept', small: true, icon: const Icon(Icons.check), onPressed: () => _act(b, 'accept')),
                  ),
                ],
              )
            else if (b.startedAt == null)
              AmButton(
                b.canStart ? 'Start' : 'Start opens 30 min before',
                small: true,
                icon: const Icon(Icons.play_arrow_rounded),
                onPressed: b.canStart ? () => _act(b, 'start') : null,
              )
            else
              AmButton(
                started ? 'Mark completed' : 'Mark completed after it starts',
                kind: AmButtonKind.dark,
                small: true,
                icon: const Icon(Icons.task_alt),
                onPressed: started ? () => _act(b, 'complete') : null,
              ),
          ],
        ],
      ),
    );
  }

  Widget _iconAction(IconData icon, String label, VoidCallback onTap) => IconButton(
    tooltip: label,
    visualDensity: VisualDensity.compact,
    onPressed: onTap,
    icon: Icon(icon, size: 20, color: B.red, semanticLabel: label),
  );

  Widget _line(IconData icon, String text, {Widget? action}) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 16, color: B.mute),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 13, color: B.ink2)),
        ),
        ?action,
      ],
    ),
  );
}

/// Astrologer dashboard entry: assigned consultation-plan bookings as a full screen.
class AstrologerBookingsScreen extends StatelessWidget {
  const AstrologerBookingsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: B.bg,
    body: const AssignedBookingsView(role: 'astrologer'),
  );
}

/// Pops a centred dialog over the expert's app while a booking needs them: one waiting to be accepted,
/// or one that is due and not started. Checks when the app opens or comes back, on every booking push,
/// and every 5 minutes (the server's reminder rhythm). Stays quiet over calls, chats and other screens.
class BookingPrompter extends StatefulWidget {
  final String role; // 'astrologer' | 'pandit'
  final Widget child;
  const BookingPrompter({super.key, required this.role, required this.child});

  /// Bumped by a foreground booking push so the dialog shows at once.
  static final ping = ValueNotifier<int>(0);

  @override
  State<BookingPrompter> createState() => _BookingPrompterState();
}

class _BookingPrompterState extends State<BookingPrompter> with WidgetsBindingObserver {
  Timer? _timer;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    BookingPrompter.ping.addListener(_check);
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    BookingPrompter.ping.removeListener(_check);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (_open || !mounted) return;
    final List<Booking> list;
    try {
      list = await BookingsApi.assignedBookings(widget.role, ['assigned', 'confirmed']);
    } catch (_) {
      return; // offline: the next tick tries again
    }
    // only over the expert's own home, never over a call, chat or another open screen
    if (_open || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final now = DateTime.now();
    final waiting = list.where((b) => b.status == 'assigned').firstOrNull;
    final due = list.where((b) => b.status == 'confirmed' && b.startedAt == null && !b.scheduledAt.isAfter(now)).firstOrNull;
    final b = waiting ?? due;
    if (b == null) return;
    final accept = b == waiting;
    final when = bookingDateFormat.format(b.scheduledAt);
    final late = now.difference(b.scheduledAt).inMinutes;
    _open = true;
    final ok = await showAmDialog(
      context,
      icon: accept ? Icons.notifications_active_outlined : Icons.schedule,
      tone: accept ? AmTone.warn : AmTone.danger,
      title: accept ? 'New booking waiting' : 'Have you started?',
      message: accept
          ? '${b.serviceName} on $when for ${b.customerName}. Please accept it, or open Bookings to decline.'
          : '${b.serviceName} for ${b.customerName} was due at $when${late > 0 ? ' ($late min ago)' : ''}. '
              'Tap Start when you begin. You can call the customer in the app from Bookings.',
      primary: accept ? 'Accept' : 'Start now',
      secondary: 'Not now',
      dismissible: false,
    );
    _open = false;
    if (ok != true || !mounted) return;
    try {
      await BookingsApi.assignedAction(widget.role, b.bookingId, accept ? 'accept' : 'start');
      if (mounted) showAmToast(context, accept ? 'Booking accepted' : 'Started — the customer can see it', tone: AmTone.success);
    } catch (e) {
      if (mounted) showAmToast(context, e.toString().replaceFirst('Exception: ', ''), tone: AmTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
