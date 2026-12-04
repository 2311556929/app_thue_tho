import 'package:cloud_firestore/cloud_firestore.dart';

class Job {
  String id;
  final String customerId;
  final String serviceType;
  final String description;
  final String? imagePath;
  final double latitude;
  final double longitude;
  final String customerName;
  // [6B] Không còn customerPhone: số điện thoại không nằm trong đơn (ai đăng nhập cũng đọc được đơn).
  // Muốn gọi thì hỏi server: ContactService.callForJob.
  final String customerAddress;
  final String status;
  final DateTime createdAt;
  final DateTime? scheduledTime;
  final double? estimatedPrice;
  // ── THÊM (nâng cấp Ví/Cọc/Hoa hồng): loại đơn và thông tin cọc ──
  // 'immediate' = đặt đơn thường (tức thời) | 'scheduled' = đặt lịch hẹn
  // (phụ phí +10%, có cọc 10%, xem backend jobController.js)
  final String jobType;
  final double? basePrice;
  final double? depositAmount;
  final String? customerDepositStatus; // null | 'held' | 'refunded' | 'forfeited'
  final String? providerDepositStatus;
  // ── Luồng "Chẩn đoán 3 lớp" ──
  final String? flowType; // null/'classic' | 'diagnostic'
  final String? estimateStatus; // null | 'pending_customer' | 'approved' | 'rejected'
  // ── Đặt lại thợ cũ (server ghi, xem loyaltyService.js) ──
  final String? preferredTechnicianId; // khách mời riêng thợ này trước
  final String? loyaltyLevel; // null | 'regular' (thợ cũ) | 'loyal' (thợ thân thiết)
  final int loyaltyMinWarrantyDays; // bảo hành tối thiểu server áp cho đơn thân thiết

  Job({
    required this.id,
    required this.customerId,
    required this.serviceType,
    required this.description,
    this.imagePath,
    required this.latitude,
    required this.longitude,
    required this.customerName,
    required this.customerAddress,
    this.status = 'pending',
    required this.createdAt,
    this.scheduledTime,
    this.estimatedPrice,
    this.jobType = 'immediate',
    this.basePrice,
    this.depositAmount,
    this.customerDepositStatus,
    this.providerDepositStatus,
    this.flowType,
    this.estimateStatus,
    this.preferredTechnicianId,
    this.loyaltyLevel,
    this.loyaltyMinWarrantyDays = 0,
  });

  factory Job.fromJson(Map<String, dynamic> json, String docId) {
    DateTime parsedCreatedAt = DateTime.now();
    if (json['createdAt'] != null) {
      parsedCreatedAt = (json['createdAt'] as Timestamp).toDate();
    }

    DateTime? parsedScheduledTime;
    if (json['scheduledTime'] != null) {
      if (json['scheduledTime'] is Timestamp) {
        parsedScheduledTime = (json['scheduledTime'] as Timestamp).toDate();
      } else {
        parsedScheduledTime = DateTime.tryParse(json['scheduledTime'].toString());
      }
    }

    return Job(
      id: docId,
      customerId: json['customerId'] ?? '',
      serviceType: json['serviceType'] ?? '',
      description: json['description'] ?? '',
      imagePath: json['imagePath'],
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      customerName: json['customerName'] ?? '',
      customerAddress: json['customerAddress'] ?? '',
      status: json['status'] ?? 'pending',
      createdAt: parsedCreatedAt,
      scheduledTime: parsedScheduledTime,
      estimatedPrice: (json['estimatedPrice'] ?? 0).toDouble(), // ✅
      jobType: json['jobType'] ?? 'immediate',
      basePrice: json['basePrice'] != null ? (json['basePrice'] as num).toDouble() : null,
      depositAmount: json['depositAmount'] != null ? (json['depositAmount'] as num).toDouble() : null,
      customerDepositStatus: json['customerDepositStatus'],
      providerDepositStatus: json['providerDepositStatus'],
      flowType: json['flowType'],
      estimateStatus: json['estimateStatus'],
      preferredTechnicianId: json['preferredTechnicianId'] as String?,
      loyaltyLevel: json['loyalty'] is Map ? (json['loyalty'] as Map)['level'] as String? : null,
      loyaltyMinWarrantyDays: json['loyalty'] is Map && (json['loyalty'] as Map)['minWarrantyDays'] is num
          ? ((json['loyalty'] as Map)['minWarrantyDays'] as num).toInt()
          : 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'customerId': customerId,
      'serviceType': serviceType,
      'description': description,
      'imagePath': imagePath,
      'latitude': latitude,
      'longitude': longitude,
      'customerName': customerName,
      'customerAddress': customerAddress,
      'status': status,
      'createdAt': Timestamp.fromDate(createdAt),
      'scheduledTime': scheduledTime != null ? Timestamp.fromDate(scheduledTime!) : null,
      'estimatedPrice': estimatedPrice,
      'jobType': jobType,
      'basePrice': basePrice,
      'depositAmount': depositAmount,
    };
  }
}