import 'package:intl/intl.dart';
import '../../config/config.dart';

/// ₹ with Indian grouping; decimals only when there are any (₹1,500 / ₹1,500.5).
String rupees(num v) => '₹${NumberFormat.decimalPattern('en_IN').format(v % 1 == 0 ? v.toInt() : v)}';

/// Server paths like "uploads/x.jpg" → full URL on the API host; full URLs pass through.
String absoluteUrl(String url) => url.startsWith('http') ? url : '${Config.socketUrlSync}${url.startsWith('/') ? '' : '/'}$url';
