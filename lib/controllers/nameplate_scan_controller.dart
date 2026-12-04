// lib/controllers/nameplate_scan_controller.dart
// ============================================================
// Điều phối một lượt quét tem (cung cấp CỤC BỘ bằng ChangeNotifierProvider trong
// NameplateCaptureScreen, không đăng ký toàn cục):
//
//   idle → capturing → (locating: chỉ thợ) → uploading → result | error
//   result → confirming → confirmed   (lỗi xác nhận: quay lại result + confirmError)
//   "Nhập tay": result (manualMode) → confirmed, không gọi API
//
// Camera/GPS nằm sau NameplateCaptureDevice (mẫu sop_photo_capture_screen.dart) và
// service nhận qua constructor để test bằng bản giả.
// ============================================================
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../services/nameplate_scan_service.dart';
import '../views/shared/nameplate/nameplate_messages.dart';

enum NameplateScanStatus { idle, capturing, locating, uploading, result, error, confirming, confirmed }

/// Vị trí lúc chụp (thợ quét tại chỗ).
class NameplateLocation {
  final double latitude;
  final double longitude;
  final double accuracy;
  final bool isMocked;

  const NameplateLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.isMocked,
  });
}

/// Camera / thư viện ảnh / GPS — tách ra để test không cần thiết bị thật.
abstract class NameplateCaptureDevice {
  /// null = người dùng hủy.
  Future<File?> pickImage(NameplateSource source);

  /// Ném [NameplateFailure] khi không lấy được vị trí.
  Future<NameplateLocation> currentLocation();
}

class DefaultNameplateCaptureDevice implements NameplateCaptureDevice {
  const DefaultNameplateCaptureDevice();

  @override
  Future<File?> pickImage(NameplateSource source) async {
    final image = await ImagePicker().pickImage(
      source: source == NameplateSource.camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    return image == null ? null : File(image.path);
  }

  @override
  Future<NameplateLocation> currentLocation() async {
    NameplateFailure gps(String message) => NameplateFailure(code: 'GPS', message: message);
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw gps('Vui lòng bật GPS/Định vị trên điện thoại rồi chụp lại.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      throw gps('Cần quyền vị trí để xác minh bạn đang ở nhà khách.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw gps('Quyền vị trí đã bị tắt. Hãy bật lại trong Cài đặt của điện thoại.');
    }
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return NameplateLocation(
        latitude: pos.latitude,
        longitude: pos.longitude,
        accuracy: pos.accuracy,
        isMocked: pos.isMocked,
      );
    } catch (_) {
      throw gps('Chưa lấy được vị trí GPS. Hãy ra nơi thoáng rồi thử lại.');
    }
  }
}

/// Kết quả cuối cùng trả về màn gọi (đăng việc, thiết bị, tiến độ đơn).
class NameplateScanOutcome {
  /// null khi khách nhập tay (không có lượt quét để gắn đơn/tài sản).
  final String? scanId;
  final NameplateFields fields;
  final String? imageUrl;
  final NameplateComparison? comparison;
  final bool manual;

  const NameplateScanOutcome({
    required this.fields,
    this.scanId,
    this.imageUrl,
    this.comparison,
    this.manual = false,
  });
}

class NameplateScanController extends ChangeNotifier {
  NameplateScanController({
    required this.purpose,
    this.jobId,
    NameplateScanService? service,
    NameplateCaptureDevice? device,
    DateTime Function()? clock,
  })  : _service = service ?? NameplateScanService(),
        _device = device ?? const DefaultNameplateCaptureDevice(),
        _clock = clock ?? DateTime.now;

  final NameplatePurpose purpose;
  final String? jobId;
  final NameplateScanService _service;
  final NameplateCaptureDevice _device;
  final DateTime Function() _clock;

  NameplateScanStatus _status = NameplateScanStatus.idle;
  NameplateResult? _result;
  NameplateFailure? _error;
  String? _confirmError;
  File? _imageFile;
  NameplateSource? _lastSource;
  NameplateCaptureInfo? _lastCapture;
  bool _manualMode = false;
  NameplateFields? _customerFields;
  NameplateScanOutcome? _outcome;
  bool _disposed = false;

  NameplateScanStatus get status => _status;
  NameplateResult? get result => _result;
  NameplateFailure? get error => _error;
  String? get confirmError => _confirmError;
  File? get imageFile => _imageFile;
  bool get manualMode => _manualMode;
  bool get isTechnician => purpose.isTechnician;

  /// Tem khách đã chụp (thợ quét lệch/khớp) — để thẻ so sánh hiện 2 cột.
  NameplateFields? get customerFields => _customerFields;
  NameplateScanOutcome? get outcome => _outcome;

  bool get busy => const {
        NameplateScanStatus.capturing,
        NameplateScanStatus.locating,
        NameplateScanStatus.uploading,
        NameplateScanStatus.confirming,
      }.contains(_status);

  /// Thợ chỉ được chụp bằng camera (backend: CAMERA_REQUIRED).
  bool get allowGallery => !isTechnician;

  /// "Nhập tay" chỉ dành cho khách: thợ cần ảnh chụp tại chỗ làm bằng chứng.
  bool get allowManualEntry => !isTechnician;

  /// Có thể gửi lại đúng ảnh vừa chụp (lỗi mạng / AI bận) mà không phải chụp lại.
  bool get canRetryUpload => _imageFile != null && _error != null && _error!.code != 'GPS' && !_isImageProblem;

  bool get _isImageProblem => const {
        'NOT_NAMEPLATE',
        'UNREADABLE',
        'IMAGE_TOO_LARGE',
        'UNSUPPORTED_IMAGE_TYPE',
        'IMAGE_BLANK',
        'IMAGE_DECODE_FAILED',
        'CAPTURE_TOO_OLD',
        'CAPTURE_IN_FUTURE',
        'CAPTURE_TIME_MISSING',
      }.contains(_error?.code);

