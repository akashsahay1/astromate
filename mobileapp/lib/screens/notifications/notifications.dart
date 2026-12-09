import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../services/service_locator.dart';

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
