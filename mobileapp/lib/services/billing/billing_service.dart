import 'dart:async';
import 'dart:convert';
import '../../common/utils/error_handler.dart' show ApiException;
import 'package:flutter/foundation.dart';
import '../../models/call.dart';
import '../../models/astrologer.dart';
import '../wallet/wallet_service.dart';
import '../service_locator.dart';
import '../local/local_storage_service.dart';
import '../api/user_api_service.dart';

/// Failed billing record for retry queue
class FailedBillingRecord {
  final String sessionId;
  final String sessionType;
  final int durationMinutes;
  final double totalAmount;
  final DateTime failedAt;

  FailedBillingRecord({
    required this.sessionId,
    required this.sessionType,
    required this.durationMinutes,
    required this.totalAmount,
    required this.failedAt,
  });

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'sessionType': sessionType,
    'durationMinutes': durationMinutes,
    'totalAmount': totalAmount,
    'failedAt': failedAt.toIso8601String(),
  };

  factory FailedBillingRecord.fromJson(Map<String, dynamic> json) => FailedBillingRecord(
    sessionId: json['sessionId'],
    sessionType: json['sessionType'],
    durationMinutes: json['durationMinutes'],
    totalAmount: (json['totalAmount'] as num).toDouble(),
    failedAt: DateTime.parse(json['failedAt']),
  );
}

/// mm:ss, or h:mm:ss past an hour (call, chat and billing timers)
String formatDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final ms = '${two(d.inMinutes.remainder(60))}:${two(d.inSeconds.remainder(60))}';
  return d.inHours > 0 ? '${two(d.inHours)}:$ms' : ms;
}

/// A refusal the server won't change its mind about (not a clash with the retry queue, not a server error)
bool _isRefusal(Object e) =>
    e is ApiException && e.status != null && e.status! < 500 && e.data['error_code'] != 'CONCURRENT_UPDATE';

/// Billing service for real-time call and chat billing
class BillingService extends ChangeNotifier {
  static BillingService? _instance;
  static BillingService get instance => _instance ??= BillingService._();

  BillingService._();

  final WalletService _walletService = getIt<WalletService>();
  final LocalStorageService _localStorage = getIt<LocalStorageService>();
  final UserApiService _userApiService = getIt<UserApiService>();

  // Active billing sessions
  Timer? _billingTimer;
  Timer? _retryTimer;
  String? _activeSessionId;
  int _startGen = 0; // bumped by stopBilling(); a start in flight aborts when it changes
  String? _activeSessionType; // 'call' or 'chat'
  double? _currentRate;
  double _totalBilled = 0.0;
  int _elapsedSeconds = 0;
  bool _isLowBalance = false;
  int _currentBilledMinute = 0; // Track which minute we've billed up to (for upfront billing)

  // Mutex/lock for billing updates to prevent race conditions
  bool _isBillingInProgress = false;

  // Failed billing queue for recovery
  final List<FailedBillingRecord> _failedBillingQueue = [];
  static const Duration _retryInterval = Duration(seconds: 30);

  // Billing configuration
  static const int _billingIntervalSeconds = 60; // Bill every minute
  static const int _lowBalanceThreshold = 120; // warn when 2 paid-for minutes are left

  // Getters
  bool get isSessionActive => _activeSessionId != null;
  bool get isLowBalance => _isLowBalance;

  /// Start billing for a call session. Throws if it can't start: the screen must end the call.
  Future<bool> startCallBilling({
    required String sessionId,
    required Astrologer astrologer,
    required CallType callType,
    String? userId,
  }) {
    // session_type must match the server's: 'video_call' or 'voice_call'
    final video = callType == CallType.video;
    return _startBilling(
      sessionId: sessionId,
      sessionType: video ? 'video_call' : 'voice_call',
      ratePerMinute: video ? astrologer.videoRate : astrologer.callRate,
      astrologerId: astrologer.id,
      userId: userId,
    );
  }

  /// Start billing for a chat session. Throws if it can't start: the screen must end the chat.
  Future<bool> startChatBilling({
    required String sessionId,
    required Astrologer astrologer,
    String? userId,
  }) =>
      _startBilling(
        sessionId: sessionId,
        sessionType: 'chat',
        ratePerMinute: astrologer.chatRate,
        astrologerId: astrologer.id,
        userId: userId,
      );

