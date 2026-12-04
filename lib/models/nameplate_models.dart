// lib/models/nameplate_models.dart
// ============================================================
// Model quét TEM THÔNG SỐ (Hợp đồng AI Vision v1.1 — docs/PHASE_7_AI_VISION_BACKEND.md).
// Mọi fromJson đều an toàn kiểu: số có thể là int, double hoặc chuỗi; trường có thể thiếu/null.
// ============================================================

/// Loại thiết bị — nhãn tiếng Việt dùng chung toàn hệ thống (backend specValidator.DEVICE_TYPES).
const List<String> nameplateDeviceTypes = [
  'Sửa điều hòa',
  'Vệ sinh máy lạnh',
  'Sửa tủ lạnh',
  'Sửa máy giặt',
  'Sửa TV',
  'Sửa điện',
  'Sửa nước',
  'Khác',
];

enum NameplatePurpose { customerJob, customerAsset, technicianOnsite }

extension NameplatePurposeX on NameplatePurpose {
  String get apiValue => switch (this) {
        NameplatePurpose.customerJob => 'customer_job',
        NameplatePurpose.customerAsset => 'customer_asset',
        NameplatePurpose.technicianOnsite => 'technician_onsite',
      };

  bool get isTechnician => this == NameplatePurpose.technicianOnsite;
}

enum NameplateSource { camera, gallery }

/// Kết quả so khớp một trường / tổng thể giữa tem khách và tem thợ.
enum MatchStatus { match, partial, mismatch, unknown }

MatchStatus parseMatchStatus(dynamic raw) => switch ((raw ?? '').toString().toUpperCase()) {
      'MATCH' => MatchStatus.match,
      'PARTIAL' => MatchStatus.partial,
      'MISMATCH' => MatchStatus.mismatch,
      _ => MatchStatus.unknown,
    };

/// Lý do thợ ghi nhận khi tem tại chỗ khác tem khách đã chụp.
enum MismatchReason { multipleDevices, customerScanWrong, differentDevice, other }

extension MismatchReasonX on MismatchReason {
  String get apiValue => switch (this) {
        MismatchReason.multipleDevices => 'MULTIPLE_DEVICES',
        MismatchReason.customerScanWrong => 'CUSTOMER_SCAN_WRONG',
        MismatchReason.differentDevice => 'DIFFERENT_DEVICE',
        MismatchReason.other => 'OTHER',
      };

  String get label => switch (this) {
        MismatchReason.multipleDevices => 'Khách có nhiều máy cùng loại',
        MismatchReason.customerScanWrong => 'Tem khách chụp bị sai/mờ',
        MismatchReason.differentDevice => 'Thiết bị thực tế khác mô tả',
        MismatchReason.other => 'Khác',
      };
}

// ── Chuyển kiểu an toàn ───────────────────────────────────────

