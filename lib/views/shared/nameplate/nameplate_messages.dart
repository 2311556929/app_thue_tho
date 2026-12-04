// lib/views/shared/nameplate/nameplate_messages.dart
// ============================================================
// Bảng mã lỗi quét tem → câu hiển thị (một chỗ duy nhất, không rải rác).
// Giọng thân thiện, không đổ lỗi cho người dùng.
// ============================================================
import 'package:appthuetho/services/api_service.dart';

/// Lỗi quét tem đã quy về một câu hiển thị.
class NameplateFailure {
  final String code;
  final String message;

  /// Gợi ý "Nhập tay" (AI bận / hết lượt / ảnh không phải tem...).
  final bool allowManual;

  const NameplateFailure({required this.code, required this.message, this.allowManual = false});

  @override
  String toString() => 'NameplateFailure($code: $message)';
}

class NameplateMessages {
  NameplateMessages._();

  static const network = 'NETWORK';

  static const _gpsMock = 'Phát hiện vị trí giả lập. Hãy tắt ứng dụng giả vị trí rồi chụp lại.';
  static const _gpsLow = 'GPS chưa đủ chính xác. Hãy ra gần cửa sổ / nơi thoáng rồi chụp lại.';
  static const _badImage = 'Ảnh không dùng được, vui lòng chụp lại.';
  static const _atSite = 'Thợ cần chụp tem bằng camera sau khi đã check-in tại nhà khách.';

  static const Map<String, String> _messages = {
    'NOT_NAMEPLATE': 'Ảnh này chưa phải tem thông số. Tem thường dán ở mặt bên hoặc mặt sau máy, '
        'có chữ Model, Serial, W, V.',
    'UNREADABLE': 'Chưa đọc được tem. Hãy chụp thẳng, đủ sáng, tắt đèn flash nếu bị lóa, '
        'để tem chiếm gần hết khung.',
    'VISION_UNAVAILABLE': 'AI đang bận. Bạn có thể nhập tay thông số hoặc thử lại sau ít phút.',
    'RATE_LIMITED': 'Bạn quét hơi nhanh. Đợi khoảng một phút rồi thử lại nhé.',
    'IMAGE_TOO_LARGE': _badImage,
    'UNSUPPORTED_IMAGE_TYPE': _badImage,
    'IMAGE_BLANK': _badImage,
    'IMAGE_DECODE_FAILED': _badImage,
    'CAPTURE_TOO_OLD': 'Ảnh phải chụp ngay tại chỗ. Hãy chụp lại tem.',
    'CAPTURE_TIME_MISSING': 'Ảnh phải chụp ngay tại chỗ. Hãy chụp lại tem.',
    'CAPTURE_IN_FUTURE': 'Giờ điện thoại không đúng, hãy bật giờ tự động rồi chụp lại.',
    'MOCK_LOCATION': _gpsMock,
    'GPS_ACCURACY_LOW': _gpsLow,
    'INVALID_COORDINATES': _gpsLow,
    'JOB_LOCATION_MISSING': 'Đơn này chưa có vị trí nhà khách nên chưa xác minh tại chỗ được. '
        'CSKH sẽ hỗ trợ bạn.',
    'CAMERA_REQUIRED': _atSite,
    'NAMEPLATE_NOT_AT_SITE': _atSite,
    'MISMATCH_REASON_REQUIRED': 'Vui lòng chọn lý do tem khác với tem khách đã chụp.',
    'INVALID_NAMEPLATE_FIELDS': 'Một vài thông số chưa hợp lệ. Hãy kiểm tra lại serial, điện áp '
        '(100–260V), năm sản xuất và công suất.',
    'NOT_JOB_PARTY': 'Bạn không thể quét tem cho đơn này.',
    'NOT_SCAN_OWNER': 'Kết quả quét này không thuộc tài khoản của bạn. Hãy quét lại.',
    'NAMEPLATE_SCAN_NOT_FOUND': 'Không tìm thấy kết quả quét. Hãy quét lại.',
    'JOB_NOT_FOUND': 'Không tìm thấy đơn này.',
    'SCAN_ALREADY_ATTACHED': 'Tem này đã gắn với một đơn khác. Hãy quét lại.',
    'VISION_ALREADY_REVIEWED': 'Thông số này đã được CSKH xác nhận nên không sửa được nữa.',
    network: 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.',
  };

  static const Set<String> _manualCodes = {
    'NOT_NAMEPLATE',
    'UNREADABLE',
    'VISION_UNAVAILABLE',
    'VISION_QUOTA_EXCEEDED',
    'RATE_LIMITED',
  };

  /// Câu hiển thị cho một mã (dùng cả khi backend trả 200 + reason).
  static String messageFor(String code, {Map<String, dynamic> details = const {}, String? fallback}) {
    switch (code) {
      case 'VISION_QUOTA_EXCEEDED':
        final reset = _resetText(details['resetAt']);
        return 'Bạn đã quét quá số lần cho phép hôm nay. Hãy nhập tay hoặc thử lại sau $reset.';
      case 'GEOFENCE_TOO_FAR':
        final d = details['distanceM'];
        final distance = d is num ? d.round().toString() : d?.toString();
        return distance == null
            ? 'Bạn đang ở xa địa chỉ khách. Hãy quét tem khi đang ở nhà khách.'
            : 'Bạn đang cách địa chỉ khách khoảng $distance m. Hãy quét tem khi đang ở nhà khách.';
    }
    return _messages[code] ?? fallback ?? 'Chưa quét được tem, vui lòng thử lại.';
  }

  static NameplateFailure fromCode(String code, {Map<String, dynamic> details = const {}, String? fallback}) =>
      NameplateFailure(
        code: code,
        message: messageFor(code, details: details, fallback: fallback),
        allowManual: _manualCodes.contains(code),
      );

  /// Quy mọi lỗi (ApiException, lỗi mạng, lỗi lạ) về NameplateFailure.
  static NameplateFailure fromError(Object error) {
    if (error is NameplateFailure) return error;
    if (error is ApiException) {
      // statusCode 0 = ApiService gói lỗi mạng / hết thời gian chờ.
      if (error.statusCode == 0) return fromCode(network);
      final code = error.code ??
          switch (error.statusCode) {
            429 => 'VISION_QUOTA_EXCEEDED',
            503 => 'VISION_UNAVAILABLE',
            413 => 'IMAGE_TOO_LARGE',
            _ => 'UNKNOWN',
          };
      final details = _details(error.details);
      return fromCode(code, details: details, fallback: error.message.isEmpty ? null : error.message);
    }
    final text = error.toString();
    if (text.contains('SocketException') || text.contains('TimeoutException')) {
      return fromCode(network);
    }
    return fromCode('UNKNOWN', fallback: 'Chưa quét được tem, vui lòng thử lại.');
  }

  /// Backend lỗi dạng `{ code, message, details? }`; ApiException.details giữ cả body.
  static Map<String, dynamic> _details(Map<String, dynamic> body) {
    final inner = body['details'];
    return {
      ...body,
      if (inner is Map) ...Map<String, dynamic>.from(inner),
    };
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// resetAt (ms) → "00:00 ngày 04/12"; không có → "0 giờ sáng mai".
  static String _resetText(dynamic resetAt) {
    final ms = resetAt is num ? resetAt.toInt() : int.tryParse('${resetAt ?? ''}');
    if (ms == null) return '0 giờ sáng mai';
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${_two(t.hour)}:${_two(t.minute)} ngày ${_two(t.day)}/${_two(t.month)}';
  }
}