  /// Internal method to start billing (customers only: the screens never call it for the astrologer).
  /// Returns false if the balance is too low (after calling [onInsufficientBalance]) or the start was
  /// cancelled by [stopBilling]; throws if it could not start (the caller must end the consultation).
  Future<bool> _startBilling({
    required String sessionId,
    required String sessionType,
    required double ratePerMinute,
    String? astrologerId,
    String? userId,
  }) async {
    if (_activeSessionId == sessionId) return true; // already billing this one
    // Never bill two consultations at once, and never silently stop the other one
    if (_activeSessionId != null) throw StateError('Another consultation is being billed');

    // Cancels another start still in flight
    await stopBilling();
    final gen = _startGen; // stopBilling() bumps it: checked after every await below

    // Fresh balance from the server (the cached one may be stale); the cached one if that fails
    try {
      await _walletService.loadWalletBalance();
    } catch (e) {
      debugPrint('Failed to refresh wallet balance: $e');
    }

    if (gen != _startGen) return false;

    // At least one minute
    if (_walletService.currentBalance < ratePerMinute) {
      onInsufficientBalance?.call();
      return false;
    }

    // Session record on the server: billing updates fail without it
    if (astrologerId == null || userId == null) throw Exception('Missing astrologerId or userId for session creation');
    if (await _localStorage.getAuthToken() == null) throw Exception('No authentication token available');
    await _userApiService.createSession(
      sessionId: sessionId,
      sessionType: sessionType,
      astrologerId: astrologerId,
      userId: userId,
    );

    // Ended while the record was being created: close it on the server too
    if (gen != _startGen) {
      _endOnServer(sessionId, 0, 0);
      return false;
    }

    // Initialize billing session
    _activeSessionId = sessionId;
    _activeSessionType = sessionType;
    _currentRate = ratePerMinute;
    _totalBilled = 0.0;
    _elapsedSeconds = 0;
    _isLowBalance = false;
    _currentBilledMinute = 0;

    // Bill only the first minute now, then each minute as it starts. The server never refunds
    // prepaid minutes, so charging 15 upfront made a 2-minute call cost 15 minutes.
    // A refused first minute has already stopped billing and called onInsufficientBalance
    if (!await _processUpfrontBilling(1)) {
      if (_activeSessionId == null) return false;
      await stopBilling();
      throw Exception('First minute could not be charged');
    }

    // Ended while the first minute was being charged: stopBilling() already closed it
    if (gen != _startGen) return false;

    // Start billing timer (will charge subsequent minutes at the start of each minute)
    _startBillingTimer();
    notifyListeners();
    return true;
  }

