// lib/services/kyc_service.dart
// ============================================================
// KYC CỦA THỢ (Phase 6B) — gọi backend /api/kyc.
//   1. uploadDocument: từng ảnh (mặt trước, mặt sau CCCD, chân dung cầm CCCD, chứng chỉ) chụp bằng camera.
//      Server kiểm ảnh mới chụp (≤ 10 phút), đủ nét, không trống, không trùng ảnh tài khoản khác.
//      Ảnh lưu PRIVATE: chỉ bạn và Admin xem được.
//   2. submit: họ tên, số CCCD, ngày sinh + mã các ảnh đã tải. Server kiểm số CCCD khớp năm sinh.
//   3. getStatus: NONE | PENDING | APPROVED | REJECTED (+ lý do bị từ chối).
// ============================================================
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

import 'api_service.dart';

class KycStatus {
  final String status; // NONE | PENDING | APPROVED | REJECTED
  final bool isApproved;
  final bool canSubmit;
  final String? rejectReason;
  final String? fullName;
  final String? idNumberLast4;
  final int? submittedAt;
  final int attempt;
  final int maxCertificates;

  const KycStatus({
    required this.status,
    required this.isApproved,
    required this.canSubmit,
    this.rejectReason,
    this.fullName,
    this.idNumberLast4,
    this.submittedAt,
    this.attempt = 0,
    this.maxCertificates = 3,
  });

  factory KycStatus.fromJson(Map<String, dynamic> json) {
    final sub = json['submission'] is Map ? Map<String, dynamic>.from(json['submission'] as Map) : const <String, dynamic>{};
    return KycStatus(
      status: (json['status'] ?? 'NONE').toString(),
      isApproved: json['isApproved'] == true,
      canSubmit: json['canSubmit'] == true,
      rejectReason: sub['rejectReason']?.toString(),
      fullName: sub['fullName']?.toString(),
      idNumberLast4: sub['idNumberLast4']?.toString(),
      submittedAt: (sub['submittedAt'] as num?)?.toInt(),
      attempt: (sub['attempt'] as num?)?.toInt() ?? 0,
      maxCertificates: (json['maxCertificates'] as num?)?.toInt() ?? 3,
    );
  }
}

class KycUploadResult {
  final String? documentId;
  final String? code;
  final String message;
  const KycUploadResult({this.documentId, this.code, this.message = ''});
  bool get ok => documentId != null;
}

class KycService {
  KycService({ApiService? api, FirebaseAuth? auth})
      : _api = api ?? ApiService(),
        _auth = auth ?? FirebaseAuth.instance;

  final ApiService _api;
  final FirebaseAuth _auth;

  /// Mã lỗi backend → lời nhắc dễ hiểu cho thợ.
  static const Map<String, String> errorMessages = {
    'CAPTURE_TOO_OLD': 'Ảnh phải chụp mới bằng camera (trong 10 phút). Hãy chụp lại.',
    'CAPTURE_IN_FUTURE': 'Giờ trên điện thoại không đúng. Hãy bật "Giờ tự động" rồi chụp lại.',
    'IMAGE_TOO_SMALL': 'Ảnh quá nhỏ, không đọc được chữ. Hãy chụp gần hơn, đủ sáng.',
    'IMAGE_BLANK': 'Ảnh quá tối hoặc trống. Hãy chụp rõ giấy tờ.',
    'IMAGE_TOO_LARGE': 'Ảnh quá lớn. Hãy chụp lại.',
    'KYC_DOC_REUSED': 'Ảnh này đã được tài khoản khác dùng. Hãy chụp giấy tờ của chính bạn.',
    'KYC_PENDING': 'Hồ sơ đang chờ duyệt, chưa thể nộp lại.',
    'KYC_ALREADY_APPROVED': 'Hồ sơ của bạn đã được duyệt.',
    'KYC_ID_DOB_MISMATCH': 'Số CCCD không khớp năm sinh (chữ số thứ 4–6 của CCCD mã hóa năm sinh). Kiểm tra lại.',
    'KYC_UNDERAGE': 'Thợ phải từ đủ 18 tuổi.',
    'KYC_SAME_IMAGE': 'Ảnh mặt sau / chân dung trông giống hệt mặt trước. Hãy chụp đúng từng mặt.',
    'KYC_DOCUMENT_INVALID': 'Một ảnh không còn hợp lệ (đã dùng hoặc quá 24 giờ). Hãy chụp lại.',
  };

  static String messageFor(ApiException e) => errorMessages[e.code] ?? e.message;

  Future<Map<String, String>> _headers() async {
    final token = await _auth.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<KycStatus> getStatus() async {
    final data = await _api.getWithHeaders('kyc/me', headers: await _headers());
    return KycStatus.fromJson(data);
  }

  /// [type]: id_front | id_back | selfie | certificate. [capturedAt]: mili-giây lúc bấm chụp.
  Future<KycUploadResult> uploadDocument({required String type, required File file, required int capturedAt}) async {
    try {
      final bytes = await file.readAsBytes();
      final data = await _api.postWithHeaders(
        'kyc/documents',
        {'type': type, 'imageBase64': base64Encode(bytes), 'capturedAt': capturedAt},
        headers: await _headers(),
      );
      return KycUploadResult(documentId: data['documentId']?.toString());
    } on ApiException catch (e) {
      return KycUploadResult(code: e.code, message: messageFor(e));
    }
  }

  /// Trả null nếu nộp thành công; ngược lại là ApiException để màn hình biết ô nào sai (details.field).
  Future<ApiException?> submit({
    required String fullName,
    required String idNumber,
    required String dateOfBirth, // YYYY-MM-DD
    required String idFront,
    required String idBack,
    required String selfie,
    List<String> certificates = const [],
  }) async {
    try {
      await _api.postWithHeaders(
        'kyc/submissions',
        {
          'fullName': fullName,
          'idNumber': idNumber,
          'dateOfBirth': dateOfBirth,
          'documents': {
            'id_front': idFront,
            'id_back': idBack,
            'selfie': selfie,
            if (certificates.isNotEmpty) 'certificates': certificates,
          },
        },
        headers: await _headers(),
      );
      return null;
    } on ApiException catch (e) {
      return e;
    }
  }

  /// Năm sinh mã hóa trong CCCD 12 số (chữ số 4 = giới tính + thế kỷ, 5–6 = 2 số cuối năm sinh).
  /// Dùng để báo lỗi ngay trên form trước khi gửi — server vẫn kiểm lại.
  static int? birthYearFromCccd(String idNumber) {
    final id = idNumber.replaceAll(RegExp(r'[\s.\-]'), '');
    if (!RegExp(r'^\d{12}$').hasMatch(id)) return null;
    final centuryDigit = int.parse(id[3]);
    final yy = int.parse(id.substring(4, 6));
    return 1900 + (centuryDigit ~/ 2) * 100 + yy;
  }
}
