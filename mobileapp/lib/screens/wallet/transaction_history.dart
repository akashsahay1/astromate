import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/error_handler.dart';
import '../../models/transaction.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/user_api_service.dart';
import '../../services/service_locator.dart';

class TransactionHistoryScreen extends StatefulWidget {
  const TransactionHistoryScreen({super.key});

  @override
  State<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen> {
  late final AuthService _authService;
  late final UserApiService _userApiService;

  List<Transaction> _transactions = [];
  bool _isLoading = true;
  bool _hasMore = true;
  TransactionType? _filter; // null = all
  int _page = 1;
  final int _limit = 20;

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _userApiService = getIt<UserApiService>();

    _scrollController.addListener(_onScroll);
    _loadTransactions();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels ==
        _scrollController.position.maxScrollExtent) {
      if (_hasMore && !_isLoading) {
        _loadMoreTransactions();
      }
    }
  }

  Future<void> _loadTransactions() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _page = 1;
    });

    try {
      final token = _authService.authToken;
      if (token == null) {
        throw Exception('Authentication token not found');
      }

      final response = await _userApiService.getWalletTransactions(
        token,
        limit: _limit,
        offset: (_page - 1) * _limit,
      );

      if (mounted) {
        final transactionsList =
            response['transactions'] as List<dynamic>? ?? [];
        final transactions = transactionsList
            .map((json) => Transaction.fromJson(json as Map<String, dynamic>))
            .toList();

        setState(() {
          _transactions = transactions;
          _hasMore = (transactions.length >= _limit);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        final appError = ErrorHandler.handleError(e, context: 'wallet');
        ErrorHandler.logError(appError);
        ErrorHandler.showError(context, appError);
      }
    }
  }

  Future<void> _loadMoreTransactions() async {
    if (!_hasMore || _isLoading) return;

    setState(() => _isLoading = true);

    try {
      final token = _authService.authToken;
      if (token == null) {
        throw Exception('Authentication token not found');
      }

      final response = await _userApiService.getWalletTransactions(
        token,
        limit: _limit,
        offset: _page * _limit,
      );

      if (mounted) {
        final transactionsList =
            response['transactions'] as List<dynamic>? ?? [];
        final newTransactions = transactionsList
            .map((json) => Transaction.fromJson(json as Map<String, dynamic>))
            .toList();

        setState(() {
          _page++;
          _transactions.addAll(newTransactions);
          _hasMore = (newTransactions.length >= _limit);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        final appError = ErrorHandler.handleError(e, context: 'wallet');
        ErrorHandler.logError(appError);
        ErrorHandler.showError(context, appError);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _filter == null ? _transactions : _transactions.where((t) => t.type == _filter).toList();
    // Group by month, keeping the server's newest-first order.
    final groups = <String, List<Transaction>>{};
    for (final t in shown) {
      groups.putIfAbsent(txMonth(t.createdAt), () => []).add(t);
    }
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        backgroundColor: B.bg,
        surfaceTintColor: B.bg,
        foregroundColor: B.ink,
        elevation: 0,
        centerTitle: true,
        title: const Text('Transactions', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: B.ink)),
        actions: [IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _loadTransactions)],
      ),
      body: RefreshIndicator(
        color: B.red,
        onRefresh: _loadTransactions,
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            AmSegmented<TransactionType?>(
              options: const [(null, 'All'), (TransactionType.credit, 'Added'), (TransactionType.debit, 'Spent')],
              value: _filter,
              onChanged: (v) => setState(() => _filter = v),
            ),
            const SizedBox(height: 14),
            if (_isLoading && _transactions.isEmpty)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator(color: B.red)))
            else if (shown.isEmpty)
              const AmEmpty(icon: Icons.receipt_long, title: 'No transactions yet', text: 'Money you add or spend will show up here.')
            else
              for (final e in groups.entries) ...[
                AmGroup(header: e.key, children: [for (final t in e.value) TxRow(t, onTap: () => showTxDetails(context, t))]),
                const SizedBox(height: 14),
              ],
            if (_isLoading && _transactions.isNotEmpty)
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: B.red))),
          ],
        ),
      ),
    );
  }
}

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

String txMonth(DateTime d) {
  final l = d.toLocal();
  return '${_months[l.month - 1]} ${l.year}';
}

/// "28 Nov, 11:42 am"
String txDate(DateTime d) {
  final l = d.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  return '${l.day} ${_months[l.month - 1].substring(0, 3)}, $h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'am' : 'pm'}';
}

String _money(double v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 2);

