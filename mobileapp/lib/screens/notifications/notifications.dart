import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/service_locator.dart';
import '../../services/notifications/notification_service.dart';

/// In-app notification list (GET /notifications). Opening it marks everything read.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      // shared Dio: base URL, Bearer token and timeouts
      final dio = getIt<Dio>();
      final body = (await dio.get('/notifications', queryParameters: {'limit': 50})).data;
      if (body['success'] != true) throw Exception('bad response');
      if (!mounted) return;
      setState(() => _items = ((body['data']?['notifications'] as List?) ?? []).cast<Map<String, dynamic>>());
      if (_items.any((n) => n['is_read'] != true)) dio.put('/notifications', data: {'mark_all_read': true}).ignore();
      NotificationService.unread.value = 0;
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _when(dynamic v) {
    final d = DateTime.tryParse('$v')?.toLocal();
    if (d == null) return '';
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    return DateFormat('h:mm a').format(d);
  }

  /// Day header: Today / Yesterday / 26 Nov.
  String _day(dynamic v) {
    final d = DateTime.tryParse('$v')?.toLocal();
    if (d == null) return 'Earlier';
    final days = DateUtils.dateOnly(DateTime.now()).difference(DateUtils.dateOnly(d)).inDays;
    return days == 0 ? 'Today' : (days == 1 ? 'Yesterday' : DateFormat('d MMM yyyy').format(d));
  }

  (IconData, AmTone) _icon(Map<String, dynamic> n) {
    final t = '${n['type'] ?? ''} ${n['title'] ?? ''}'.toLowerCase();
    if (t.contains('wallet') || t.contains('payment') || t.contains('₹')) return AmTopic.wallet;
    if (t.contains('call')) return AmTopic.call;
    if (t.contains('chat') || t.contains('message')) return AmTopic.chat;
    if (t.contains('order') || t.contains('ship')) return AmTopic.orders;
    if (t.contains('booking') || t.contains('puja')) return AmTopic.bookings;
    return (Icons.notifications_none, AmTone.neutral);
  }

  @override
  Widget build(BuildContext context) {
    // Grouped by day, newest first (API order kept within a day)
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final n in _items) {
      groups.putIfAbsent(_day(n['created_at']), () => []).add(n);
    }
    return Scaffold(
      backgroundColor: B.bg,
      appBar: toolAppBar(const Text('Notifications')),
      body: RefreshIndicator(
        color: B.red,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (_loading)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: B.red)))
            else if (_failed || _items.isEmpty)
              AmEmpty(
                icon: Icons.notifications_none,
                title: _failed ? 'Could not load notifications' : 'No notifications yet',
                text: _failed ? 'Check your connection and try again.' : 'Payments, calls and orders will show up here.',
                action: AmButton('Refresh', kind: AmButtonKind.outline, expand: false, onPressed: _load),
              )
            else
              for (final e in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
                  child: ToolOver(e.key),
                ),
                AmGroup(children: [
                  for (final n in e.value)
                    Builder(builder: (_) {
                      final (icon, tone) = _icon(n);
                      final body = '${n['body'] ?? ''}';
                      return AmRow(
                        icon: icon,
                        iconTone: tone,
                        title: '${n['title'] ?? ''}',
                        subtitle: [if (body.isNotEmpty) body, _when(n['created_at'])].join(' · '),
                        // same data as the push, so it opens the same screen
                        onTap: () => getIt<NotificationService>().openTapped({
                          ...((n['data'] as Map?)?.map((k, v) => MapEntry('$k', v)) ?? const {}),
                          'type': n['type'],
                        }),
                        trailing: n['is_read'] == true
                            ? const SizedBox.shrink()
                            : Container(width: 8, height: 8, decoration: const BoxDecoration(color: B.red, shape: BoxShape.circle)),
                      );
                    }),
                ]),
              ],
          ],
        ),
      ),
    );
  }
}

/// Bell with the unread count. Re-reads the count when shown and when the app comes back to the front;
/// foreground pushes update it through [NotificationService.refreshUnread].
class NotificationBell extends StatefulWidget {
  /// Draws the round button; the badge is placed over it.
  final Widget Function(VoidCallback onTap) button;
  const NotificationBell({super.key, required this.button});
  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.refreshUnread();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) NotificationService.refreshUnread();
  }

  void _open() => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: NotificationService.unread,
    builder: (_, n, _) => Semantics(
      button: true,
      label: n > 0 ? 'Notifications, $n unread' : 'Notifications',
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          widget.button(_open),
          if (n > 0)
            Positioned(
              right: -3,
              top: -3,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(color: B.red, borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white, width: 1.5)),
                  alignment: Alignment.center,
                  child: Text(n > 99 ? '99+' : '$n', style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w800, height: 1)),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// White round bell for light headers (seller home, assigned bookings).
Widget lightNotificationBell() => NotificationBell(
  button: (tap) => Material(
    color: B.surface,
    shape: const CircleBorder(),
    shadowColor: Colors.black26,
    elevation: 1,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: tap,
      child: const SizedBox(width: 40, height: 40, child: Icon(Icons.notifications_outlined, size: 20, color: B.ink)),
    ),
  ),
);
