/// API paths (relative to Config.baseUrl, which ends in /api).
class ApiEndpoints {
  static const String products = '/products';
  static String productById(String id) => '$products/$id';
  static const String cart = '/cart';
  static const String orders = '/orders';
  static String orderById(String id) => '$orders/$id';
  static const String addresses = '/addresses';

  static const String chat = '/chat';
  static String chatById(String id) => '$chat/$id';
  static const String chatMessages = '/chat/messages';
  static const String chatAttachments = '/chat/attachments';
  static const String calls = '/calls';
  static const String sessions = '/sessions';
  static const String updateFcmToken = '/notifications/fcm-token';

  static const String register = '/auth/register';
  static const String login = '/auth/login';
  static const String sendOtp = '/auth/send-otp';
  static const String verifyOtp = '/auth/verify-otp';
  static const String logout = '/auth/logout';

  static const String userWalletBalance = '/users/wallet/balance';
  static const String userWalletTransactions = '/users/wallet/transactions';
  static const String customerConsultationsHistory = '/customers/consultations/history';

  static const String astrologerDashboard = '/astrologers/dashboard';
  static const String astrologerConsultations = '/astrologers/consultations';
  static const String astrologerPayouts = '/astrologers/payouts';
  static const String astrologersAvailable = '/astrologers/available';
  static String astrologerProfileById(String id) => '/users/$id/profile';
  static const String publicAstrologerOptions = '/public/astrologer-options';

  static const String reportError = '/reports/errors';
}
