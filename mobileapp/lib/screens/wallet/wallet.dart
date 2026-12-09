import 'package:material_ui/material_ui.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart' show Razorpay;
import 'add_fund.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../models/transaction.dart';
import '../../models/user.dart' as app_user;
import '../../services/auth/auth_service.dart';
import '../../services/api/user_api_service.dart';
import '../../services/service_locator.dart';
import '../../services/wallet/wallet_service.dart';
import '../../common/utils/error_handler.dart';
import '../../services/payment/razorpay_service.dart';
import '../../config/payment_config.dart';
import '../../common/utils/format.dart';
import 'transaction_history.dart';

class WalletScreen extends StatefulWidget {
  /// Opens Add Fund straight away with this amount prefilled (e.g. a booking short of balance).
  final double? topUpAmount;
  const WalletScreen({super.key, this.topUpAmount});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  late final AuthService _authService;
  late final UserApiService _userApiService;

  app_user.User? _currentUser;
  double _walletBalance = 0.0;
  List<Transaction> _recentTransactions = [];
  bool _isLoadingTransactions = true;
  bool _isLoadingBalance = true;
  bool _isLoadingEarnings = true;

  // Astrologer-specific data
  double _todaysEarnings = 0.0;
  double _totalEarnings = 0.0;
  int _todaysConsultations = 0;
  int _totalConsultations = 0;
  double _averageRating = 0.0;

  // Payout-specific data
  Map<String, dynamic>? _pendingPayout;

  @override
  void initState() {
    super.initState();
    _authService = getIt<AuthService>();
    _userApiService = getIt<UserApiService>();
    _currentUser = _authService.currentUser;
    _refresh();
    if (widget.topUpAmount != null) WidgetsBinding.instance.addPostFrameCallback((_) => _showRechargeDialog());
  }

  /// Fresh profile (role, payout details), then balance + transactions (+ earnings/payout for astrologers).
  /// A failed profile call still loads the rest.
  Future<void> _refresh() async {
    try {
      if (_authService.authToken != null) {
        final user = await _userApiService.getCurrentUser();
        if (mounted) setState(() => _currentUser = user);
      }
    } catch (e) {
      debugPrint('Wallet: profile refresh failed: $e');
    }
    if (mounted) await _loadData();
  }

  Future<void> _loadData() async {
    final futures = <Future>[_loadWalletBalance(), _loadTransactions()];

    if (_currentUser?.isAstrologer == true) {
      futures.add(_loadEarningsData());
      futures.add(_loadPendingPayout());
    }

    await Future.wait(futures);
  }

  Future<void> _loadPendingPayout() async {
    try {
      if (_authService.authToken == null) return;

      final response = await _userApiService.getPendingPayoutStatus();
      if (mounted) {
        setState(() {
          if (response['success'] == true && response['data'] != null) {
            _pendingPayout = response['data']['pending_payout'];
          } else {
            _pendingPayout = null;
          }
        });
      }
    } catch (e) {
      debugPrint('Wallet: pending payout load failed: $e');
    }
  }

  /// WalletService keeps the last known balance when the call fails (not the stale login snapshot).
  Future<void> _loadWalletBalance() async {
    final w = WalletService.instance;
    await w.loadWalletBalance();
    if (!mounted) return;
    setState(() {
      _walletBalance = w.loaded ? w.currentBalance : (_currentUser?.walletBalance ?? 0);
      _isLoadingBalance = false;
    });
  }

  Future<void> _loadTransactions() async {
    try {
      if (_authService.authToken == null) {
        throw Exception('No access token available');
      }

      final transactionsData = await _userApiService.getWalletTransactions(
        limit: 10,
      );
      final transactions =
          (transactionsData['transactions'] as List<dynamic>?)
              ?.map((json) => Transaction.fromJson(json))
              .toList() ??
          [];

      if (!mounted) return;
      setState(() {
        _recentTransactions = transactions;
        _isLoadingTransactions = false;
      });
    } catch (e) {
      debugPrint('Wallet: transactions load failed: $e');
      if (mounted) setState(() => _isLoadingTransactions = false);
    }
  }

