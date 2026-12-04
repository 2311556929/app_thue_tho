// Đơn mời thợ đọc qua GET /api/jobs/pending: Timestamp Firestore đến dưới dạng JSON
// `{_seconds, _nanoseconds}`, phải đổi được sang DateTime để sắp xếp / hiện "x phút".
import 'package:appthuetho/models/order_model.dart';
import 'package:appthuetho/services/job_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('JobService.parseApiDate', () {
    test('Timestamp tuần tự hóa {_seconds, _nanoseconds}', () {
      final d = JobService.parseApiDate({'_seconds': 1764756000, '_nanoseconds': 500000000});
      expect(d, DateTime.fromMillisecondsSinceEpoch(1764756000 * 1000));
    });

    test('chuỗi ISO, số mili-giây, DateTime và null', () {
      expect(JobService.parseApiDate('2026-12-03T10:00:00Z'), DateTime.utc(2026, 12, 3, 10).toLocal());
      expect(JobService.parseApiDate(1764756000000), DateTime.fromMillisecondsSinceEpoch(1764756000000));
      final now = DateTime.now();
      expect(JobService.parseApiDate(now), now);
      expect(JobService.parseApiDate(null), isNull);
      expect(JobService.parseApiDate({'khác': 1}), isNull);
      expect(JobService.parseApiDate('không phải ngày'), isNull);
    });
  });

  test('OrderModel đọc được một dòng của /api/jobs/pending (không có serial, có nameplateSummary)', () {
    final row = <String, dynamic>{
      'id': 'job1',
      'customerId': 'c1',
      'customerName': 'Khách Test',
      'serviceType': 'Sửa tủ lạnh',
      'customerAddress': '1 Lê Lợi, Q1',
      'latitude': 10.77,
      'longitude': 106.7,
      'estimatedPrice': 250000,
      'status': 'PENDING',
      'createdAt': JobService.parseApiDate({'_seconds': 1764756000, '_nanoseconds': 0}),
      'scheduledTime': '2026-12-04T08:00:00.000Z',
      'nameplateSummary': {'deviceType': 'Sửa tủ lạnh', 'brand': 'Samsung'},
    };
    final o = OrderModel.fromFirestore(row['id'] as String, row);
    expect(o.id, 'job1');
    expect(o.isPending, isTrue);
    expect(o.address.lat, 10.77);
    expect(o.scheduledTime, DateTime.utc(2026, 12, 4, 8).toLocal());
    // Chip thông số trên bản đồ đọc nameplateSummary (tem đầy đủ nằm ở job_nameplates, chỉ server đọc).
    expect(o.nameplate?.brand, 'Samsung');
    expect(o.nameplate?.serialNumber, isNull, reason: 'API không trả serial cho thợ chưa nhận đơn');
  });
}
