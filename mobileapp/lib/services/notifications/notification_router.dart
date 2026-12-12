import 'package:material_ui/material_ui.dart';

import '../../main.dart' show navigatorKey;
import '../../screens/bookings/assigned_bookings.dart';
import '../../screens/bookings/my_bookings.dart';
import '../../screens/astrologer/astrologer_details.dart';
import '../../screens/profile/edit_session_rates.dart';
import '../../screens/seller/seller_home.dart';
import '../../screens/shop/orders_list.dart';
import '../../screens/shop/order_details.dart';
import '../../screens/seller/seller_orders.dart' show SellerOrderScreen;
import '../api/orders_api_service.dart';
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
  final type = data['type'];
  final orderId = '${data['order_id'] ?? ''}';
  // approval / account changes show on each role's home screen
  final home = toHome || const {'astrologer_approved', 'astrologer_rejected', 'account_update'}.contains(type) && data['review_id'] == null;
  final Widget? screen = switch (type) {
    'booking_update' when data['for'] == 'expert' => toHome ? null : const AstrologerBookingsScreen(),
    'booking_update' => const MyBookingsScreen(),
    'order_update' || 'order_placed' || 'order_shipped' || 'order_delivered' || 'seller_new_order'
        when u?.isMerch == true && orderId.isNotEmpty => SellerOrderScreen(orderId: orderId),
    'order_update' || 'order_placed' || 'order_shipped' || 'order_delivered' => u?.isMerch == true ? null : const OrdersListScreen(),
    'seller_new_order' || 'product_reviewed' => u?.isMerch == true ? null : const SellerHomeScreen(),
    'wallet_recharged' || 'withdrawal_processed' => const WalletScreen(),
    'rate_change_decided' => const EditSessionRatesScreen(),
    // new review: the astrologer's own public profile, where reviews are listed
    'account_update' when data['review_id'] != null && u != null => AstrologerDetailsScreen(astrologerId: u.id),
    _ => null,
  };
  if (screen == null && !home) return false;
  nav.popUntil((r) => r.isFirst);
  if (screen != null) nav.push(MaterialPageRoute(builder: (_) => screen));
  // customer order: the list first (so Back lands there), then that order once it loads
  if (screen is OrdersListScreen && orderId.isNotEmpty) {
    getIt<OrdersApiService>().getOrder(orderId).then((o) {
      if (o != null) nav.push(MaterialPageRoute(builder: (_) => OrderDetailsScreen(order: o)));
    });
  }
  return true;
}
