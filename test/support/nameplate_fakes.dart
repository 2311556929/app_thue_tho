import 'dart:io';

import 'package:appthuetho/controllers/nameplate_scan_controller.dart';
import 'package:appthuetho/services/nameplate_scan_service.dart';

/// Service giả: không gọi mạng, ghi lại tham số, trả kết quả / ném lỗi theo cấu hình.
class FakeNameplateScanService extends NameplateScanService {
  FakeNameplateScanService({this.scanResult, this.scanError, this.jobViews})
      : super(authHeaders: () async => const {});

  NameplateResult? scanResult;
  Object? scanError;
  Object? confirmError;
  JobNameplates? jobViews;
  Object? jobViewsError;
  int jobViewsCalls = 0;

  int scanCalls = 0;
  NameplatePurpose? lastPurpose;
  String? lastJobId;
  NameplateSource? lastSource;
  NameplateCaptureInfo? lastCapture;

  int confirmCalls = 0;
  String? lastConfirmScanId;
  NameplateFields? lastConfirmFields;
  MismatchReason? lastReason;
  String? lastNote;

  @override
  Future<NameplateResult> scan(
    File imageFile, {
    NameplatePurpose purpose = NameplatePurpose.customerJob,
    String? jobId,
    NameplateSource source = NameplateSource.camera,
    NameplateCaptureInfo? capture,
  }) async {
    scanCalls++;
    lastPurpose = purpose;
    lastJobId = jobId;
    lastSource = source;
    lastCapture = capture;
    if (scanError != null) throw scanError!;
    return scanResult!;
  }

  @override
  Future<NameplateConfirmResult> confirm(
    String scanId,
    NameplateFields fields, {
    MismatchReason? reason,
    String? note,
  }) async {
    confirmCalls++;
    lastConfirmScanId = scanId;
    lastConfirmFields = fields;
    lastReason = reason;
    lastNote = note;
    if (confirmError != null) throw confirmError!;
    return NameplateConfirmResult(scanId: scanId, fields: fields, comparison: scanResult?.comparison);
  }

  @override
  Future<JobNameplates> jobNameplates(String jobId) async {
    jobViewsCalls++;
    if (jobViewsError != null) throw jobViewsError!;
    return jobViews ?? const JobNameplates();
  }
}

/// Thiết bị giả: trả ảnh (file không cần tồn tại) và vị trí cố định.
class FakeCaptureDevice implements NameplateCaptureDevice {
  FakeCaptureDevice({this.cancel = false, this.locationError, this.isMocked = false});

  bool cancel;
  Object? locationError;
  bool isMocked;
  int locateCalls = 0;

  @override
  Future<File?> pickImage(NameplateSource source) async => cancel ? null : File('fake_nameplate.jpg');

  @override
  Future<NameplateLocation> currentLocation() async {
    locateCalls++;
    if (locationError != null) throw locationError!;
    return NameplateLocation(latitude: 10.7769, longitude: 106.7009, accuracy: 8, isMocked: isMocked);
  }
}

NameplateResult sampleResult({
  List<String> lowConfidence = const [],
  NameplateComparison? comparison,
  bool cached = false,
}) =>
    NameplateResult(
      success: true,
      scanId: 'scan_1',
      fields: const NameplateFields(
        deviceType: 'Sửa điều hòa',
        brand: 'Daikin',
        model: 'FTKB35XVMV',
        serialNumber: 'E0123456',
        powerW: 1050,
        voltageV: 220,
        manufactureYear: 2022,
      ),
      confidence: 0.86,
      lowConfidenceFields: lowConfidence,
      warnings: const [],
      needsManualReview: false,
      imageUrl: null,
      cached: cached,
      comparison: comparison,
    );