String? _str(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

int? _int(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.round();
  final parsed = num.tryParse(v.toString().trim());
  return parsed?.round();
}

double _double(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  return double.tryParse((v ?? '').toString().trim()) ?? fallback;
}

bool _bool(dynamic v) => v == true || v.toString().toLowerCase() == 'true';

List<String> _strList(dynamic v) =>
    v is List ? v.map((e) => e.toString()).where((e) => e.isNotEmpty).toList() : const [];

Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : const {};

/// Thời điểm có thể là ms, chuỗi ISO, hoặc Timestamp Firestore đã JSON hóa ({_seconds} / {seconds}).
DateTime? _date(dynamic v) {
  if (v == null) return null;
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  if (v is Map) {
    final seconds = _int(v['_seconds'] ?? v['seconds']);
    return seconds == null ? null : DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }
  return DateTime.tryParse(v.toString())?.toLocal();
}

// ── Thông số trên tem ─────────────────────────────────────────

class NameplateFields {
  final String? deviceType;
  final String? brand;
  final String? model;
  final String? serialNumber;
  final int? powerW;
  final int? voltageV;
  final int? manufactureYear;

  const NameplateFields({
    this.deviceType,
    this.brand,
    this.model,
    this.serialNumber,
    this.powerW,
    this.voltageV,
    this.manufactureYear,
  });

  factory NameplateFields.fromJson(dynamic json) {
    final m = _map(json);
    return NameplateFields(
      deviceType: _str(m['deviceType']),
      brand: _str(m['brand']),
      model: _str(m['model']),
      serialNumber: _str(m['serialNumber']),
      powerW: _int(m['powerW']),
      voltageV: _int(m['voltageV']),
      manufactureYear: _int(m['manufactureYear']),
    );
  }

  /// Thông số lưu trên tài sản (`GET assets/:id`): `model`, `serialNumber`, `specs {powerW, voltageV, manufactureYear}`.
  factory NameplateFields.fromAsset(dynamic json) {
    final m = _map(json);
    final specs = _map(m['specs']);
    return NameplateFields(
      deviceType: _str(m['deviceType']),
      brand: _str(m['brand']),
      model: _str(m['model']),
      serialNumber: _str(m['serialNumber']),
      powerW: _int(specs['powerW']),
      voltageV: _int(specs['voltageV']),
      manufactureYear: _int(specs['manufactureYear']),
    );
  }

  /// Bản bỏ serial: đơn chờ nhận chưa thuộc thợ nào nên không hiện serial (giống `nameplateSummary` của backend).
  NameplateFields withoutSerial() => NameplateFields(
        deviceType: deviceType,
        brand: brand,
        model: model,
        powerW: powerW,
        voltageV: voltageV,
        manufactureYear: manufactureYear,
      );

  /// Body cho `POST/PUT assets`: chỉ gửi trường có giá trị (không xóa trường khách đã nhập trước đó).
  Map<String, dynamic> toAssetJson() {
    final specs = {
      if (powerW != null) 'powerW': powerW,
      if (voltageV != null) 'voltageV': voltageV,
      if (manufactureYear != null) 'manufactureYear': manufactureYear,
    };
    return {
      if (brand != null) 'brand': brand,
      if (model != null) 'model': model,
      if (serialNumber != null) 'serialNumber': serialNumber,
      if (specs.isNotEmpty) 'specs': specs,
    };
  }

  /// Các dòng "Nhãn: giá trị" để hiển thị (bỏ trường trống, không gồm loại thiết bị).
  List<(String, String)> get detailRows => [
        if (brand != null) ('Hãng', brand!),
        if (model != null) ('Model', model!),
        if (serialNumber != null) ('Serial', serialNumber!),
        if (powerW != null) ('Công suất', '$powerW W'),
        if (voltageV != null) ('Điện áp', '$voltageV V'),
        if (manufactureYear != null) ('Năm sản xuất', '$manufactureYear'),
      ];

  /// Một dòng ghi kèm mô tả đơn khi khách nhập tay (không có lượt quét để gắn đơn).
  String get descriptionLine => detailRows.map((r) => '${r.$1}: ${r.$2}').join(', ');

  /// Gửi đủ 7 trường; `null` nghĩa là xóa giá trị (hợp đồng confirm).
  Map<String, dynamic> toJson() => {
        'deviceType': deviceType,
        'brand': brand,
        'model': model,
        'serialNumber': serialNumber,
        'powerW': powerW,
        'voltageV': voltageV,
        'manufactureYear': manufactureYear,
      };

  bool get isEmpty =>
      deviceType == null &&
      brand == null &&
      model == null &&
      serialNumber == null &&
      powerW == null &&
      voltageV == null &&
      manufactureYear == null;

  /// Chip ngắn: "Daikin · FTKB35XVMV · 1050W".
  String get summary => [
        ?brand,
        ?model,
        if (powerW != null) '${powerW}W',
      ].join(' · ');

  @override
  bool operator ==(Object other) =>
      other is NameplateFields &&
      other.deviceType == deviceType &&
      other.brand == brand &&
      other.model == model &&
      other.serialNumber == serialNumber &&
      other.powerW == powerW &&
      other.voltageV == voltageV &&
      other.manufactureYear == manufactureYear;

  @override
  int get hashCode =>
      Object.hash(deviceType, brand, model, serialNumber, powerW, voltageV, manufactureYear);

  @override
  String toString() => 'NameplateFields(${toJson()})';
}

// ── So sánh tem khách ↔ tem thợ ───────────────────────────────

class NameplateComparison {
  final MatchStatus serial;
  final MatchStatus brand;
  final MatchStatus model;
  final MatchStatus deviceType;
  final MatchStatus overall;
  final List<String> mismatchedFields;

  const NameplateComparison({
    this.serial = MatchStatus.unknown,
    this.brand = MatchStatus.unknown,
    this.model = MatchStatus.unknown,
    this.deviceType = MatchStatus.unknown,
    this.overall = MatchStatus.unknown,
    this.mismatchedFields = const [],
  });

  /// null khi backend không gửi (khách quét, hoặc đơn chưa có tem khách).
  static NameplateComparison? fromJson(dynamic json) {
    if (json is! Map) return null;
    final m = Map<String, dynamic>.from(json);
    return NameplateComparison(
      serial: parseMatchStatus(m['serial']),
      brand: parseMatchStatus(m['brand']),
      model: parseMatchStatus(m['model']),
      deviceType: parseMatchStatus(m['deviceType']),
      overall: parseMatchStatus(m['overall']),
      mismatchedFields: _strList(m['mismatchedFields']),
    );
  }

  /// Thợ bắt buộc chọn lý do khi xác nhận (PARTIAL / MISMATCH).
  bool get requiresReason => overall == MatchStatus.partial || overall == MatchStatus.mismatch;

  /// Trạng thái của một trường theo tên ('serialNumber' và 'serial' đều nhận).
  MatchStatus forField(String field) => switch (field) {
        'serial' || 'serialNumber' => serial,
        'brand' => brand,
        'model' => model,
        'deviceType' => deviceType,
        _ => MatchStatus.unknown,
      };
}

// ── Kết quả POST vision/nameplate ─────────────────────────────

class NameplateResult {
  final bool success;
  final String? scanId;

  /// null khi đọc được; 'NOT_NAMEPLATE' | 'UNREADABLE' khi success=false.
  final String? reason;
  final NameplateFields fields;
  final double confidence;
  final List<String> lowConfidenceFields;
  final List<String> warnings;
  final bool needsManualReview;
  final String? imageUrl;
  final bool cached;
  final NameplateComparison? comparison;

  /// Chỉ có khi THỢ quét tại chỗ: true/false so với tem khách, null nếu chưa có để so.
  final bool? serialMatch;
  final String? imageHash;

  const NameplateResult({
    required this.success,
    this.scanId,
    this.reason,
    this.fields = const NameplateFields(),
    this.confidence = 0,
    this.lowConfidenceFields = const [],
    this.warnings = const [],
    this.needsManualReview = true,
    this.imageUrl,
    this.cached = false,
    this.comparison,
    this.serialMatch,
    this.imageHash,
  });

  factory NameplateResult.fromJson(Map<String, dynamic> json) {
    final n = _map(json['nameplate']);
    final rawConfidence = _double(n['confidence']);
    return NameplateResult(
      success: _bool(json['success']),
      scanId: _str(json['scanId']),
      reason: _str(json['reason']),
      fields: NameplateFields.fromJson(n),
      // Backend trả 0–1; phòng khi nhận dạng 0–100.
      confidence: rawConfidence > 1 ? rawConfidence / 100 : rawConfidence,
      lowConfidenceFields: _strList(json['lowConfidenceFields']),
      warnings: _strList(json['warnings']),
      needsManualReview: _bool(json['needsManualReview']),
      imageUrl: _str(json['imageUrl']),
      cached: _bool(json['cached']),
      comparison: NameplateComparison.fromJson(json['comparison']),
      serialMatch: json['serialMatch'] is bool ? json['serialMatch'] as bool : null,
      imageHash: _str(json['imageHash']),
    );
  }

  bool isLowConfidence(String field) => lowConfidenceFields.contains(field);

  // Tên cũ — giữ cho các màn đang đọc result.brand, result.powerW...
  String? get deviceType => fields.deviceType;
  String? get brand => fields.brand;
  String? get model => fields.model;
  String? get serialNumber => fields.serialNumber;
  int? get powerW => fields.powerW;
  int? get voltageV => fields.voltageV;
  int? get manufactureYear => fields.manufactureYear;
}

/// Thông tin chụp tại chỗ của thợ (gửi kèm purpose technician_onsite).
class NameplateCaptureInfo {
  final int capturedAt;
  final double latitude;
  final double longitude;
  final double accuracy;
  final bool isMocked;

  const NameplateCaptureInfo({
    required this.capturedAt,
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.isMocked,
  });

  Map<String, dynamic> toJson() => {
        'capturedAt': capturedAt,
        'latitude': latitude,
        'longitude': longitude,
        'accuracy': accuracy,
        'isMocked': isMocked,
      };
}

// ── Kết quả POST vision/nameplate/:scanId/confirm ─────────────

class NameplateCorrection {
  final String field;
  final String? ai;
  final String? user;

  const NameplateCorrection({required this.field, this.ai, this.user});

  factory NameplateCorrection.fromJson(dynamic json) {
    final m = _map(json);
    return NameplateCorrection(
      field: (m['field'] ?? '').toString(),
      ai: _str(m['ai']),
      user: _str(m['user']),
    );
  }
}

class NameplateConfirmResult {
  final String scanId;
  final NameplateFields fields;
  final List<NameplateCorrection> corrections;
  final NameplateComparison? comparison;

  const NameplateConfirmResult({
    required this.scanId,
    required this.fields,
    this.corrections = const [],
    this.comparison,
  });

  factory NameplateConfirmResult.fromJson(Map<String, dynamic> json, {String? fallbackScanId}) =>
      NameplateConfirmResult(
        scanId: _str(json['scanId']) ?? fallbackScanId ?? '',
        fields: NameplateFields.fromJson(json['nameplate']),
        corrections: json['corrections'] is List
            ? (json['corrections'] as List).map(NameplateCorrection.fromJson).toList()
            : const [],
        comparison: NameplateComparison.fromJson(json['comparison']),
      );
}

// ── GET jobs/:id/nameplates ───────────────────────────────────

class NameplateScanView {
  final String? scanId;
  final NameplateFields fields;
  final String? imageUrl;
  final DateTime? scannedAt;
  final bool confirmed;
  final bool needsManualReview;

  /// none | pending | VERIFIED | CORRECTED | NOT_NAMEPLATE | FRAUD (null với đơn cũ trước Phase 7).
  final String? reviewStatus;

  const NameplateScanView({
    this.scanId,
    this.fields = const NameplateFields(),
    this.imageUrl,
    this.scannedAt,
    this.confirmed = false,
    this.needsManualReview = false,
    this.reviewStatus,
  });

  static NameplateScanView? fromJson(dynamic json) {
    if (json is! Map) return null;
    final m = Map<String, dynamic>.from(json);
    return NameplateScanView(
      scanId: _str(m['scanId']),
      fields: NameplateFields.fromJson(m['nameplate']),
      imageUrl: _str(m['imageUrl']),
      scannedAt: _date(m['scannedAt']),
      confirmed: _bool(m['confirmed']),
      needsManualReview: _bool(m['needsManualReview']),
      reviewStatus: _str(m['reviewStatus']),
    );
  }
}

class JobNameplates {
  final NameplateScanView? customer;
  final NameplateScanView? technician;
  final NameplateComparison? comparison;

  const JobNameplates({this.customer, this.technician, this.comparison});

  factory JobNameplates.fromJson(Map<String, dynamic> json) => JobNameplates(
        customer: NameplateScanView.fromJson(json['customer']),
        technician: NameplateScanView.fromJson(json['technician']),
        comparison: NameplateComparison.fromJson(json['comparison']),
      );

  bool get isEmpty => customer == null && technician == null;
}
