import '../common/utils/format.dart' show rupees;


class Product {
  final String id;
  final String name;
  final String description;
  final double price;
  final String category;
  final String? imageUrl;
  final List<String> images;
  final int stockQuantity;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
    this.imageUrl,
    this.images = const [],
    required this.stockQuantity,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    // Get images array - prefer gallery_images over legacy images field
    List<String> urls(dynamic l) => l is List ? [for (final e in l) if (e != null && '$e'.isNotEmpty) '$e'] : [];
    var imagesList = urls(json['gallery_images']);
    if (imagesList.isEmpty) imagesList = urls(json['images']);
    
    // Use featured_image if available, otherwise use first image from gallery_images array
    String? primaryImageUrl = (json['featured_image'] ?? json['image_url'])?.toString(); // fallback to old field for compatibility
    if ((primaryImageUrl == null || primaryImageUrl.isEmpty) && imagesList.isNotEmpty) {
      primaryImageUrl = imagesList.first;
    }
    
    // Validate that product_id exists - if not, this is a data integrity issue
    final productId = json['product_id']?.toString();
    if (productId == null || productId.isEmpty) {
      throw const FormatException('Product missing product_id'); // listFromJson skips these
    }
    
    return Product(
      id: productId,
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      price: num.tryParse('${json['price']}')?.toDouble() ?? 0.0,
      category: json['category']?.toString() ?? '',
      imageUrl: primaryImageUrl,
      images: imagesList,
      stockQuantity: num.tryParse('${json['stock_quantity']}')?.toInt() ?? 0,
      isActive: json['is_active'] == true,
      createdAt: DateTime.tryParse('${json['created_at'] ?? ''}') ?? DateTime.now(),
      updatedAt: DateTime.tryParse('${json['updated_at'] ?? ''}') ?? DateTime.now(),
    );
  }

  /// A list from the API; rows without a product_id are skipped so one bad row can't empty the list.
  static List<Product> listFromJson(dynamic list) => [
        if (list is List)
          for (final j in list)
            if (j is Map<String, dynamic> && '${j['product_id'] ?? ''}'.isNotEmpty) Product.fromJson(j),
      ];

  Map<String, dynamic> toJson() {
    return {
      'product_id': id, // Send product_id instead of _id
      'name': name,
      'description': description,
      'price': price,
      'category': category,
      'featured_image': imageUrl,
      'images': images,
      'stock_quantity': stockQuantity,
      'is_active': isActive,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  // Helper getters
  String get formattedPrice => rupees(price);
  
  String get shortDescription {
    if (description.length <= 100) return description;
    return '${description.substring(0, 97)}...';
  }
  
  bool get isInStock => stockQuantity > 0;
  
  String get stockText {
    if (stockQuantity == 0) return 'Out of Stock';
    if (stockQuantity <= 5) return 'Limited Stock';
    return 'In Stock';
  }
  
  /// The cover image, else the first gallery image.
  String? get fixedImageUrl => imageUrl?.isNotEmpty == true ? imageUrl : images.firstOrNull;
}