  Future<void> _loadEarningsData() async {
    Map<String, dynamic>? d;
    try {
      final r = await _userApiService.getAstrologerDashboard();
      if (r['success'] == true) d = r; // fields are top level, not under 'data'
    } catch (e) {
      debugPrint('Wallet: dashboard load failed: $e');
    }
    if (!mounted) return;
    // No dashboard: real profile totals only, no dummy data
    final user = _authService.currentUser;
    setState(() {
      _todaysEarnings = ((d?['today_earnings'] ?? 0) as num).toDouble();
      _totalEarnings = ((d?['total_earnings'] ?? user?.totalEarnings ?? 0) as num).toDouble();
      _todaysConsultations = ((d?['today_consultations'] ?? 0) as num).toInt();
      _totalConsultations = ((d?['total_consultations'] ?? user?.totalConsultations ?? 0) as num).toInt();
      _averageRating = ((d?['average_rating'] ?? user?.rating ?? 0) as num).toDouble();
      _isLoadingEarnings = false;
    });
  }

  int _quick = 500;

  @override
  Widget build(BuildContext context) {
    final isAstrologer = _currentUser?.isAstrologer == true;
    final isCustomer = _currentUser?.isCustomer == true;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        backgroundColor: B.bg,
        surfaceTintColor: B.bg,
        foregroundColor: B.ink,
        elevation: 0,
        centerTitle: true,
        title: const Text('Wallet', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: B.ink)),
      ),
      body: RefreshIndicator(
        color: B.red,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _buildWalletBalanceCard(),
            if (isAstrologer) ...[
              const SizedBox(height: 14),
              _buildEarningsSection(),
            ],
            // Only customers add money (astrologers earn it)
            if (isCustomer) ...[
              const SizedBox(height: 18),
              const ToolOver('Add money'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final a in const [100, 200, 500, 1000, 2000])
                  ChoiceChip(
                    label: Text(rupees(a)),
                    selected: _quick == a,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _quick = a),
                    backgroundColor: B.fill,
                    selectedColor: B.ink,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: _quick == a ? B.surface : B.ink),
                  ),
              ]),
              const SizedBox(height: 12),
              AmButton('Add ${rupees(_quick)}', icon: const Icon(Icons.add), onPressed: () => _showRechargeDialog(_quick.toDouble())),
            ],
            const SizedBox(height: 20),
            _buildTransactionsList(),
          ],
        ),
      ),
    );
  }

  Widget _buildWalletBalanceCard() {
    final isAstrologer = _currentUser?.isAstrologer == true;

    return Container(
      decoration: BoxDecoration(color: B.yellow, borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        // Red arch motif
        Positioned(
          right: -24,
          bottom: -40,
          child: Opacity(
            opacity: 0.85,
            child: Container(
              width: 120,
              height: 140,
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.vertical(top: Radius.circular(60)),
                border: Border(top: BorderSide(color: B.red, width: 12), left: BorderSide(color: B.red, width: 12), right: BorderSide(color: B.red, width: 12)),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('Available balance', style: TextStyle(fontSize: 12, color: B.ink.withValues(alpha: 0.7)))),
              // Payout button for astrologers
              if (isAstrologer && !_isLoadingBalance)
                AmButton(
                  _pendingPayout != null ? 'Pending' : 'Request payout',
                  kind: AmButtonKind.dark,
                  small: true,
                  expand: false,
                  icon: Icon(_pendingPayout != null ? Icons.pending_outlined : Icons.account_balance_outlined),
                  onPressed: _pendingPayout != null ? null : _showPayoutRequestDialog,
                ),
            ]),
            const SizedBox(height: 4),
            _isLoadingBalance
                ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: B.ink)))
                : Text('₹${_walletBalance.toStringAsFixed(2)}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: B.ink)),
            Text(isAstrologer ? 'Your earnings, ready to withdraw' : 'Used for chats, calls and bookings',
                style: TextStyle(fontSize: 12, color: B.ink.withValues(alpha: 0.7))),
            // Show pending payout info
            if (isAstrologer && _pendingPayout != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: B.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(12)),
                child: Text('Payout pending: ₹${(_pendingPayout!['amount'] ?? 0).toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: B.warnInk)),
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _buildTransactionsList() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Expanded(child: Text('Recent', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
        TextButton(
          onPressed: _showFullHistory,
          style: TextButton.styleFrom(foregroundColor: B.red, textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          child: const Text('See all'),
        ),
      ]),
      const SizedBox(height: 4),
      if (_isLoadingTransactions)
        const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator(color: B.red)))
      else if (_recentTransactions.isEmpty)
        const AmEmpty(icon: Icons.receipt_long, title: 'No transactions yet', text: 'Your transaction history will appear here')
      else
        AmGroup(children: [for (final t in _recentTransactions) TxRow(t, onTap: () => showTxDetails(context, t))]),
    ]);
  }

  // Add money sheet; returns the amount, then the existing Razorpay flow runs
  Future<void> _showRechargeDialog([double? preset]) async {
    final amount = await showAmSheet<double>(
      context,
      title: 'Add money',
      child: (_) => AddFundSheet(currentBalance: _walletBalance, initialAmount: preset ?? widget.topUpAmount),
    );
    if (amount != null && mounted) _processRecharge(amount);
  }

  void _processRecharge(double amount) async {
    final token = _authService.authToken;
    if (token == null) {
      showAmToast(context, 'Please sign in again to add money', tone: AmTone.danger);
      return;
    }
    showAmLoading(context, 'Processing payment…');
    // Closes the loading overlay itself on every path
    await _processRazorpayPayment(amount, token);
  }

  void _showFullHistory() {
    // Navigate to full transaction history page
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const TransactionHistoryScreen()),
    );
  }

  Future<void> _processRazorpayPayment(double amount, String token) async {
    bool dialogClosed = false;
    // Returns true only the first time, so each payment shows one result.
    bool closeLoading() {
      if (!mounted || dialogClosed) return false;
      dialogClosed = true;
      hideAmLoading(context);
      return true;
    }

    void showFailed(String title, String message) => showAmResult(
          context,
          success: false,
          title: title,
          message: message,
          button: 'Try again',
          onButton: () {
            if (mounted) _showRechargeDialog(amount);
          },
          secondary: 'Close',
        );

    try {
      // Get current user for payment details
      final currentUser = _authService.currentUser;
      if (currentUser == null) {
        throw Exception('User not found');
      }

      try {
        await PaymentConfig.instance.initialize().timeout(const Duration(seconds: 10));
      } catch (e) {
        debugPrint('Wallet: payment config failed: $e');
        if (closeLoading()) {
          showFailed('Payment unavailable', 'We could not reach the payment service. Check your internet and try again.');
        }
        return;
      }

      // Initialize Razorpay service
      RazorpayService.instance.initialize();

      // Process payment with Razorpay
      if (!mounted) {
        dialogClosed = true;
        return;
      }

      await RazorpayService.instance.processWalletRecharge(
        amount: amount,
        user: currentUser,
        onSuccess: (response) async {
          // Payment successful - server verifies the signature and credits the wallet
          try {
            await _userApiService.verifyRazorpayPayment(
              orderId: response.orderId ?? '',
              paymentId: response.paymentId ?? '',
              signature: response.signature ?? '',
            );

            if (closeLoading()) {
              // verify credits before it returns, so the new balance is already there
              await _loadData();

              if (mounted) {
                showAmResult(
                  context,
                  success: true,
                  title: 'Money added',
                  amount: rupees(amount),
                  message: 'New balance ${rupees(_walletBalance)}',
                );
              }
            }
          } catch (e) {
            debugPrint('Wallet: payment verify failed: $e');
            if (closeLoading() && mounted) {
              // No retry here: the money was already taken
              showAmResult(
                context,
                success: false,
                title: 'Wallet not updated yet',
                message: 'Your payment went through but we could not update your wallet. Refresh in a minute, or contact support if it does not show.',
                button: 'OK',
              );
            }
          }
        },
        onError: (response) {
          if (closeLoading()) {
            // By code, not message text: a bank decline mentioning "cancel" isn't a user cancel. Raw SDK/Dio
            // text never reaches the user.
            final cancelled = response.code == Razorpay.PAYMENT_CANCELLED;
            showFailed(
              cancelled ? 'Payment cancelled' : 'Payment failed',
              cancelled ? 'No money was taken.' : 'The payment did not go through. If money was taken, it is refunded automatically by your bank.',
            );
          }
        },
      );
    } catch (e) {
      debugPrint('Wallet: payment start failed: $e');
      if (closeLoading()) {
        showFailed('Payment failed', 'We could not start the payment. Please try again.');
      }
    }
  }

  // Astrologer-specific section: stat tiles
  Widget _buildEarningsSection() {
    Widget stat(String label, String value) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: B.surface, borderRadius: BorderRadius.circular(16), boxShadow: B.sh1),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 11, color: B.mute)),
            const SizedBox(height: 2),
            _isLoadingEarnings
                ? const SizedBox(height: 22, width: 22, child: Padding(padding: EdgeInsets.all(3), child: CircularProgressIndicator(strokeWidth: 2, color: B.red)))
                : Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: B.ink)),
          ]),
        );
    Widget pair(Widget a, Widget b) => Row(children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const ToolOver('Earnings'),
      const SizedBox(height: 8),
      pair(stat('Today', '₹${_todaysEarnings.toStringAsFixed(2)}'), stat('Total', '₹${_totalEarnings.toStringAsFixed(2)}')),
      const SizedBox(height: 10),
      pair(stat('Consultations today', '$_todaysConsultations'), stat('All consultations', '$_totalConsultations')),
      const SizedBox(height: 10),
      stat('Average rating', '${_averageRating.toStringAsFixed(1)} ★'),
    ]);
  }

  void _showPayoutRequestDialog() {
    // Check for saved payment method
    final hasUpi =
        _currentUser?.upiId != null && _currentUser!.upiId!.isNotEmpty;
    final hasBank =
        _currentUser?.accountNumber != null &&
        _currentUser!.accountNumber!.isNotEmpty;

    if (!hasUpi && !hasBank) {
      showAmToast(context, 'Add a UPI ID or bank account in your profile first', tone: AmTone.danger);
      return;
    }

    // Determine payment method display
    String paymentMethodDisplay;
    if (hasUpi) {
      paymentMethodDisplay = 'UPI - ${_currentUser!.upiId}';
    } else {
      final maskedAccount = _currentUser!.accountNumber!.length > 4
          ? '***${_currentUser!.accountNumber!.substring(_currentUser!.accountNumber!.length - 4)}'
          : _currentUser!.accountNumber!;
      paymentMethodDisplay =
          'Bank - $maskedAccount (${_currentUser!.bankName ?? 'Bank'})';
    }

    final amountController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final maxPayout = _walletBalance < _maxPayout ? _walletBalance : _maxPayout;

    showAmSheet<void>(
      context,
      title: 'Request payout',
      child: (sheetContext) => Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Available balance ${rupees(_walletBalance)}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.ink)),
            const SizedBox(height: 14),
            AmField(
              label: 'Payout amount',
              controller: amountController,
              hint: 'Minimum ${rupees(_minPayout)}',
              keyboardType: TextInputType.number,
              prefix: const AmPrefixText('₹'),
              helper: 'Enter amount between ${rupees(_minPayout)} and ${rupees(maxPayout.floorToDouble())}',
              validator: (v) {
                final amount = double.tryParse(v ?? '') ?? 0;
                if (amount < _minPayout) return 'Minimum payout amount is ${rupees(_minPayout)}';
                if (amount > _walletBalance) return 'Amount exceeds available balance';
                if (amount > _maxPayout) return 'Maximum payout is ${rupees(_maxPayout)} per request';
                return null;
              },
            ),
            const SizedBox(height: 14),
            AmNote('Payment to: $paymentMethodDisplay',
                tone: AmTone.neutral, icon: hasUpi ? Icons.account_balance_wallet_outlined : Icons.account_balance_outlined),
            const SizedBox(height: 10),
            const Text('Payouts are processed within 2-3 business days after admin approval.',
                style: TextStyle(fontSize: 12, color: B.mute)),
            const SizedBox(height: 18),
            AmButton('Request payout', onPressed: () {
              if (!formKey.currentState!.validate()) return;
              final amount = double.parse(amountController.text);
              Navigator.of(sheetContext).pop();
              _requestPayout(amount);
            }),
            const SizedBox(height: 6),
            AmButton('Cancel', kind: AmButtonKind.text, onPressed: () => Navigator.of(sheetContext).pop()),
          ],
        ),
      ),
    // ponytail: dispose after the sheet's exit animation, which can still rebuild the field
    ).whenComplete(() => Future.delayed(const Duration(seconds: 1), amountController.dispose));
  }

  // Same limits as the server (admin/src/app/api/astrologers/payouts/route.ts)
  static const double _minPayout = 1000, _maxPayout = 50000;

  void _requestPayout(double amount) async {
    if (_authService.authToken == null) {
      showAmToast(context, 'Please sign in again', tone: AmTone.danger);
      return;
    }
    showAmLoading(context, 'Sending request…');
    bool loadingClosed = false;
    void closeLoading() {
      if (!mounted || loadingClosed) return;
      loadingClosed = true;
      hideAmLoading(context);
    }

    try {
      final response = await _userApiService.requestAstrologerPayout(
        amount: amount,
      );
      closeLoading();

      if (mounted) {
        if (response['success'] == true) {
          showAmToast(context, response['message'] ?? 'Payout request sent', tone: AmTone.success);
          // Reload data to update pending payout status
          _loadData();
        } else {
          throw Exception(response['message'] ?? 'Failed to request payout');
        }
      }
    } catch (e) {
      closeLoading();
      if (mounted) {
        final appError = ErrorHandler.handleError(e, context: 'payout');
        ErrorHandler.logError(appError);
        ErrorHandler.showError(context, appError);
      }
    }
  }
}
