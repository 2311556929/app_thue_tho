// lib/services/nameplate_scan_service.dart
// ============================================================
// Quét TEM THÔNG SỐ thiết bị qua backend (Hợp đồng AI Vision v1.1 —
// docs/PHASE_7_AI_VISION_BACKEND.md):
// - scan():          POST vision/nameplate (khách: customer_job / customer_asset, thợ: technician_onsite)
// - confirm():       POST vision/nameplate/:scanId/confirm (trường đã sửa, lý do khi tem lệch)
// - attach():        POST vision/nameplate/attach (gắn scan đã làm trước khi có đơn)
// - jobNameplates(): GET jobs/:id/nameplates (tem khách, tem thợ, so sánh)
// Gemini chạy trên server, nên request quét dùng timeout riêng 45 s.
// ============================================================
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';

import 'package:appthuetho/models/nameplate_models.dart';
import 'package:appthuetho/services/api_service.dart';

export 'package:appthuetho/models/nameplate_models.dart';

typedef AuthHeadersProvider = Future<Map<String, String>> Function();

class NameplateScanService {
  NameplateScanService({ApiService? api, AuthHeadersProvider? authHeaders})
      : _api = api ?? ApiService(),
        _authHeaders = authHeaders;

  final ApiService _api;
  final AuthHeadersProvider? _authHeaders;

  /// Giới hạn phía client (server cũng kiểm lại, trả 413 IMAGE_TOO_LARGE).
  static const int maxBytes = 4 * 1024 * 1024;

  /// Gemini + lưu ảnh có thể mất tới ~45 s; các API khác giữ timeout mặc định.
  static const Duration scanTimeout = Duration(seconds: 45);

  Future<Map<String, String>> _headers() async {
    if (_authHeaders != null) return _authHeaders();
    // Đọc FirebaseAuth lúc gọi (không ở constructor) để test tạo service giả không cần Firebase.
    final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  Future<NameplateResult> scan(
    File imageFile, {
    NameplatePurpose purpose = NameplatePurpose.customerJob,
    String? jobId,
    NameplateSource source = NameplateSource.camera,
    NameplateCaptureInfo? capture,
  }) async {
    return scanBytes(
      await imageFile.readAsBytes(),
      purpose: purpose,
      jobId: jobId,
      source: source,
      capture: capture,
    );
  }

  Future<NameplateResult> scanBytes(
    Uint8List bytes, {
    NameplatePurpose purpose = NameplatePurpose.customerJob,
    String? jobId,
    NameplateSource source = NameplateSource.camera,
    NameplateCaptureInfo? capture,
  }) async {
    if (bytes.length > maxBytes) {
      throw ApiException(413, 'Ảnh vượt quá 4MB', code: 'IMAGE_TOO_LARGE');
    }
    final result = await _api.postWithHeaders(
      'vision/nameplate',
      {
        'imageBase64': base64Encode(bytes),
        'purpose': purpose.apiValue,
        if (jobId != null && purpose != NameplatePurpose.customerAsset) 'jobId': jobId,
        'source': source.name,
        ...?capture?.toJson(),
      },
      headers: await _headers(),
      timeout: scanTimeout,
    );
    return NameplateResult.fromJson(result);
  }

  /// Người quét xác nhận (đã sửa) thông số. Thợ phải gửi [reason] khi tem lệch tem khách.
  Future<NameplateConfirmResult> confirm(
    String scanId,
    NameplateFields fields, {
    MismatchReason? reason,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    final result = await _api.postWithHeaders(
      'vision/nameplate/$scanId/confirm',
      {
        'fields': fields.toJson(),
        if (reason != null) 'mismatchReason': reason.apiValue,
        if (trimmedNote != null && trimmedNote.isNotEmpty) 'mismatchNote': trimmedNote,
      },
      headers: await _headers(),
    );
    return NameplateConfirmResult.fromJson(result, fallbackScanId: scanId);
  }

  /// Gắn kết quả quét (đã làm trước khi có đơn) vào đơn vừa tạo.
  Future<NameplateComparison?> attach({required String scanId, required String jobId}) async {
    final result = await _api.postWithHeaders(
      'vision/nameplate/attach',
      {'scanId': scanId, 'jobId': jobId},
      headers: await _headers(),
    );
    return NameplateComparison.fromJson(result['comparison']);
  }

  /// Tem khách + tem thợ + so sánh của một đơn (khách của đơn hoặc thợ phụ trách).
  Future<JobNameplates> jobNameplates(String jobId) async {
    final result = await _api.getWithHeaders('jobs/$jobId/nameplates', headers: await _headers());
    return JobNameplates.fromJson(result);
  }
}