  void _set(NameplateScanStatus s) {
    _status = s;
    if (!_disposed) notifyListeners();
  }

  /// Chụp (hoặc chọn ảnh) rồi gửi đi đọc tem.
  Future<void> capture(NameplateSource source) async {
    if (busy) return;
    if (isTechnician && source != NameplateSource.camera) return;
    _error = null;
    _confirmError = null;
    _manualMode = false;
    _set(NameplateScanStatus.capturing);

    final File? file;
    try {
      file = await _device.pickImage(source);
    } catch (_) {
      _error = const NameplateFailure(
        code: 'CAMERA',
        message: 'Không mở được camera / thư viện ảnh. Hãy kiểm tra quyền truy cập rồi thử lại.',
      );
      _set(NameplateScanStatus.error);
      return;
    }
    if (file == null) {
      _set(_result != null ? NameplateScanStatus.result : NameplateScanStatus.idle);
      return;
    }
    // Thời điểm bấm chụp: lấy ngay khi camera trả ảnh, trước khi chờ GPS.
    final capturedAt = _clock().millisecondsSinceEpoch;
    _imageFile = file;
    _lastSource = source;
    _lastCapture = null;
    _result = null;

    if (isTechnician) {
      _set(NameplateScanStatus.locating);
      try {
        final loc = await _device.currentLocation();
        _lastCapture = NameplateCaptureInfo(
          capturedAt: capturedAt,
          latitude: loc.latitude,
          longitude: loc.longitude,
          accuracy: loc.accuracy,
          isMocked: loc.isMocked,
        );
      } catch (e) {
        _error = NameplateMessages.fromError(e);
        _set(NameplateScanStatus.error);
        return;
      }
    }
    await _upload();
  }

  /// Gửi lại ảnh vừa chụp (sau lỗi mạng / AI bận).
  Future<void> retryUpload() async {
    if (busy || !canRetryUpload) return;
    await _upload();
  }

  Future<void> _upload() async {
    final file = _imageFile;
    final source = _lastSource;
    if (file == null || source == null) return;
    _error = null;
    _set(NameplateScanStatus.uploading);
    try {
      final r = await _service.scan(
        file,
        purpose: purpose,
        jobId: jobId,
        source: source,
        capture: _lastCapture,
      );
      if (!r.success) {
        _error = NameplateMessages.fromCode(r.reason ?? 'UNREADABLE');
        _set(NameplateScanStatus.error);
        return;
      }
      _result = r;
      if (isTechnician && r.comparison != null && jobId != null) {
        await _loadCustomerFields();
      }
      _set(NameplateScanStatus.result);
    } catch (e) {
      _error = NameplateMessages.fromError(e);
      _set(NameplateScanStatus.error);
    }
  }

  /// Lấy tem khách để thẻ so sánh có đủ 2 cột; lỗi thì chỉ hiện trạng thái khớp/lệch.
  Future<void> _loadCustomerFields() async {
    try {
      final views = await _service.jobNameplates(jobId!);
      _customerFields = views.customer?.fields;
    } catch (_) {
      _customerFields = null;
    }
  }

  /// "Nhập tay": mở form trống, không có lượt quét.
  void startManual() {
    if (!allowManualEntry || busy) return;
    _manualMode = true;
    _result = null;
    _error = null;
    _confirmError = null;
    _set(NameplateScanStatus.result);
  }

  /// Quay về màn hướng dẫn để quét lại.
  void reset() {
    if (busy) return;
    _manualMode = false;
    _result = null;
    _error = null;
    _confirmError = null;
    _set(NameplateScanStatus.idle);
  }

  /// "Dùng thông tin này". Trả về true khi đã xác nhận xong.
  Future<bool> confirm(NameplateFields fields, {MismatchReason? reason, String? note}) async {
    if (busy) return false;
    _confirmError = null;

    if (fields.isEmpty) {
      _confirmError = 'Hãy nhập ít nhất một thông số.';
      _set(NameplateScanStatus.result);
      return false;
    }

    if (_manualMode) {
      _outcome = NameplateScanOutcome(fields: fields, manual: true);
      _set(NameplateScanStatus.confirmed);
      return true;
    }

    final r = _result;
    if (r == null || r.scanId == null) {
      _confirmError = 'Không tìm thấy kết quả quét. Hãy quét lại.';
      _set(NameplateScanStatus.result);
      return false;
    }

    // Kiểm trước như server (MISMATCH_REASON_REQUIRED) để khỏi tốn một lượt gọi.
    if (isTechnician && (r.comparison?.requiresReason ?? false)) {
      if (reason == null || (reason == MismatchReason.other && (note ?? '').trim().isEmpty)) {
        _confirmError = reason == null
            ? NameplateMessages.messageFor('MISMATCH_REASON_REQUIRED')
            : 'Vui lòng ghi rõ lý do khác.';
        _set(NameplateScanStatus.result);
        return false;
      }
    }

    _set(NameplateScanStatus.confirming);
    try {
      final c = await _service.confirm(
        r.scanId!,
        fields,
        reason: isTechnician ? reason : null,
        note: isTechnician && reason == MismatchReason.other ? note : null,
      );
      _outcome = NameplateScanOutcome(
        scanId: c.scanId,
        fields: c.fields.isEmpty ? fields : c.fields,
        imageUrl: r.imageUrl,
        comparison: c.comparison ?? r.comparison,
      );
      _set(NameplateScanStatus.confirmed);
      return true;
    } catch (e) {
      _confirmError = NameplateMessages.fromError(e).message;
      _set(NameplateScanStatus.result);
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
