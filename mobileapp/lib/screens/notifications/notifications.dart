import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../config/config.dart';
import '../../services/auth/auth_service.dart';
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
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Map<String, String> get _headers =>
      {'Authorization': 'Bearer ${getIt<AuthService>().authToken}', 'Content-Type': 'application/json'};

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final base = await Config.baseUrl;
      final r = await http.get(Uri.parse('$base/notifications?limit=50'), headers: _headers).timeout(const Duration(seconds: 15));
      final body = json.decode(r.body);
      if (r.statusCode != 200 || body['success'] != true) throw Exception(body['message'] ?? 'Error ${r.statusCode}');
      setState(() => _items = ((body['data']?['notifications'] as List?) ?? []).cast<Map<String, dynamic>>());
      if (_items.any((n) => n['is_read'] != true)) {
        http.put(Uri.parse('$base/notifications'), headers: _headers, body: json.encode({'mark_all_read': true})).ignore();
      }
    } catch (_) {
      setState(() => _error = 'Could not load notifications. Tap Refresh to try again.');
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
    if (t.contains('wallet') || t.contains('payment') || t.contains('₹')) return (Icons.account_balance_wallet_outlined, AmTone.success);
    if (t.contains('call')) return (Icons.call_outlined, AmTone.danger);
    if (t.contains('chat') || t.contains('message')) return (Icons.chat_bubble_outline, AmTone.danger);
    if (t.contains('order') || t.contains('ship')) return (Icons.shopping_bag_outlined, AmTone.warn);
    if (t.contains('booking') || t.contains('puja')) return (Icons.event_note_outlined, AmTone.warn);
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
      appBar: AppBar(
        backgroundColor: B.bg,
        surfaceTintColor: B.bg,
        foregroundColor: B.ink,
        elevation: 0,
        centerTitle: false,
        title: const Text('Notifications', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      ),
      body: RefreshIndicator(
        color: B.red,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (_loading)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: B.red)))
            else if (_error != null || _items.isEmpty)
              AmEmpty(
                icon: Icons.notifications_none,
                title: _error == null ? 'No notifications yet' : 'Could not load notifications',
                text: _error == null ? 'Payments, calls and orders will show up here.' : 'Check your connection and try again.',
                action: AmButton('Refresh', kind: AmButtonKind.outline, expand: false, onPressed: _load),
              )
            else
              for (final e in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
                  child: Text(e.key.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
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
