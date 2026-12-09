import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/error_handler.dart';
import '../../common/utils/format.dart';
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
  int _gen = 0; // bumped on refresh: responses from an older load are dropped
  static const _limit = 20;

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _userApiService = getIt<UserApiService>();

    _scrollController.addListener(_onScroll);
    _refresh();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final p = _scrollController.position;
    if (p.pixels >= p.maxScrollExtent - 200) _load();
  }

  Future<void> _refresh() => _load(reset: true);

  List<Transaction> get _shown => _filter == null ? _transactions : _transactions.where((t) => t.type == _filter).toList();

  /// First page / refresh ([reset]) or the next page.
  Future<void> _load({bool reset = false}) async {
    if (!reset && (_isLoading || !_hasMore)) return;
    final gen = reset ? ++_gen : _gen;
    setState(() => _isLoading = true);
    try {
      if (_authService.authToken == null) throw Exception('Authentication token not found');
      final r = await _userApiService.getWalletTransactions(limit: _limit, offset: reset ? 0 : _transactions.length);
      if (!mounted || gen != _gen) return;
      final page = [for (final j in (r['transactions'] as List? ?? [])) Transaction.fromJson(Map<String, dynamic>.from(j as Map))];
      setState(() {
        _transactions = reset ? page : [..._transactions, ...page];
        _hasMore = r['has_more'] as bool? ?? page.length >= _limit;
        _isLoading = false;
      });
      _fillFiltered();
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() => _isLoading = false);
      final appError = ErrorHandler.handleError(e, context: 'wallet');
      ErrorHandler.logError(appError);
      ErrorHandler.showError(context, appError);
    }
  }

  /// With Added/Spent on, a page may hold few matches: too short to scroll, so scrolling would never load more.
  /// Keep fetching until a screenful matches or there is nothing left.
  void _fillFiltered() {
    if (_filter != null && _hasMore && _shown.length < _limit) _load();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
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
        actions: [IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _refresh)],
      ),
      body: RefreshIndicator(
        color: B.red,
        onRefresh: _refresh,
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            AmSegmented<TransactionType?>(
              options: const [(null, 'All'), (TransactionType.credit, 'Added'), (TransactionType.debit, 'Spent')],
              value: _filter,
              onChanged: (v) {
                setState(() => _filter = v);
                _fillFiltered();
              },
            ),
            const SizedBox(height: 14),
            if (_isLoading && shown.isEmpty)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator(color: B.red)))
            else if (shown.isEmpty)
              const AmEmpty(icon: Icons.receipt_long, title: 'No transactions yet', text: 'Money you add or spend will show up here.')
            else
              for (final e in groups.entries) ...[
                AmGroup(header: e.key, children: [for (final t in e.value) TxRow(t, onTap: () => showTxDetails(context, t))]),
                const SizedBox(height: 14),
              ],
            if (_isLoading && shown.isNotEmpty)
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: B.red))),
          ],
        ),
      ),
    );
  }
}

String txMonth(DateTime d) => DateFormat('MMMM y').format(d.toLocal());

/// "28 Nov, 11:42 AM"
String txDate(DateTime d) => DateFormat('d MMM, h:mm a').format(d.toLocal());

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
          Text('${credit ? '+' : '−'}${rupees(t.amount)}',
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
  final rows = <(String, String)>[
    ('Description', txTitle(t)),
    ('Type', credit ? 'Credit' : 'Debit'),
    ('Status', switch (t.status) { TransactionStatus.completed => 'Completed', TransactionStatus.pending => 'Pending', TransactionStatus.failed => 'Failed' }),
    ('Date & time', DateFormat("dd/MM/y 'at' h:mm:ss a").format(t.createdAt.toLocal())),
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