IconData _txIcon(Transaction t) {
  final d = t.description.toLowerCase();
  if (t.type == TransactionType.credit) return d.contains('refund') ? Icons.refresh : Icons.add;
  if (d.contains('video')) return Icons.videocam_outlined;
  if (d.contains('chat')) return Icons.chat_bubble_outline;
  if (d.contains('call')) return Icons.call_outlined;
  if (d.contains('order')) return Icons.shopping_bag_outlined;
  if (d.contains('puja') || d.contains('jaap') || d.contains('booking')) return Icons.local_florist_outlined;
  return Icons.remove;
}

/// One wallet transaction: credits in green, debits in ink. Shared by the wallet and history screens.
/// Older entries were saved as "Payment for video_call session (1 minutes)": show them readably.
String txTitle(Transaction t) => t.description
    .replaceAllMapped(RegExp(r'\b(voice|video)_call\b'), (m) => '${m[1]} call')
    .replaceAll(RegExp(r'\(1 minutes\)'), '(1 minute)')
    .replaceAll('_', ' ');

const _sessionLabels = {'chat': 'Chat', 'voice_call': 'Voice call', 'video_call': 'Video call'};

/// One-line row title, e.g. "Video call · 1 min" or "Refund"; the details sheet shows the full text.
String txShortTitle(Transaction t) {
  final d = t.description;
  final old = RegExp(r'^Payment for (\w+) session \((\d+) minutes?\)$').firstMatch(d);
  if (old != null) return '${_sessionLabels[old[1]] ?? txTitle(t)} · ${old[2]} min';
  if (d.startsWith('Refund')) return 'Refund';
  if (d.toLowerCase() == 'wallet recharge') return 'Wallet recharge';
  return txTitle(t);
}

class TxRow extends StatelessWidget {
  final Transaction t;
  final VoidCallback? onTap;
  const TxRow(this.t, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final credit = t.type == TransactionType.credit;
    return AmRow(
      icon: _txIcon(t),
      iconTone: credit ? AmTone.success : AmTone.danger,
      title: txShortTitle(t),
      subtitle: txDate(t.createdAt),
      onTap: onTap,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${credit ? '+' : '−'}₹${_money(t.amount)}',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: credit ? B.success : B.ink)),
          if (t.status == TransactionStatus.pending) const AmBadge('Pending', tone: AmTone.warn),
          if (t.status == TransactionStatus.failed) const AmBadge('Failed', tone: AmTone.danger),
        ]),
        if (onTap != null) const Icon(Icons.chevron_right, color: B.faint, size: 20), // tap for details
      ]),
    );
  }
}

/// Receipt-style details sheet.
void showTxDetails(BuildContext context, Transaction t) {
  final credit = t.type == TransactionType.credit;
  final l = t.createdAt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final rows = <(String, String)>[
    ('Description', txTitle(t)),
    ('Type', credit ? 'Credit' : 'Debit'),
    ('Status', switch (t.status) { TransactionStatus.completed => 'Completed', TransactionStatus.pending => 'Pending', TransactionStatus.failed => 'Failed' }),
    ('Date & time', '${two(l.day)}/${two(l.month)}/${l.year} at ${two(l.hour)}:${two(l.minute)}:${two(l.second)}'),
    if (t.paymentMethod != null) ('Payment method', t.paymentMethod!.toUpperCase()),
    if (t.paymentId != null) ('Transaction ID', t.paymentId!),
    ('Reference ID', t.id),
  ];
  showAmSheet(context, title: credit ? 'Money added' : 'Money spent', child: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${credit ? '+' : '−'}₹${t.amount.toStringAsFixed(2)}',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: credit ? B.success : B.ink)),
        const SizedBox(height: 12),
        AmKv(rows: rows),
        const SizedBox(height: 16),
        AmButton('Close', kind: AmButtonKind.outline, onPressed: () => Navigator.pop(ctx)),
      ]));
}

/// Ticket card of label/value rows with dashed-look separators.
class AmKv extends StatelessWidget {
  final List<(String, String)> rows;
  final (String, String)? total;
  const AmKv({super.key, required this.rows, this.total});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: B.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rows[i].$1, style: const TextStyle(color: B.mute, fontSize: 13)),
                const SizedBox(width: 12),
                Expanded(child: SelectableText(rows[i].$2, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: B.ink))),
              ]),
            ),
          ],
          if (total != null) ...[
            const Divider(height: 1, color: B.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                Text(total!.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const Spacer(),
                Text(total!.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              ]),
            ),
          ],
        ]),
      );
}
