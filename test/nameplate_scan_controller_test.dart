import 'package:appthuetho/controllers/nameplate_scan_controller.dart';
import 'package:appthuetho/services/api_service.dart';
import 'package:appthuetho/services/nameplate_scan_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/nameplate_fakes.dart';

void main() {
  late FakeNameplateScanService service;
  late FakeCaptureDevice device;
  final fixedNow = DateTime(2026, 12, 3, 10, 30);

  NameplateScanController make(NameplatePurpose purpose, {String? jobId}) => NameplateScanController(
        purpose: purpose,
        jobId: jobId,
        service: service,
        device: device,
        clock: () => fixedNow,
      );

  setUp(() {
    service = FakeNameplateScanService(scanResult: sampleResult());
    device = FakeCaptureDevice();
  });

  group('Khách quét', () {
    test('thành công: idle → capturing → uploading → result', () async {
      final c = make(NameplatePurpose.customerJob);
      final seen = <NameplateScanStatus>[];
      c.addListener(() => seen.add(c.status));

      await c.capture(NameplateSource.gallery);

      expect(seen, [NameplateScanStatus.capturing, NameplateScanStatus.uploading, NameplateScanStatus.result]);
      expect(c.result!.scanId, 'scan_1');
      expect(service.lastPurpose, NameplatePurpose.customerJob);
      expect(service.lastSource, NameplateSource.gallery);
      expect(service.lastCapture, isNull); // khách không gửi GPS
      expect(device.locateCalls, 0);
    });

    test('hủy chọn ảnh → về idle, không gọi API', () async {
      device.cancel = true;
      final c = make(NameplatePurpose.customerJob);
      await c.capture(NameplateSource.camera);
      expect(c.status, NameplateScanStatus.idle);
      expect(service.scanCalls, 0);
    });

    test('200 + NOT_NAMEPLATE → error, gợi ý nhập tay, không cho gửi lại ảnh này', () async {
      service.scanResult = const NameplateResult(success: false, reason: 'NOT_NAMEPLATE');
      final c = make(NameplatePurpose.customerJob);
      await c.capture(NameplateSource.gallery);
      expect(c.status, NameplateScanStatus.error);
      expect(c.error!.code, 'NOT_NAMEPLATE');
      expect(c.error!.message, contains('chưa phải tem thông số'));
      expect(c.error!.allowManual, isTrue);
      expect(c.canRetryUpload, isFalse);
    });

    test('429 hết lượt → câu có giờ reset, gợi ý nhập tay', () async {
      final reset = DateTime(2026, 12, 4).millisecondsSinceEpoch;
      service.scanError = ApiException(429, 'quota', code: 'VISION_QUOTA_EXCEEDED', details: {
        'code': 'VISION_QUOTA_EXCEEDED',
        'details': {'limit': 10, 'resetAt': reset},
      });
      final c = make(NameplatePurpose.customerJob);
      await c.capture(NameplateSource.camera);
      expect(c.status, NameplateScanStatus.error);
      expect(c.error!.code, 'VISION_QUOTA_EXCEEDED');
      expect(c.error!.message, contains('00:00 ngày 04/12'));
      expect(c.error!.allowManual, isTrue);
    });

    test('503 AI bận → gửi lại đúng ảnh cũ thành công', () async {
      service.scanError = ApiException(503, 'down', code: 'VISION_UNAVAILABLE');
      final c = make(NameplatePurpose.customerJob);
      await c.capture(NameplateSource.camera);
      expect(c.error!.code, 'VISION_UNAVAILABLE');
      expect(c.error!.allowManual, isTrue);
      expect(c.canRetryUpload, isTrue);

      service.scanError = null;
      await c.retryUpload();
      expect(c.status, NameplateScanStatus.result);
      expect(service.scanCalls, 2);
    });

    test('lỗi mạng → câu kiểm tra mạng', () async {
      service.scanError = ApiException(0, 'Không kết nối được máy chủ');
      final c = make(NameplatePurpose.customerJob);
      await c.capture(NameplateSource.camera);
      expect(c.error!.code, 'NETWORK');
      expect(c.error!.message, 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.');
    });

    test('xác nhận gửi đúng trường đã sửa → confirmed', () async {
      final c = make(NameplatePurpose.customerJob);
      await c.capture(NameplateSource.camera);
      const edited = NameplateFields(brand: 'Daikin', model: 'FTKB35XVMV', powerW: 1100);

      final ok = await c.confirm(edited);

      expect(ok, isTrue);
      expect(c.status, NameplateScanStatus.confirmed);
      expect(service.lastConfirmScanId, 'scan_1');
      expect(service.lastConfirmFields, edited);
      expect(service.lastReason, isNull);
      expect(c.outcome!.scanId, 'scan_1');
      expect(c.outcome!.fields.powerW, 1100);
      expect(c.outcome!.manual, isFalse);
    });

    test('xác nhận lỗi → quay lại result + confirmError', () async {
      final c = make(NameplatePurpose.customerJob);
      await c.capture(NameplateSource.camera);
      service.confirmError = ApiException(400, 'bad', code: 'INVALID_NAMEPLATE_FIELDS');
      final ok = await c.confirm(const NameplateFields(voltageV: 999));
      expect(ok, isFalse);
      expect(c.status, NameplateScanStatus.result);
      expect(c.confirmError, contains('chưa hợp lệ'));
    });

    test('form trống → chặn, không gọi API', () async {
      final c = make(NameplatePurpose.customerJob);
      await c.capture(NameplateSource.camera);
      final ok = await c.confirm(const NameplateFields());
      expect(ok, isFalse);
      expect(service.confirmCalls, 0);
      expect(c.confirmError, isNotNull);
    });

    test('nhập tay → confirmed không có scanId, không gọi API', () async {
      final c = make(NameplatePurpose.customerAsset);
      c.startManual();
      expect(c.status, NameplateScanStatus.result);
      expect(c.manualMode, isTrue);
      final ok = await c.confirm(const NameplateFields(brand: 'LG'));
      expect(ok, isTrue);
      expect(c.outcome!.manual, isTrue);
      expect(c.outcome!.scanId, isNull);
      expect(service.confirmCalls, 0);
    });
  });

  group('Thợ quét tại chỗ', () {
    test('chụp → locating → uploading, gửi capturedAt + GPS + isMocked, chặn thư viện ảnh', () async {
      device.isMocked = true;
      final c = make(NameplatePurpose.technicianOnsite, jobId: 'job_1');
      expect(c.allowGallery, isFalse);
      expect(c.allowManualEntry, isFalse);

      await c.capture(NameplateSource.gallery); // bị bỏ qua
      expect(service.scanCalls, 0);

      final seen = <NameplateScanStatus>[];
      c.addListener(() => seen.add(c.status));
      await c.capture(NameplateSource.camera);

      expect(seen, [
        NameplateScanStatus.capturing,
        NameplateScanStatus.locating,
        NameplateScanStatus.uploading,
        NameplateScanStatus.result,
      ]);
      expect(service.lastPurpose, NameplatePurpose.technicianOnsite);
      expect(service.lastJobId, 'job_1');
      expect(service.lastSource, NameplateSource.camera);
      expect(service.lastCapture!.capturedAt, fixedNow.millisecondsSinceEpoch);
      expect(service.lastCapture!.latitude, 10.7769);
      expect(service.lastCapture!.isMocked, isTrue);
    });

    test('không lấy được GPS → error, không gửi ảnh', () async {
      device.locationError = const NameplateFailureFake();
      final c = make(NameplatePurpose.technicianOnsite, jobId: 'job_1');
      await c.capture(NameplateSource.camera);
      expect(c.status, NameplateScanStatus.error);
      expect(service.scanCalls, 0);
    });

    test('GEOFENCE_TOO_FAR → câu có khoảng cách', () async {
      service.scanError = ApiException(422, 'far', code: 'GEOFENCE_TOO_FAR', details: {
        'details': {'distanceM': 850},
      });
      final c = make(NameplatePurpose.technicianOnsite, jobId: 'job_1');
      await c.capture(NameplateSource.camera);
      expect(c.error!.message, contains('850 m'));
    });

    test('tem lệch: chưa chọn lý do → chặn; chọn Khác thiếu ghi chú → chặn; đủ → gửi lý do', () async {
      service.scanResult = sampleResult(
        comparison: const NameplateComparison(serial: MatchStatus.mismatch, overall: MatchStatus.mismatch),
      );
      service.jobViews = const JobNameplates(
        customer: NameplateScanView(fields: NameplateFields(brand: 'Daikin', serialNumber: 'E999')),
      );
      final c = make(NameplatePurpose.technicianOnsite, jobId: 'job_1');
      await c.capture(NameplateSource.camera);
      expect(c.customerFields!.serialNumber, 'E999');

      final fields = c.result!.fields;
      expect(await c.confirm(fields), isFalse);
      expect(c.confirmError, contains('chọn lý do'));
      expect(await c.confirm(fields, reason: MismatchReason.other, note: '  '), isFalse);
      expect(service.confirmCalls, 0);

      expect(await c.confirm(fields, reason: MismatchReason.multipleDevices), isTrue);
      expect(service.lastReason, MismatchReason.multipleDevices);
      expect(service.lastNote, isNull);
      expect(c.outcome!.comparison!.overall, MatchStatus.mismatch);
    });

    test('tem khớp: xác nhận không cần lý do', () async {
      service.scanResult = sampleResult(comparison: const NameplateComparison(overall: MatchStatus.match));
      final c = make(NameplatePurpose.technicianOnsite, jobId: 'job_1');
      await c.capture(NameplateSource.camera);
      expect(await c.confirm(c.result!.fields), isTrue);
      expect(service.lastReason, isNull);
    });
  });
}

/// Lỗi GPS giả (thiết bị thật ném NameplateFailure code 'GPS').
class NameplateFailureFake implements Exception {
  const NameplateFailureFake();
  @override
  String toString() => 'GPS off';
}
