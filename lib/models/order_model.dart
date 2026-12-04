// lib/models/order_model.dart
// ============================================================
// Đơn hàng hiển thị trên màn hình bản đồ nhận đơn của thợ
// (TechnicianHomeMapScreen), đọc từ document `jobs/{id}` do backend tạo
// (POST /api/jobs, xem jobController.js của backend):
//   serviceType, description, customerAddress, latitude, longitude,
//   estimatedPrice, paymentMethod ('CASH' | 'WALLET'), scheduledTime (ISO hoặc null),
//   jobType ('immediate' | 'scheduled'), depositAmount, flowType, status...
//
// Trạng thái luôn được chuẩn hóa qua JobStatus.normalize() nên đơn cũ còn
// giá trị viết thường ('pending', 'on_the_way'...) vẫn đọc đúng.
// ============================================================
import 'job_status.dart';
import 'nameplate_models.dart';

enum PaymentMethod { cash, online }

extension PaymentMethodX on PaymentMethod {
  /// Nhãn hiển thị trên thẻ đơn cho thợ.
  String get label => this == PaymentMethod.cash ? 'Thu tiền mặt' : 'Thanh toán online';

  /// Giá trị backend dùng (POST jobs {paymentMethod: 'WALLET' | 'CASH'}).
  String get apiValue => this == PaymentMethod.cash ? 'CASH' : 'WALLET';

  /// Backend mặc định 'CASH' khi thiếu trường.
  static PaymentMethod parse(dynamic raw) {
    final v = (raw ?? '').toString().trim().toUpperCase();
    if (v == 'WALLET' || v == 'ONLINE') return PaymentMethod.online;
    return PaymentMethod.cash;
  }
}

class OrderAddress {
  final String text;
  final double lat;
  final double lng;

  const OrderAddress({required this.text, required this.lat, required this.lng});

  /// Đơn thiếu tọa độ (0,0) không vẽ được lên bản đồ.
  bool get hasCoordinates => lat != 0 || lng != 0;
}

class OrderModel {
  final String id;
  final String customerId;
  final String customerName;
  final String serviceName;
  final String description;
  final OrderAddress address;
  final double distanceKm;
  final int estimatedPrice;
  final PaymentMethod paymentMethod;

  /// null = đơn gọi ngay (jobType 'immediate').
  final DateTime? scheduledTime;
  final bool isScheduled;
  final int depositAmount;
  final bool isDiagnostic;
  final String status;

  /// Dữ liệu gốc của document, truyền nguyên cho JobProgressScreen.
  final Map<String, dynamic> raw;

  const OrderModel({
    required this.id,
    required this.serviceName,
    required this.description,
    required this.address,
    required this.estimatedPrice,
    required this.paymentMethod,
    required this.status,
    this.customerId = '',
    this.customerName = '',
    this.distanceKm = 0,
    this.scheduledTime,
    this.isScheduled = false,
    this.depositAmount = 0,
    this.isDiagnostic = false,
    this.raw = const {},
  });

  factory OrderModel.fromFirestore(String id, Map<String, dynamic> data) {
    final jobType = (data['jobType'] ?? 'immediate').toString();
    return OrderModel(
      id: id,
      customerId: (data['customerId'] ?? '').toString(),
      customerName: (data['customerName'] ?? '').toString(),
      serviceName: _nonEmpty(data['serviceType'] ?? data['serviceName'], 'Dịch vụ sửa chữa'),
      description: _nonEmpty(data['description'], 'Không có mô tả'),
      address: OrderAddress(
        text: _nonEmpty(data['customerAddress'], 'Chưa có địa chỉ'),
        lat: _toDouble(data['latitude']),
        lng: _toDouble(data['longitude']),
      ),
      estimatedPrice: _toDouble(data['estimatedPrice']).round(),
      paymentMethod: PaymentMethodX.parse(data['paymentMethod']),
      scheduledTime: _toDateTime(data['scheduledTime']),
      isScheduled: jobType == 'scheduled',
      depositAmount: _toDouble(data['depositAmount']).round(),
      isDiagnostic: data['flowType'] == 'diagnostic',
      status: JobStatus.normalize(data['status']),
      raw: {...data, 'id': id},
    );
  }

  OrderModel copyWith({String? status, double? distanceKm}) => OrderModel(
        id: id,
        customerId: customerId,
        customerName: customerName,
        serviceName: serviceName,
        description: description,
        address: address,
        distanceKm: distanceKm ?? this.distanceKm,
        estimatedPrice: estimatedPrice,
        paymentMethod: paymentMethod,
        scheduledTime: scheduledTime,
        isScheduled: isScheduled,
        depositAmount: depositAmount,
        isDiagnostic: isDiagnostic,
        status: status ?? this.status,
        raw: status == null ? raw : {...raw, 'status': status},
      );

  bool get isPending => status == JobStatus.pending;

  /// Tóm tắt tem khách đã chụp: `jobs.nameplateSummary` (loại máy, hãng, model, công suất, điện áp — không serial).
  /// Đơn cũ chưa chuyển dữ liệu còn `jobs.nameplate`. null nếu chưa có.
  NameplateFields? get nameplate {
    final summary = NameplateFields.fromJson(raw['nameplateSummary']);
    if (!summary.isEmpty) return summary;
    final legacy = NameplateFields.fromJson(raw['nameplate']);
    return legacy.isEmpty ? null : legacy;
  }

  /// Đơn gọi ngay, hoặc hẹn trong vòng 2 giờ tới → marker màu cam.
  bool get isUrgent =>
      scheduledTime == null || scheduledTime!.difference(DateTime.now()).inMinutes <= 120;
}

String _nonEmpty(dynamic v, String fallback) {
  final s = (v ?? '').toString().trim();
  return s.isEmpty ? fallback : s;
}

double _toDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse((v ?? '').toString()) ?? 0;
}

/// scheduledTime có thể là chuỗi ISO (backend hiện tại), Timestamp hoặc DateTime.
DateTime? _toDateTime(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  try {
    // Timestamp của cloud_firestore có toDate(); tránh import để model không phụ thuộc Firebase.
    final dynamic d = (v as dynamic).toDate();
    if (d is DateTime) return d.toLocal();
  } catch (_) {}
  return DateTime.tryParse(v.toString())?.toLocal();
}
