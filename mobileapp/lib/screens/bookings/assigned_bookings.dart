import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/design/account_widgets.dart';
import '../../common/design/astro_design.dart';
import '../../models/booking.dart';
import '../../services/api/bookings_api_service.dart';
import 'my_bookings.dart' show BookingStatusChip, bookingDateFormat;
import 'puja_services.dart' show BookingsMessage, rupees;

/// Red rounded header used by the pandit app and the assigned-bookings screen (back button when pushed).
class ExpertHeader extends StatelessWidget {
  final String? name;
  final String subtitle;
  const ExpertHeader({super.key, required this.name, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final first = (name ?? '').split(' ').first;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 22),
      decoration: const BoxDecoration(gradient: AD.offerGradient, borderRadius: BorderRadius.vertical(bottom: Radius.circular(24))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (Navigator.canPop(context))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.maybePop(context),
              child: const Icon(Icons.arrow_back, color: AD.white, semanticLabel: 'Back'),
            ),
          ),
        Text(first.isEmpty ? 'Namaste' : 'Namaste, $first', style: const TextStyle(color: AD.white, fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(subtitle, style: TextStyle(color: AD.white.withValues(alpha: 0.85), fontSize: 13)),
      ]),
    );
  }
}


/// Bookings assigned to the signed-in pandit (puja / mantra jaap) or astrologer (consultation plans):
/// summary tiles, Assigned / Upcoming / Completed tabs, accept / decline / mark completed.
class AssignedBookingsView extends StatefulWidget {
  final String name;
  final String role; // 'pandit' | 'astrologer' (also the API prefix)
  const AssignedBookingsView({super.key, required this.name, required this.role});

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
    BookingsApi.assignedSummary(widget.role).then((s) {
      if (mounted) setState(() => _summary = s);
    }).catchError((_) {}); // tiles just stay blank; the list shows the error
  }

  Future<void> _refresh() async {
    setState(_reload);
    await _future.catchError((_) => <Booking>[]);
  }

  void _snack(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? AD.primary : null));

  int _count(String s) => ((_summary?['counts'] as Map?)?[s] as num?)?.toInt() ?? 0;

  Future<void> _act(Booking b, String action) async {
    String? reason;
    if (action == 'decline') {
      reason = await _askReason(b);
      if (reason == null) return;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(action == 'accept' ? 'Accept ${b.bookingId}?' : 'Mark ${b.bookingId} completed?'),
          content: Text(action == 'accept'
              ? (_pandit
                  ? 'You confirm you will perform ${b.serviceName} on ${bookingDateFormat.format(b.scheduledAt)} at the customer\'s address.'
                  : 'You confirm you will hold the ${b.serviceName} consultation with ${b.customerName} on ${bookingDateFormat.format(b.scheduledAt)}.')
              : 'Confirm that ${b.serviceName} for ${b.customerName} has been ${_pandit ? 'performed' : 'done'}.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not yet')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(action == 'accept' ? 'Accept' : 'Mark completed')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy.add(b.bookingId));
    try {
      await BookingsApi.assignedAction(widget.role, b.bookingId, action, reason: reason);
      _snack(switch (action) { 'accept' => 'Booking accepted — it is now in Upcoming', 'complete' => 'Marked completed', _ => 'Booking declined' });
      await _refresh();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(b.bookingId));
    }
  }

  Future<String?> _askReason(Booking b) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Decline ${b.bookingId}?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('The booking goes back to our team to assign another ${widget.role}. Please tell us why.'),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              autofocus: true,
              maxLines: 3,
              maxLength: 300,
              onChanged: (_) => set(() {}),
              decoration: AC.input(hint: 'e.g. Not available on this date'),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Keep it')),
            TextButton(
              onPressed: c.text.trim().length < 3 ? null : () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('Decline', style: TextStyle(color: AD.primary)),
            ),
          ],
        ),
      ),
    ).whenComplete(c.dispose);
  }

  Future<void> _open(Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) _snack('Could not open ${uri.scheme == 'tel' ? 'the dialler' : 'maps'}', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final earnings = (_summary?['earnings'] as num?)?.toDouble();
    return RefreshIndicator(
      color: AD.offer,
      onRefresh: _refresh,
      child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
        SliverToBoxAdapter(child: ExpertHeader(name: widget.name, subtitle: _pandit ? 'Your puja and mantra jaap bookings' : 'Your consultation plan bookings')),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          sliver: SliverToBoxAdapter(
            child: Wrap(spacing: 10, runSpacing: 10, children: [
              _tile('New', _summary == null ? '–' : '${_count('assigned')}', Icons.inbox_outlined),
              _tile('Upcoming', _summary == null ? '–' : '${_count('confirmed')}', Icons.event_available),
              _tile('Completed', _summary == null ? '–' : '${_count('completed')}', Icons.task_alt),
              _tile('Earned', earnings == null ? '–' : rupees(earnings), Icons.currency_rupee),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          sliver: SliverToBoxAdapter(
            child: AccountSegments(
              options: [for (final t in _tabs) t.$1],
              labels: [for (final t in _tabs) t.$2],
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
              return const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator(color: AD.astro)));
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

  Widget _tile(String label, String value, IconData icon) => Builder(
        builder: (context) {
          return Container(
            width: (MediaQuery.of(context).size.width - 32 - 10) / 2, // two per row
            padding: const EdgeInsets.all(14),
            decoration: AD.card(radius: 16),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: AD.muted, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: AD.astro, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AD.astro)),
                  Text(label, style: const TextStyle(fontSize: 12, color: AD.mutedFg)),
                ]),
              ),
            ]),
          );
        },
      );

  Widget _card(Booking b) {
    final busy = _busy.contains(b.bookingId);
    final started = !b.scheduledAt.isAfter(DateTime.now());
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AD.card(radius: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('${b.bookingId} · ${b.typeLabel}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AD.mutedFg)),
          const Spacer(),
          BookingStatusChip(b.status, label: b.status == 'confirmed' ? 'Upcoming' : null),
        ]),
        const SizedBox(height: 8),
        Text(b.serviceName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AD.ink)),
        const SizedBox(height: 6),
        _line(Icons.event, bookingDateFormat.format(b.scheduledAt)),
        _line(Icons.person_outline, b.customerName),
        if (b.address != null)
          _line(Icons.location_on_outlined, b.address!,
              action: _iconAction(Icons.map_outlined, 'Open address in maps',
                  () => _open(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(b.address!)}')))),
        if (b.customerPhone.isNotEmpty && b.status != 'completed')
          _line(Icons.phone_outlined, b.customerPhone,
              action: _iconAction(Icons.call, 'Call ${b.customerName}', () => _open(Uri(scheme: 'tel', path: b.customerPhone)))),
        if (b.notes != null) _line(Icons.sticky_note_2_outlined, b.notes!),
        _line(Icons.currency_rupee, b.paymentStatus == 'paid' ? 'You earn ${rupees(b.panditEarning)} · customer has paid' : 'Customer payment pending'),
        if (b.status == 'assigned' || b.status == 'confirmed') ...[
          const SizedBox(height: 12),
          if (busy)
            const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: AD.astro)))
          else if (b.status == 'assigned')
            Row(children: [
              Expanded(child: AstroButton('Accept', icon: Icons.check, height: 42, onPressed: () => _act(b, 'accept'))),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _act(b, 'decline'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AD.primary,
                    side: const BorderSide(color: Color(0xFFEFC9C6)),
                    minimumSize: const Size.fromHeight(42),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Decline', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ])
          else
            AstroButton(started ? 'Mark completed' : 'Mark completed after it starts', icon: Icons.task_alt, height: 42,
                color: AD.success, onPressed: started ? () => _act(b, 'complete') : null),
        ],
      ]),
    );
  }

  Widget _iconAction(IconData icon, String label, VoidCallback onTap) => IconButton(
        tooltip: label,
        visualDensity: VisualDensity.compact,
        onPressed: onTap,
        icon: Icon(icon, size: 20, color: AD.astro, semanticLabel: label),
      );

  Widget _line(IconData icon, String text, {Widget? action}) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Icon(icon, size: 16, color: AD.mutedFg),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5, color: AD.ink))),
          ?action,
        ]),
      );
}


/// Astrologer dashboard entry: assigned consultation-plan bookings as a full screen.
class AstrologerBookingsScreen extends StatelessWidget {
  final String name;
  const AstrologerBookingsScreen({super.key, required this.name});

  @override
  Widget build(BuildContext context) =>
      Scaffold(backgroundColor: AC.sheet, body: AssignedBookingsView(name: name, role: 'astrologer'));
}
