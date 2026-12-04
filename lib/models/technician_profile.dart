// lib/models/technician_profile.dart
// Hồ sơ CÔNG KHAI của thợ + quan hệ "thợ cũ / thợ thân thiết" với khách đang xem.
// Dữ liệu do backend tính (GET /api/technicians/...), xem loyaltyService.js — app chỉ hiển thị.

/// Cấp quan hệ khách–thợ (server tính từ lịch sử đơn thật).
enum LoyaltyLevel { none, regular, loyal }

LoyaltyLevel _parseLevel(dynamic v) {
  switch (v) {
    case 'loyal':
      return LoyaltyLevel.loyal;
    case 'regular':
      return LoyaltyLevel.regular;
    default:
      return LoyaltyLevel.none;
  }
}

num _num(dynamic v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

DateTime? _date(dynamic v) {
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  if (v is String) return DateTime.tryParse(v);
  return null;
}

/// Chính sách thợ cũ / thợ thân thiết đang áp dụng (mặc định khớp DEFAULT_POLICY của backend).
class LoyaltyPolicy {
  final int regularMinJobs;
  final int loyalMinJobs;
  final double loyalMinAvgRating;
  final int relationshipWindowDays;
  final int preferredWindowSeconds;
  final double loyalCommissionDiscount;
  final int loyalMinWarrantyDays;

  const LoyaltyPolicy({
    this.regularMinJobs = 1,
    this.loyalMinJobs = 3,
    this.loyalMinAvgRating = 4,
    this.relationshipWindowDays = 365,
    this.preferredWindowSeconds = 120,
    this.loyalCommissionDiscount = 0.02,
    this.loyalMinWarrantyDays = 30,
  });

  factory LoyaltyPolicy.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const LoyaltyPolicy();
    const d = LoyaltyPolicy();
    return LoyaltyPolicy(
      regularMinJobs: j['regularMinJobs'] is num ? (j['regularMinJobs'] as num).toInt() : d.regularMinJobs,
      loyalMinJobs: j['loyalMinJobs'] is num ? (j['loyalMinJobs'] as num).toInt() : d.loyalMinJobs,
      loyalMinAvgRating: j['loyalMinAvgRating'] is num ? (j['loyalMinAvgRating'] as num).toDouble() : d.loyalMinAvgRating,
      relationshipWindowDays: j['relationshipWindowDays'] is num ? (j['relationshipWindowDays'] as num).toInt() : d.relationshipWindowDays,
      preferredWindowSeconds: j['preferredWindowSeconds'] is num ? (j['preferredWindowSeconds'] as num).toInt() : d.preferredWindowSeconds,
      loyalCommissionDiscount: j['loyalCommissionDiscount'] is num ? (j['loyalCommissionDiscount'] as num).toDouble() : d.loyalCommissionDiscount,
      loyalMinWarrantyDays: j['loyalMinWarrantyDays'] is num ? (j['loyalMinWarrantyDays'] as num).toInt() : d.loyalMinWarrantyDays,
    );
  }

  /// "2 phút" / "90 giây"
  String get preferredWindowLabel {
    final s = preferredWindowSeconds;
    return s >= 60 && s % 60 == 0 ? '${s ~/ 60} phút' : '$s giây';
  }

  String get commissionDiscountLabel => '${(loyalCommissionDiscount * 100).toStringAsFixed(loyalCommissionDiscount * 100 % 1 == 0 ? 0 : 1)}%';
}

class TechRelationship {
  final LoyaltyLevel level;
  final int completedJobs;
  final double? avgRating;
  final DateTime? lastJobAt;
  final String? lastServiceType;
  final String? blockedReason; // 'DISPUTE' | 'LOW_RATING' | null

  const TechRelationship({
    this.level = LoyaltyLevel.none,
    this.completedJobs = 0,
    this.avgRating,
    this.lastJobAt,
    this.lastServiceType,
    this.blockedReason,
  });

  factory TechRelationship.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const TechRelationship();
    return TechRelationship(
      level: _parseLevel(j['level']),
      completedJobs: _num(j['completedJobs']).toInt(),
      avgRating: j['avgRating'] is num ? (j['avgRating'] as num).toDouble() : null,
      lastJobAt: _date(j['lastJobAt']),
      lastServiceType: j['lastServiceType'] as String?,
      blockedReason: j['blockedReason'] as String?,
    );
  }

  bool get isPrevious => level != LoyaltyLevel.none;
}

class TechReview {
  final int rating;
  final String review;
  final String serviceType;
  final String customerName;
  final DateTime? at;

  const TechReview({required this.rating, required this.review, required this.serviceType, required this.customerName, this.at});

  factory TechReview.fromJson(Map<String, dynamic> j) => TechReview(
        rating: _num(j['rating']).toInt(),
        review: (j['review'] ?? '').toString(),
        serviceType: (j['serviceType'] ?? '').toString(),
        customerName: (j['customerName'] ?? 'Khách hàng').toString(),
        at: _date(j['at']),
      );
}

class TechnicianProfile {
  final String id;
  final String name;
  final String? avatar;
  final String bio;
  final List<String> serviceTypes;
  final double rating;
  final int ratingCount;
  final int completedJobs;
  final bool isOnline;
  final bool isActive;
  final TechRelationship? relationship;
  final bool canRebook;
  final List<TechReview> reviews;

  const TechnicianProfile({
    required this.id,
    required this.name,
    this.avatar,
    this.bio = '',
    this.serviceTypes = const [],
    this.rating = 0,
    this.ratingCount = 0,
    this.completedJobs = 0,
    this.isOnline = false,
    this.isActive = true,
    this.relationship,
    this.canRebook = false,
    this.reviews = const [],
  });

  factory TechnicianProfile.fromJson(Map<String, dynamic> j) => TechnicianProfile(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? 'Thợ').toString(),
        avatar: (j['avatar'] as String?)?.trim().isEmpty ?? true ? null : (j['avatar'] as String).trim(),
        bio: (j['bio'] ?? '').toString(),
        serviceTypes: (j['serviceTypes'] as List? ?? const []).whereType<String>().toList(),
        rating: _num(j['rating']).toDouble(),
        ratingCount: _num(j['ratingCount']).toInt(),
        completedJobs: _num(j['completedJobs']).toInt(),
        isOnline: j['isOnline'] == true,
        isActive: j['isActive'] != false,
        relationship: j['relationship'] is Map ? TechRelationship.fromJson(Map<String, dynamic>.from(j['relationship'])) : null,
        canRebook: j['canRebook'] == true,
        reviews: (j['reviews'] as List? ?? const [])
            .whereType<Map>()
            .map((r) => TechReview.fromJson(Map<String, dynamic>.from(r)))
            .toList(),
      );

  LoyaltyLevel get level => relationship?.level ?? LoyaltyLevel.none;

  /// Chữ cái đầu để làm ảnh đại diện dự phòng: "Nguyễn Văn An" → "A".
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return String.fromCharCode(parts.last.runes.first).toUpperCase();
  }
}
