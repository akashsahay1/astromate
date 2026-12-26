import 'address.dart';
import '../common/utils/format.dart' show rupees;

enum PaymentStatus { pending, completed, failed, refunded }

enum OrderStatus {
  pending,
  confirmed,
  processing,
  shipped,
  outForDelivery,
  delivered,
  cancelled,
  refunded,
}

enum PaymentMethod {
  razorpay,
  wallet,
  cod, // Cash on Delivery
}

class OrderItem {
  final String productId;
  final String productName;
  final double productPrice;
  final String? productImage;
  final String category;
  final int quantity;
  final double totalPrice;
  // Seller-fulfilled items ship on their own: pending | packed | shipped | delivered (null for shop items)
  final String? fulfilmentStatus;
  final String? trackingNumber;
  final String? courier;

  OrderItem({
    required this.productId,
    required this.productName,
    required this.productPrice,
    this.productImage,
    required this.category,
    required this.quantity,
    required this.totalPrice,
    this.fulfilmentStatus,
    this.trackingNumber,
    this.courier,
  });

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    return OrderItem(
      productId: json['product_id'] ?? '',
      productName: json['product_name'] ?? '',
      // Handle multiple price field names from API
      productPrice: (json['price'] as num?)?.toDouble() ?? 
                   (json['product_price'] as num?)?.toDouble() ?? 
                   (json['price_at_time'] as num?)?.toDouble() ?? 0.0,
      productImage: json['product_image'],
      category: json['category'] ?? '',
      quantity: json['quantity'] ?? 1,
      totalPrice: (json['total_price'] as num?)?.toDouble() ?? 0.0,
      fulfilmentStatus: json['fulfilment_status'],
      trackingNumber: json['tracking_number'],
      courier: json['courier'],
    );
  }

  String get formattedTotalPrice => rupees(totalPrice);
}

class Order {
  final String? id;
  final String? orderNumber;
  final String userId;
  final List<OrderItem> items;
  final double subtotal;
  final double shippingCost;
  final double taxAmount;
  /// 'exclusive' = GST added on top (UPI/card), 'wallet' = paid at recharge, null = older order with GST inside the price
  final String? gstMode;
  final double? gstRate;
  final double totalAmount;
  final OrderStatus status;
  final PaymentStatus paymentStatus;
  final PaymentMethod paymentMethod;
  final String? paymentId;
  final String? razorpayOrderId;
  final Address shippingAddress;
  final Address? billingAddress;
  final DateTime? orderDate;
  final DateTime? deliveredDate;
  final String? trackingNumber;
  final String? notes;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Order({
    this.id,
    this.orderNumber,
    required this.userId,
    required this.items,
    required this.subtotal,
    required this.shippingCost,
    required this.taxAmount,
    this.gstMode,
    this.gstRate,
    required this.totalAmount,
    required this.status,
    required this.paymentStatus,
    required this.paymentMethod,
    this.paymentId,
    this.razorpayOrderId,
    required this.shippingAddress,
    this.billingAddress,
    this.orderDate,
    this.deliveredDate,
    this.trackingNumber,
    this.notes,
    this.createdAt,
    this.updatedAt,
  });

  factory Order.fromJson(Map<String, dynamic> json) {
    return Order(
      id: json['_id'],
      orderNumber: json['order_number'],
      userId: json['user_id'] ?? '',
      items: (json['items'] as List<dynamic>?)
          ?.map((item) => OrderItem.fromJson(item))
          .toList() ?? [],
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
      shippingCost: (json['shipping_cost'] as num?)?.toDouble() ?? 0.0,
      taxAmount: (json['tax_amount'] as num?)?.toDouble() ?? 0.0,
      gstMode: json['gst_mode'] as String?,
      gstRate: (json['gst_rate'] as num?)?.toDouble(),
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      status: _parseOrderStatus(json['status']),
      paymentStatus: _parsePaymentStatus(json['payment_status']),
      paymentMethod: _parsePaymentMethod(json['payment_method']),
      paymentId: json['payment_id'],
      razorpayOrderId: json['razorpay_order_id'],
      shippingAddress: Address.fromJson(json['shipping_address']),
      billingAddress: json['billing_address'] != null 
          ? Address.fromJson(json['billing_address'])
          : null,
      orderDate: json['order_date'] != null 
          ? DateTime.tryParse(json['order_date'])
          : null,
      // The server sends delivered_at
      deliveredDate: DateTime.tryParse('${json['delivered_at'] ?? json['delivered_date'] ?? ''}'),
      trackingNumber: json['tracking_number'],
      notes: json['notes'],
      createdAt: json['created_at'] != null 
          ? DateTime.tryParse(json['created_at'])
          : null,
      updatedAt: json['updated_at'] != null 
          ? DateTime.tryParse(json['updated_at'])
          : null,
    );
  }