  /// Start the billing timer
  void _startBillingTimer() {
    _billingTimer?.cancel();

    _billingTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (_activeSessionId == null || _currentRate == null) {
        timer.cancel();
        return;
      }

      _elapsedSeconds++;

      // UPFRONT BILLING: Bill at the START of each new minute
      // Calculate which minute we're entering (1-indexed: minute 1 = 0-59s, minute 2 = 60-119s, etc.)
      final currentMinute = (_elapsedSeconds ~/ _billingIntervalSeconds) + 1;

      // If we've entered a new minute that hasn't been billed yet, bill for it
      if (currentMinute > _currentBilledMinute) {
        await _processUpfrontBilling(currentMinute);
      }

      // Check for low balance warning
      _checkLowBalanceWarning();

      notifyListeners();
    });
  }

  /// Process upfront billing for a specific minute (bills at the START of each minute)
  Future<bool> _processUpfrontBilling(int minuteNumber) async {
    if (_currentRate == null || _activeSessionId == null) return false;

    // Prevent concurrent billing updates (race condition protection)
    if (_isBillingInProgress) return false;

    _isBillingInProgress = true;

    try {
      final amountToCharge = (minuteNumber - _currentBilledMinute) * _currentRate!;

      // Check if wallet has sufficient balance for the minutes being charged
      if (_walletService.currentBalance < amountToCharge) {
        await _handleInsufficientBalance();
        return false;
      }

      // Calculate total amount billed so far (including this minute)
      final newTotalBilled = minuteNumber * _currentRate!;

      // Send billing update to server - this will deduct from wallet on server
      try {
        await _sendBillingUpdate(minuteNumber, newTotalBilled);
        _totalBilled = newTotalBilled;
        _currentBilledMinute = minuteNumber;

        // Refresh local wallet balance after server deduction
        await _walletService.loadWalletBalance();
        return true;
      } catch (e) {
        // Server refused the charge (insufficient balance, forbidden, session gone) → end the session.
        if (_isRefusal(e)) {
          await _handleInsufficientBalance();
          return false;
        }
        // Network / server error / clash with the retry queue: queue it instead of ending the session
        debugPrint('Billing minute $minuteNumber failed, queued for retry: $e');
        _queueFailedBilling(
          sessionId: _activeSessionId!,
          sessionType: _activeSessionType!,
          durationMinutes: minuteNumber,
          totalAmount: newTotalBilled,
        );
        // Still update local total to keep UI consistent
        _totalBilled = newTotalBilled;
        _currentBilledMinute = minuteNumber;
        return true; // Return true so session continues
      }
    } catch (e) {
      debugPrint('Error processing upfront billing: $e');
      return false;
    } finally {
      _isBillingInProgress = false;
    }
  }

  /// Queue a failed billing record for retry
  void _queueFailedBilling({
    required String sessionId,
    required String sessionType,
    required int durationMinutes,
    required double totalAmount,
  }) {
    final record = FailedBillingRecord(
      sessionId: sessionId,
      sessionType: sessionType,
      durationMinutes: durationMinutes,
      totalAmount: totalAmount,
      failedAt: DateTime.now(),
    );
    _failedBillingQueue.add(record);

    // Start retry timer if not already running
    _startRetryTimer();

    // Persist failed billing queue to local storage
    _persistFailedBillingQueue();
  }

  /// Persist failed billing queue to local storage
  Future<void> _persistFailedBillingQueue() async {
    try {
      final queueJson = _failedBillingQueue.map((r) => r.toJson()).toList();
      // Use saveUserData with a special key format for billing queue
      await _localStorage.saveBillingQueue(jsonEncode(queueJson));
    } catch (e) {
      debugPrint('Failed to persist billing queue: $e');
    }
  }

  /// Load failed billing queue from local storage
  Future<void> loadFailedBillingQueue() async {
    try {
      final queueString = _localStorage.getBillingQueue();
      if (queueString == null || queueString.isEmpty) return;
      final List<dynamic> queueList = jsonDecode(queueString);
      _failedBillingQueue
        ..clear()
        ..addAll(queueList.map((item) => FailedBillingRecord.fromJson(item)));
      if (_failedBillingQueue.isNotEmpty) _startRetryTimer();
    } catch (e) {
      debugPrint('Failed to load billing queue: $e');
    }
  }

  /// Start the retry timer for failed billings
  void _startRetryTimer() {
    if (_retryTimer != null && _retryTimer!.isActive) return;

    _retryTimer = Timer.periodic(_retryInterval, (_) async {
      await _processFailedBillingQueue();
    });
  }

  /// Process failed billing queue. A charge stays queued (and persisted) until the server takes it
  /// or refuses it; giving up after a few network failures used to drop it silently.
  Future<void> _processFailedBillingQueue() async {
    if (_failedBillingQueue.isEmpty) {
      _retryTimer?.cancel();
      _retryTimer = null;
      return;
    }

    final recordsToRetry = List<FailedBillingRecord>.from(_failedBillingQueue);
    for (final record in recordsToRetry) {
      try {
        if (await _localStorage.getAuthToken() == null) continue;

        await _userApiService.updateSessionBilling(
          sessionId: record.sessionId,
          sessionType: record.sessionType,
          durationMinutes: record.durationMinutes,
          totalAmount: record.totalAmount,
        );

        _failedBillingQueue.remove(record);
      } catch (e) {
        if (_isRefusal(e)) _failedBillingQueue.remove(record); // the server said no: retrying won't change it
      }
    }

    // Persist updated queue
    await _persistFailedBillingQueue();
  }

  /// Send billing update to server
  Future<void> _sendBillingUpdate(int minutes, double totalAmount) async {
    if (await _localStorage.getAuthToken() == null) throw Exception('No authentication token available');
    await _userApiService.updateSessionBilling(
      sessionId: _activeSessionId!,
      sessionType: _activeSessionType!,
      durationMinutes: minutes,
      totalAmount: totalAmount,
    );
  }

  /// Check for low balance warning
  void _checkLowBalanceWarning() {
    if (_currentRate == null) return;

    final remainingMinutes = (_walletService.currentBalance / _currentRate!).floor();
    final remainingSeconds = remainingMinutes * 60;
    
    if (remainingSeconds <= _lowBalanceThreshold && !_isLowBalance) {
      _isLowBalance = true;
      onLowBalance?.call(remainingMinutes);
    }
  }

  /// Handle insufficient balance during session
  Future<void> _handleInsufficientBalance() async {
    onInsufficientBalance?.call();
    await stopBilling();
  }

  /// Stop billing for current session. Also cancels a start that is still awaiting the wallet or
  /// the server (see [_startGen]), so a call ended in its first seconds never starts charging later.
  Future<void> stopBilling() async {
    _startGen++;
    final sessionId = _activeSessionId;
    if (sessionId == null) return;

    // Snapshot and clear at once: several callers (end button, socket end, dispose) stop together
    final minutes = _currentBilledMinute;
    final total = _totalBilled;
    _billingTimer?.cancel();
    _billingTimer = null;
    _activeSessionId = null;
    _activeSessionType = null;
    _currentRate = null;
    _totalBilled = 0.0;
    _elapsedSeconds = 0;
    _isLowBalance = false;
    _currentBilledMinute = 0;
    notifyListeners();

    // Minutes are charged as they start, so nothing more to bill: just mark the session complete
    await _endOnServer(sessionId, minutes, total);
  }

  Future<void> _endOnServer(String sessionId, int minutes, double total) async {
    try {
      if (await _localStorage.getAuthToken() != null) {
        await _userApiService.endSession(sessionId: sessionId, durationMinutes: minutes, totalAmount: total);
      }
    } catch (e) {
      debugPrint('Failed to mark session as complete on server: $e');
    }
  }

  /// Get current billing rate per minute
  double? getCurrentRate() => _currentRate;

  /// Get formatted elapsed time
  String getFormattedElapsedTime() => formatDuration(Duration(seconds: _elapsedSeconds));

  /// Get formatted total billed amount
  String getFormattedTotalBilled() => '₹${_totalBilled.toStringAsFixed(2)}';

  /// Set by the open call/chat screen (and cleared by it when it closes)
  void Function(int remainingMinutes)? onLowBalance;
  VoidCallback? onInsufficientBalance;

  @override
  void dispose() {
    _billingTimer?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }
}
