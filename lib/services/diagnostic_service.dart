// lib/services/diagnostic_service.dart
// ============================================================
// Gọi API /api/diagnostics/* (backend — xem diagnosticController.js)
// cho Bước 1 (danh sách triệu chứng theo thiết bị) và Bước 2 (rule
// engine phân tích triệu chứng -> nguyên nhân khả thi + khoảng giá).
// ============================================================
import 'package:firebase_auth/firebase_auth.dart';

import 'package:appthuetho/models/diagnostic_models.dart';
import 'package:appthuetho/services/api_service.dart';

class DiagnosticService {
  final ApiService _api = ApiService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<Map<String, String>> _authHeaders() async {
    final idToken = await _auth.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  /// Bước 1: lấy checklist triệu chứng (icon) cho 1 loại thiết bị.
  /// Trả về danh sách triệu chứng + phí kiểm tra cố định hiện hành.
  Future<({List<DiagnosticSymptom> symptoms, double inspectionFee})> getSymptoms(
    String deviceType,
  ) async {
    final result = await _api.getWithHeaders(
      'diagnostics/symptoms?deviceType=${Uri.encodeQueryComponent(deviceType)}',
      headers: await _authHeaders(),
    );
    final symptoms = (result['symptoms'] as List<dynamic>? ?? [])
        .map((s) => DiagnosticSymptom.fromJson(s as Map<String, dynamic>))
        .toList();
    final double inspectionFee = ((result['inspectionFee'] ?? 0) as num).toDouble();

    return (symptoms: symptoms, inspectionFee: inspectionFee);  }

  /// Bước 4/5 (App Thợ): lấy danh mục vật tư/công NIÊM YẾT cho 1 loại
  /// thiết bị, dùng khi thợ chọn hạng mục cho Checklist & Báo giá số.
  Future<List<PartCatalogItem>> getParts(String deviceType) async {
    final result = await _api.getWithHeaders(
      'diagnostics/parts?deviceType=${Uri.encodeQueryComponent(deviceType)}',
      headers: await _authHeaders(),
    );
    return (result['parts'] as List<dynamic>? ?? [])
        .map((p) => PartCatalogItem.fromJson(p as Map<String, dynamic>))
        .toList();
  }

  /// Bước 2: gửi (deviceType + các triệu chứng đã chọn) -> nhận về Top
  /// nguyên nhân khả thi + khoảng giá dự kiến (Lớp 2 - Hệ thống/AI).
  Future<DiagnosisResult> analyze({
    required String deviceType,
    required List<String> symptomCodes,
  }) async {
    final result = await _api.postWithHeaders(
      'diagnostics/analyze',
      {'deviceType': deviceType, 'symptomCodes': symptomCodes},
      headers: await _authHeaders(),
    );
    return DiagnosisResult.fromJson(result);
  }
}
