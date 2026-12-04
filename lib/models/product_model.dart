// lib/models/product_model.dart
import 'package:flutter/material.dart';

/// Model đại diện cho một sản phẩm trong Cửa hàng vật tư & dụng cụ.
class Product {
  final String id;
  final String name;
  final String category;
  final double price;
  final double? oldPrice; // Giá gốc trước khi giảm (null nếu không giảm giá)
  final double rating;
  final int soldCount;
  final IconData icon; // Icon minh họa — dùng khi chưa có ảnh thật
  final Color color;
  final String unit; // Đơn vị tính: cái, bộ, chai, cuộn,...
  final String description;

  // ── Ảnh sản phẩm thật (tuỳ chọn) ──
  // - imageAsset: đường dẫn ảnh đóng gói sẵn trong app, vd:
  //   'assets/images/products/tua_vit.jpg' (phải khai báo trong pubspec.yaml)
  // - imageUrl: link ảnh trên internet, vd ảnh từ Firebase Storage/CDN
  // Nếu cả 2 đều null thì card sẽ tự động hiển thị icon minh họa như cũ.
  final String? imageAsset;
  final String? imageUrl;

  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    this.oldPrice,
    required this.rating,
    required this.soldCount,
    required this.icon,
    required this.color,
    required this.unit,
    required this.description,
    this.imageAsset,
    this.imageUrl,
  });

  /// Phần trăm giảm giá (làm tròn), trả về 0 nếu không có giá gốc.
  int get discountPercent {
    if (oldPrice == null || oldPrice! <= price) return 0;
    return (((oldPrice! - price) / oldPrice!) * 100).round();
  }

  bool get hasDiscount => discountPercent > 0;

  /// Dựng Product từ 1 document Firestore (collection 'products') mà
  /// Admin thêm/sửa qua trang Quản lý sản phẩm. Vì Firestore không lưu
  /// được IconData/Color, ta tự tra icon + màu tương ứng theo tên danh
  /// mục (xem [ProductMockData.categories]) — nếu Admin gõ category lạ
  /// (không khớp danh sách chuẩn), sẽ dùng icon/màu mặc định an toàn.
  factory Product.fromFirestore(String id, Map<String, dynamic> data) {
    final categoryName = (data['category'] as String?) ?? 'Khác';
    final matchedCategory = ProductMockData.categories.firstWhere(
      (c) => c.name == categoryName,
      orElse: () => const ProductCategory(
        name: 'Khác',
        icon: Icons.inventory_2_rounded,
        color: Color(0xFF64748B),
      ),
    );

    double? parseOldPrice(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    return Product(
      id: id,
      name: (data['name'] as String?)?.trim() ?? 'Sản phẩm',
      category: categoryName,
      price: (data['price'] as num?)?.toDouble() ?? 0,
      oldPrice: parseOldPrice(data['oldPrice']),
      rating: (data['rating'] as num?)?.toDouble() ?? 5.0,
      soldCount: (data['soldCount'] as num?)?.toInt() ?? 0,
      icon: matchedCategory.icon,
      color: matchedCategory.color,
      unit: (data['unit'] as String?) ?? 'cái',
      description: (data['description'] as String?) ?? '',
      imageUrl: (data['imageUrl'] as String?),
    );
  }

  Product copyWith({
    String? id,
    String? name,
    String? category,
    double? price,
    double? oldPrice,
    double? rating,
    int? soldCount,
    IconData? icon,
    Color? color,
    String? unit,
    String? description,
    String? imageAsset,
    String? imageUrl,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      oldPrice: oldPrice ?? this.oldPrice,
      rating: rating ?? this.rating,
      soldCount: soldCount ?? this.soldCount,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      unit: unit ?? this.unit,
      description: description ?? this.description,
      imageAsset: imageAsset ?? this.imageAsset,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }
}

/// Model đại diện cho một danh mục sản phẩm hiển thị dạng icon cuộn ngang.
class ProductCategory {
  final String name;
  final IconData icon;
  final Color color;

  const ProductCategory({
    required this.name,
    required this.icon,
    required this.color,
  });
}

/// Kho dữ liệu mẫu (mock data) cho Cửa hàng vật tư & dụng cụ.
class ProductMockData {
  static const List<ProductCategory> categories = [
    ProductCategory(
        name: 'Tất cả',
        icon: Icons.apps_rounded,
        color: Color(0xFF00AEEF)),
    ProductCategory(
        name: 'Dụng cụ điện',
        icon: Icons.electrical_services_rounded,
        color: Color(0xFFF59E0B)),
    ProductCategory(
        name: 'Vật tư ngành nước',
        icon: Icons.plumbing_rounded,
        color: Color(0xFF3B82F6)),
    ProductCategory(
        name: 'Thiết bị lạnh',
        icon: Icons.ac_unit_rounded,
        color: Color(0xFF06B6D4)),
    ProductCategory(
        name: 'Phụ tùng thay thế',
        icon: Icons.settings_suggest_rounded,
        color: Color(0xFF8B5CF6)),
    ProductCategory(
        name: 'Hoá chất & Vệ sinh',
        icon: Icons.cleaning_services_rounded,
        color: Color(0xFF10B981)),
    ProductCategory(
        name: 'Dụng cụ cầm tay',
        icon: Icons.handyman_rounded,
        color: Color(0xFFEF4444)),
  ];

  static final List<Product> products = [
    // ── Dụng cụ điện ──
    Product(
      id: 'p001',
      name: 'Bộ tua vít đa năng 32 chi tiết',
      category: 'Dụng cụ điện',
      price: 129000,
      oldPrice: 189000,
      rating: 4.8,
      soldCount: 1240,
      icon: Icons.construction_rounded,
      color: const Color(0xFFF59E0B),
      unit: 'bộ',
      description: 'Bộ tua vít 32 chi tiết đa năng, thép hợp kim cứng cáp.',
    ),
    Product(
      id: 'p002',
      name: 'Mỏ lết điều chỉnh 10 inch',
      category: 'Dụng cụ điện',
      price: 85000,
      oldPrice: 110000,
      rating: 4.7,
      soldCount: 856,
      icon: Icons.build_rounded,
      color: const Color(0xFFF59E0B),
      unit: 'cái',
      description: 'Mỏ lết điều chỉnh thép crom vanadi, chống gỉ.',
    ),
    Product(
      id: 'p003',
      name: 'Đồng hồ đo điện vạn năng (Multimeter)',
      category: 'Dụng cụ điện',
      price: 245000,
      oldPrice: 320000,
      rating: 4.9,
      soldCount: 632,
      icon: Icons.speed_rounded,
      color: const Color(0xFFF59E0B),
      unit: 'cái',
      description: 'Đo điện áp, dòng điện, điện trở chính xác cao.',
    ),
    Product(
      id: 'p004',
      name: 'Máy khoan cầm tay 2 chức năng',
      category: 'Dụng cụ điện',
      price: 590000,
      oldPrice: 750000,
      rating: 4.8,
      soldCount: 415,
      icon: Icons.hardware_rounded,
      color: const Color(0xFFF59E0B),
      unit: 'cái',
      description: 'Máy khoan búa 2 chức năng công suất 650W.',
    ),
    Product(
      id: 'p005',
      name: 'Bút thử điện cảm ứng',
      category: 'Dụng cụ điện',
      price: 35000,
      oldPrice: null,
      rating: 4.6,
      soldCount: 2103,
      icon: Icons.bolt_rounded,
      color: const Color(0xFFF59E0B),
      unit: 'cái',
      description: 'Bút thử điện cảm ứng không tiếp xúc, có đèn báo.',
    ),
    Product(
      id: 'p006',
      name: 'Kìm tuốt dây điện đa năng',
      category: 'Dụng cụ điện',
      price: 68000,
      oldPrice: 89000,
      rating: 4.7,
      soldCount: 728,
      icon: Icons.content_cut_rounded,
      color: const Color(0xFFF59E0B),
      unit: 'cái',
      description: 'Kìm tuốt dây điện đa năng, cắt và bấm cos tiện lợi.',
    ),

    // ── Vật tư ngành nước ──
    Product(
      id: 'p007',
      name: 'Vòi xịt tăng áp rửa xe/vệ sinh',
      category: 'Vật tư ngành nước',
      price: 95000,
      oldPrice: 135000,
      rating: 4.6,
      soldCount: 980,
      icon: Icons.water_drop_rounded,
      color: const Color(0xFF3B82F6),
      unit: 'cái',
      description: 'Vòi xịt tăng áp đa chế độ, chống rò rỉ.',
    ),
    Product(
      id: 'p008',
      name: 'Dây dẫn nước inox 304 (1m2)',
      category: 'Vật tư ngành nước',
      price: 42000,
      oldPrice: 55000,
      rating: 4.7,
      soldCount: 1345,
      icon: Icons.linear_scale_rounded,
      color: const Color(0xFF3B82F6),
      unit: 'sợi',
      description: 'Dây cấp nước inox 304 chịu áp lực cao, bền bỉ.',
    ),
    Product(
      id: 'p009',
      name: 'Băng tan cao su chống thấm (khổ lớn)',
      category: 'Vật tư ngành nước',
      price: 28000,
      oldPrice: null,
      rating: 4.5,
      soldCount: 640,
      icon: Icons.blur_circular_rounded,
      color: const Color(0xFF3B82F6),
      unit: 'cuộn',
      description: 'Băng tan cao su tự dính, chống thấm mối nối ống nước.',
    ),
    Product(
      id: 'p010',
      name: 'Lưới lọc máy giặt chống rác',
      category: 'Vật tư ngành nước',
      price: 19000,
      oldPrice: 25000,
      rating: 4.4,
      soldCount: 512,
      icon: Icons.filter_alt_rounded,
      color: const Color(0xFF3B82F6),
      unit: 'cái',
      description: 'Lưới lọc rác cho máy giặt, dễ dàng vệ sinh, tái sử dụng.',
    ),

    // ── Thiết bị lạnh ──
    Product(
      id: 'p011',
      name: 'Tụ điện máy lạnh 35uF',
      category: 'Thiết bị lạnh',
      price: 55000,
      oldPrice: 72000,
      rating: 4.6,
      soldCount: 389,
      icon: Icons.battery_charging_full_rounded,
      color: const Color(0xFF06B6D4),
      unit: 'cái',
      description: 'Tụ điện khởi động máy nén máy lạnh, độ bền cao.',
    ),
    Product(
      id: 'p012',
      name: 'Rơ le nhiệt tủ lạnh',
      category: 'Thiết bị lạnh',
      price: 47000,
      oldPrice: 60000,
      rating: 4.5,
      soldCount: 276,
      icon: Icons.thermostat_rounded,
      color: const Color(0xFF06B6D4),
      unit: 'cái',
      description: 'Rơ le nhiệt bảo vệ máy nén tủ lạnh, tự động ngắt.',
    ),
    Product(
      id: 'p013',
      name: 'Chai xịt tẩy rửa dàn lạnh điều hòa',
      category: 'Thiết bị lạnh',
      price: 65000,
      oldPrice: 85000,
      rating: 4.8,
      soldCount: 1520,
      icon: Icons.cleaning_services_rounded,
      color: const Color(0xFF06B6D4),
      unit: 'chai',
      description: 'Dung dịch tẩy rửa dàn lạnh, khử mùi, diệt khuẩn.',
    ),
    Product(
      id: 'p014',
      name: 'Keo tản nhiệt CPU/linh kiện điện tử',
      category: 'Thiết bị lạnh',
      price: 32000,
      oldPrice: null,
      rating: 4.6,
      soldCount: 445,
      icon: Icons.grain_rounded,
      color: const Color(0xFF06B6D4),
      unit: 'tuýp',
      description: 'Keo tản nhiệt hiệu suất cao cho thiết bị điện tử.',
    ),

    // ── Phụ tùng thay thế / hóa chất khác ──
    Product(
      id: 'p015',
      name: 'Băng keo điện Nano cách điện',
      category: 'Phụ tùng thay thế',
      price: 15000,
      oldPrice: 20000,
      rating: 4.7,
      soldCount: 3210,
      icon: Icons.circle_rounded,
      color: const Color(0xFF8B5CF6),
      unit: 'cuộn',
      description: 'Băng keo điện chống cháy, cách điện tốt, dẻo dai.',
    ),
    Product(
      id: 'p016',
      name: 'Chai xịt chống gỉ RP7 đa năng',
      category: 'Hoá chất & Vệ sinh',
      price: 58000,
      oldPrice: 75000,
      rating: 4.8,
      soldCount: 1890,
      icon: Icons.opacity_rounded,
      color: const Color(0xFF10B981),
      unit: 'chai',
      description: 'Dung dịch chống gỉ sét, bôi trơn đa năng RP7.',
    ),
  ];
}
