import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../common/design/account_widgets.dart';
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
    if (diff.inDays < 1) return '${diff.inHours} h ago';
    return DateFormat('d MMM, h:mm a').format(d);
  }

  @override
  Widget build(BuildContext context) {
    return AccountScaffold(title: 'Notifications', children: [
      if (_loading)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: AC.accent)))
      else if (_error != null || _items.isEmpty)
        AccountPanel(children: [
          const Icon(Icons.notifications_none, size: 48, color: AC.mute),
          Text(_error ?? 'No notifications yet', textAlign: TextAlign.center, style: const TextStyle(color: AC.mute)),
          Center(child: AccountPrimaryButton('Refresh', onPressed: _load)),
        ])
      else
        for (final n in _items)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AC.card,
              border: Border.all(color: n['is_read'] == true ? AC.line : AC.accent.withValues(alpha: 0.4)),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${n['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AC.ink))),
                Text(_when(n['created_at']), style: const TextStyle(fontSize: 11, color: AC.mute)),
              ]),
              if ('${n['body'] ?? ''}'.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('${n['body']}', style: const TextStyle(fontSize: 14, color: AC.mute, height: 1.4)),
              ],
            ]),
          ),
    ]);
  }
}
