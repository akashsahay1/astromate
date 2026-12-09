import 'package:flutter/foundation.dart';
import '../api/user_api_service.dart';
import '../service_locator.dart';
import '../local/local_storage_service.dart';
import '../../models/astrologer.dart';

class WalletService extends ChangeNotifier {
  static WalletService? _instance;
  static WalletService get instance => _instance ??= WalletService._();
  
  WalletService._();

  final UserApiService _userApiService = getIt<UserApiService>();
  final LocalStorageService _localStorage = getIt<LocalStorageService>();

  double _currentBalance = 0.0;
  bool _loaded = false;

  double get currentBalance => _currentBalance;
  /// True once a real balance came from the server (so ₹0 means ₹0, not "not loaded yet").
  bool get loaded => _loaded;

  /// Any screen that fetched a fresh balance pushes it here, so every listener (Home chip, banner) updates at once.
  void setBalance(double v) {
    _loaded = true;
    if (v == _currentBalance) return;
    _currentBalance = v;
    notifyListeners();
  }

  /// Fetch the balance from the server. On a network error the last known balance is kept (not ₹0).
  Future<void> loadWalletBalance() async {
    try {
      if (await _localStorage.getAuthToken() == null) return;
      final response = await _userApiService.getWalletBalance();
      setBalance(((response['wallet_balance'] ?? 0) as num).toDouble());
    } catch (e) {
      debugPrint('Wallet balance load failed: $e');
    }
  }

  /// Check if user has sufficient balance for chat (minimum 5 minutes)
  bool hasSufficientBalanceForChat(Astrologer astrologer) {
    final minimumRequired = calculateMinimumChatAmount(astrologer);
    return _currentBalance >= minimumRequired;
  }

  /// Check if user has sufficient balance for call (minimum 5 minutes)
  bool hasSufficientBalanceForCall(Astrologer astrologer, String callType) {
    final minimumRequired = calculateMinimumCallAmount(astrologer, callType);
    return _currentBalance >= minimumRequired;
  }

  /// 5 minutes of chat at the server's rate (admin chat route: (chat_rate || 30) * 5).
  double calculateMinimumChatAmount(Astrologer astrologer) => (astrologer.chatRate > 0 ? astrologer.chatRate : 30) * 5.0;

  /// 5 minutes of call at the server's rate (admin calls route: video_rate || call_rate || 10, voice call_rate || 8).
  double calculateMinimumCallAmount(Astrologer astrologer, String callType) {
    final call = astrologer.callRate;
    final rate = callType == 'video'
        ? (astrologer.videoRate > 0 ? astrologer.videoRate : (call > 0 ? call : 10.0))
        : (call > 0 ? call : 8.0);
    return rate * 5.0;
  }

  /// Get insufficient balance message for chat
  String getInsufficientChatBalanceMessage(Astrologer astrologer) {
    final required = calculateMinimumChatAmount(astrologer);
    final shortfall = required - _currentBalance;

    return 'Insufficient wallet balance!\n'
           'Required: ₹${required.toStringAsFixed(2)} (for 5 min chat)\n'
           'Current: ₹${_currentBalance.toStringAsFixed(2)}\n'
           'Add ₹${shortfall.toStringAsFixed(2)} to continue';
  }

  /// Get insufficient balance message for call
  String getInsufficientCallBalanceMessage(Astrologer astrologer, String callType) {
    final required = calculateMinimumCallAmount(astrologer, callType);
    final shortfall = required - _currentBalance;

    final callTypeText = callType == 'video' ? 'video call' : 'voice call';

    return 'Insufficient wallet balance!\n'
           'Required: ₹${required.toStringAsFixed(2)} (for 5 min $callTypeText)\n'
           'Current: ₹${_currentBalance.toStringAsFixed(2)}\n'
           'Add ₹${shortfall.toStringAsFixed(2)} to continue';
  }

  /// Format balance for display
  String get formattedBalance => '₹${_currentBalance.toStringAsFixed(2)}';

  /// Initialize wallet service (call this on app start)
  Future<void> initialize() async {
    await loadWalletBalance();
  }
}