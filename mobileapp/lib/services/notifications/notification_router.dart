import 'package:material_ui/material_ui.dart';

import '../../main.dart' show navigatorKey;
import '../../screens/bookings/assigned_bookings.dart';
import '../../screens/bookings/my_bookings.dart';
import '../../screens/notifications/notifications.dart';
import '../../screens/profile/edit_session_rates.dart';
import '../../screens/seller/seller_home.dart';
import '../../screens/shop/orders_list.dart';
import '../../screens/wallet/wallet.dart';
import '../auth/auth_service.dart';
import '../service_locator.dart';

/// Opens the right screen for a tapped booking / order / product / wallet / payout alert, for every
/// role (pandits and sellers have their own home screens). Returns false for types it doesn't own
/// (calls, chats), which the home screen handles.
bool openFromNotification(Map<String, dynamic> data) {
  final nav = navigatorKey.currentState;
  if (nav == null) return false;
  final u = getIt<AuthService>().currentUser;
  final toHome = u?.isPandit == true || u?.isMerch == true; // their home screen is the bookings / orders list
  final Widget? screen = switch (data['type']) {
    'booking_update' when data['for'] == 'expert' => toHome ? null : const AstrologerBookingsScreen(),
    'booking_update' => const MyBookingsScreen(),
    'order_update' || 'order_placed' || 'order_shipped' || 'order_delivered' => u?.isMerch == true ? null : const OrdersListScreen(),
    'seller_new_order' || 'product_reviewed' => u?.isMerch == true ? null : const SellerHomeScreen(),
    'wallet_recharged' => const WalletScreen(),
    'rate_change_decided' => const EditSessionRatesScreen(),
    'withdrawal_processed' || 'astrologer_approved' || 'astrologer_rejected' || 'account_update' => const NotificationsScreen(),
    _ => null,
  };
  if (screen == null && !toHome) return false;
  nav.popUntil((r) => r.isFirst);
  if (screen != null) nav.push(MaterialPageRoute(builder: (_) => screen));
  return true;
}