  static OrderStatus _parseOrderStatus(String? status) {
    switch (status?.toLowerCase()) {
      case 'pending':
        return OrderStatus.pending;
      case 'confirmed':
        return OrderStatus.confirmed;
      case 'processing':
        return OrderStatus.processing;
      case 'shipped':
        return OrderStatus.shipped;
      case 'out_for_delivery':
      case 'outfordelivery':
        return OrderStatus.outForDelivery;
      case 'delivered':
        return OrderStatus.delivered;
      case 'cancelled':
        return OrderStatus.cancelled;
      case 'refunded':
        return OrderStatus.refunded;
      default:
        return OrderStatus.pending;
    }
  }

  static PaymentStatus _parsePaymentStatus(String? status) {
    switch (status?.toLowerCase()) {
      case 'pending':
      case 'awaiting_payment':
      case 'pending_payment':
        return PaymentStatus.pending;
      case 'completed':
      case 'paid':
      case 'success':
        return PaymentStatus.completed;
      case 'failed':
      case 'payment_failed':
        return PaymentStatus.failed;
      case 'refunded':
        return PaymentStatus.refunded;
      default:
        return PaymentStatus.pending;
    }
  }

  static PaymentMethod _parsePaymentMethod(String? method) {
    switch (method?.toLowerCase()) {
      case 'razorpay':
        return PaymentMethod.razorpay;
      case 'wallet':
        return PaymentMethod.wallet;
      case 'cod':
        return PaymentMethod.cod;
      default:
        return PaymentMethod.razorpay;
    }
  }

  // Getters
  int get totalItems => items.fold(0, (sum, item) => sum + item.quantity);
  String get formattedSubtotal => rupees(subtotal);
  String get formattedShipping => rupees(shippingCost);
  String get formattedTax => rupees(taxAmount);
  String get formattedTotal => rupees(totalAmount);
  
  String get statusDisplayName {
    switch (status) {
      case OrderStatus.pending:
        return 'Pending';
      case OrderStatus.confirmed:
        return 'Confirmed';
      case OrderStatus.processing:
        return 'Processing';
      case OrderStatus.shipped:
        return 'Shipped';
      case OrderStatus.outForDelivery:
        return 'Out for Delivery';
      case OrderStatus.delivered:
        return 'Delivered';
      case OrderStatus.cancelled:
        return 'Cancelled';
      case OrderStatus.refunded:
        return 'Refunded';
    }
  }

  String get paymentStatusDisplayName {
    switch (paymentStatus) {
      case PaymentStatus.pending:
        return 'Payment Pending';
      case PaymentStatus.completed:
        return 'Payment Completed';
      case PaymentStatus.failed:
        return 'Payment Failed';
      case PaymentStatus.refunded:
        return 'Refunded';
    }
  }

  String get paymentMethodDisplayName {
    switch (paymentMethod) {
      case PaymentMethod.razorpay:
        return 'Online Payment';
      case PaymentMethod.wallet:
        return 'Wallet Payment';
      case PaymentMethod.cod:
        return 'Cash on Delivery';
    }
  }

  /// Same rule as the server (lib/orders.ts cancelOrderByCustomer): until the order or any seller item ships.
  bool get canBeCancelled =>
      const [OrderStatus.pending, OrderStatus.confirmed, OrderStatus.processing].contains(status) &&
      !items.any((i) => i.fulfilmentStatus == 'shipped' || i.fulfilmentStatus == 'delivered');

  bool get isCancelled {
    return status == OrderStatus.cancelled;
  }

  String get formattedOrderDate {
    // Every order must have a date - use orderDate or createdAt
    final date = orderDate ?? createdAt ?? DateTime.now();
    return '${date.day}/${date.month}/${date.year}';
  }
}