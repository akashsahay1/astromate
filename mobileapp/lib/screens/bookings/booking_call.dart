import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/utils/error_handler.dart';
import '../../models/booking.dart';
import '../../services/call/call_service.dart';
import '../consultation/active_call.dart';

bool _starting = false; // one tap = one call

/// Free in-app call with the other side of a booking (customer ↔ pandit/astrologer). No phone numbers.
Future<void> startBookingCall(BuildContext context, Booking b, String name) async {
  if (_starting) return;
  _starting = true;
  showAmToast(context, 'Calling $name…', duration: const Duration(seconds: 1));
  try {
    final callData = await CallService.instance.startBookingCall(b.bookingId);
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ActiveCallScreen(callData: callData)));
  } catch (e) {
    if (context.mounted) {
      showAmToast(context, ErrorHandler.handleError(e, context: 'call').userMessage, tone: AmTone.danger);
    }
  } finally {
    _starting = false;
  }
}
