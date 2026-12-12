import '../common/utils/format.dart' show absoluteUrl;

double _num(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
String? _str(dynamic v) => (v == null || '$v'.trim().isEmpty) ? null : '$v'.trim();

/// A bookable puja or ved-mantra jaap (public GET /site/pooja_services | /site/mantra_services).
class PujaService {
  final String id;
  final String type; // 'puja' | 'mantra' (booking_type)
  final String nameEn, nameHi;
  final String? tagEn, tagHi; // puja category / mantra deity
  final String? subtitleEn;
  final String? durationEn, durationHi;
  final String? chants;
  final String? descriptionEn, descriptionHi;
  final String? imageUrl;
  final double price, originalPrice;
  final double? rating;

  const PujaService({
    required this.id,
    required this.type,
    required this.nameEn,
    required this.nameHi,
    this.tagEn,
    this.tagHi,
    this.subtitleEn,
    this.durationEn,
    this.durationHi,
    this.chants,
    this.descriptionEn,
    this.descriptionHi,
    this.imageUrl,
    required this.price,
    required this.originalPrice,
    this.rating,
  });

  factory PujaService.fromJson(Map<String, dynamic> j, String type) {
    final img = _str(j['image_url']);
    return PujaService(
      id: '${j['id']}',
      type: type,
      nameEn: _str(j['name_en']) ?? _str(j['name']) ?? 'Service',
      nameHi: _str(j['name']) ?? '',
      tagEn: _str(j['category_en']) ?? _str(j['deity_en']),
      tagHi: _str(j['category']) ?? _str(j['deity']),
      subtitleEn: _str(j['subtitle_en']),
      durationEn: _str(j['duration_en']),
      durationHi: _str(j['duration']),
      chants: _str(j['chants']),
      descriptionEn: _str(j['description_en']),
      descriptionHi: _str(j['description']),
      imageUrl: img == null ? null : absoluteUrl(img),
      price: _num(j['price']),
      originalPrice: _num(j['original_price']),
      rating: j['rating'] == null ? null : _num(j['rating']),
    );
  }

  bool get hasDiscount => originalPrice > price;

  /// "2-3 hours" for pujas, "11,000 chants" for mantra jaap.
  String? get detailLine => type == 'mantra' ? (chants != null ? '$chants chants' : null) : durationEn;
}

/// A customer booking (GET /bookings) or a pandit's assigned booking (GET /pandit/bookings).
class Booking {
  final String bookingId; // BK001
  final String type; // puja | mantra | consultation
  final String serviceName;
  final String customerName, customerPhone;
  final DateTime scheduledAt;
  final String? address, notes;
  final double amount, platformFee;
  final String status; // pending | assigned | confirmed | completed | cancelled
  final String paymentStatus; // pending | paid | refunded
  final String? assignedName;
  final String? cancelReason;
  /// Expert tapped Start (puja/consultation under way).
  final DateTime? startedAt;
  /// 15 min past the time and not started: the customer can call the expert and report it.
  final bool canReport;
  final String expertPhone;
  /// open | refunded | dismissed: the customer's report, if any.
  final String? issueStatus;

  const Booking({
    required this.bookingId,
    required this.type,
    required this.serviceName,
    required this.customerName,
    required this.customerPhone,
    required this.scheduledAt,
    this.address,
    this.notes,
    required this.amount,
    required this.platformFee,
    required this.status,
    required this.paymentStatus,
    this.assignedName,
    this.cancelReason,
    this.startedAt,
    this.canReport = false,
    this.expertPhone = '',
    this.issueStatus,
  });

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        bookingId: '${j['booking_id']}',
        type: '${j['booking_type'] ?? 'puja'}',
        serviceName: _str(j['service_name']) ?? 'Service',
        customerName: _str(j['customer_name']) ?? 'Customer',
        customerPhone: _str(j['customer_phone']) ?? '',
        scheduledAt: (DateTime.tryParse('${j['scheduled_at']}') ?? DateTime.now()).toLocal(),
        address: _str(j['address']),
        notes: _str(j['notes']),
        amount: _num(j['amount']),
        platformFee: _num(j['platform_fee']),
        status: _str(j['status']) ?? 'pending',
        paymentStatus: _str(j['payment_status']) ?? 'pending',
        assignedName: _str(j['assigned_username']) ?? _str(j['assigned_name']),
        cancelReason: _str(j['cancel_reason']),
        startedAt: DateTime.tryParse('${j['started_at']}')?.toLocal(),
        canReport: j['can_report'] == true,
        expertPhone: _str(j['expert_phone']) ?? '',
        issueStatus: j['issue'] is Map ? _str(j['issue']['status']) : null,
      );

  String get typeLabel => type == 'mantra' ? 'Mantra jaap' : (type == 'consultation' ? 'Consultation' : 'Puja');
  bool get customerCanCancel => status == 'pending' || status == 'assigned';
  bool get canPay => paymentStatus == 'pending' && (status == 'pending' || status == 'assigned');
  /// Start opens 30 min before the time (server rule in lib/bookings.ts).
  bool get canStart => status == 'confirmed' && startedAt == null && !scheduledAt.subtract(const Duration(minutes: 30)).isAfter(DateTime.now());
  bool get isLate => status == 'confirmed' && startedAt == null && expertPhone.isNotEmpty;
  double get panditEarning => (amount - platformFee).clamp(0, double.infinity).toDouble();
}
