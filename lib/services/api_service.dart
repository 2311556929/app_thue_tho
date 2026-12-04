import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'app_check_service.dart';

/// Ngoại lệ có kèm mã trạng thái HTTP, để tầng gọi (JobService...)
/// có thể phân biệt lỗi nghiệp vụ cụ thể (VD: 409 = "đơn đã bị thợ
/// khác nhận") với lỗi hệ thống chung.
class ApiException implements Exception {
  final int statusCode;
  final String message;

  /// Mã lỗi máy-đọc-được của backend (vd 'GEOFENCE_TOO_FAR', 'OTP_INVALID', 'INSUFFICIENT_BALANCE').
  final String? code;

  /// Toàn bộ body lỗi (vd distanceM, attemptsLeft, requiredAmount, lockedUntil).
  final Map<String, dynamic> details;

  ApiException(this.statusCode, this.message, {this.code, Map<String, dynamic>? details})
      : details = details ?? const {};

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiService {
  // ĐÃ SỬA: trước đây baseUrl là hằng số cứng 'http://localhost:5000/api'.
  // Trên Android Emulator/thiết bị thật, 'localhost' trỏ vào CHÍNH thiết
  // bị đó chứ không phải máy tính đang chạy backend Node.js — nên MỌI API
  // (nạp tiền ví, nhận đơn, xác thực blockchain, lưu voucher qua backend...)
  // đều rơi vào lỗi kết nối và hiển thị "Có lỗi xảy ra, vui lòng thử lại".
  //
  // Giờ baseUrl có thể cấu hình được lúc chạy (lưu trong SharedPreferences,
  // đổi được ở màn Cài đặt > Địa chỉ máy chủ — dùng khi chạy qua ngrok/LAN),
  // với giá trị mặc định hợp lý cho từng nền tảng:
  //   - Android Emulator: 10.0.2.2 (địa chỉ loopback đặc biệt trỏ về máy host)
  //   - iOS Simulator / Desktop: localhost
  //   - Thiết bị thật: PHẢI cấu hình lại thành IP LAN hoặc URL ngrok của máy
  //     đang chạy backend, vì thiết bị thật không thể tự suy ra được.
  static const _prefsKey = 'api_base_url_override';

  static String get _defaultBaseUrl {
    // Bản build cấu hình sẵn qua --dart-define=API_BASE_URL=... (xem lib/config/app_config.dart).
    if (AppConfig.apiBaseUrl.trim().isNotEmpty) return AppConfig.apiBaseUrl.trim();
    if (Platform.isAndroid) return 'http://10.0.2.2:5000/api';
    return 'http://localhost:5000/api';
  }

  static String? _cachedOverride;
  static bool _loaded = false;

  /// Gọi 1 lần khi khởi động app (main.dart) để nạp URL đã lưu, nếu có.
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _cachedOverride = prefs.getString(_prefsKey);
    } catch (_) {
      _cachedOverride = null;
    } finally {
      _loaded = true;
    }
  }

  static String get baseUrl {
    if (_cachedOverride != null && _cachedOverride!.trim().isNotEmpty) {
      return _cachedOverride!;
    }
    return _defaultBaseUrl;
  }

  /// Cho phép người dùng (hoặc dev) đổi địa chỉ backend lúc chạy, ví dụ
  /// khi test trên thiết bị thật qua ngrok: 'https://xxxx.ngrok-free.app/api'.
  static Future<void> setBaseUrlOverride(String? url) async {
    _cachedOverride = (url == null || url.trim().isEmpty) ? null : url.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_cachedOverride == null) {
        await prefs.remove(_prefsKey);
      } else {
        await prefs.setString(_prefsKey, _cachedOverride!);
      }
    } catch (_) {
      // Bỏ qua lỗi lưu — vẫn dùng được trong phiên hiện tại nhờ _cachedOverride.
    }
  }

  static bool get isConfigLoaded => _loaded;

  /// Bọc mọi lỗi kết nối mạng (không có backend đang chạy, sai địa chỉ,
  /// hết thời gian chờ...) thành 1 thông báo dễ hiểu bằng tiếng Việt thay
  /// vì để lộ SocketException/ClientException khó hiểu ra UI, đồng thời
  /// gợi ý luôn nguyên nhân phổ biến nhất (địa chỉ backend sai).
  /// Thời gian chờ mặc định của mọi request. Request đặc biệt (vd quét tem AI ~45 s)
  /// truyền `timeout` riêng, không đổi giá trị này.
  static const Duration defaultTimeout = Duration(seconds: 15);

  Future<T> _guard<T>(Future<T> Function() action, {Duration? timeout}) async {
    try {
      return await action().timeout(timeout ?? defaultTimeout);
    } on ApiException {
      rethrow;
    } on SocketException catch (_) {
      throw ApiException(
        0,
        'Không kết nối được máy chủ ($baseUrl). Kiểm tra backend đã chạy '
        'chưa và địa chỉ máy chủ trong Cài đặt có đúng không.',
      );
    } on HttpException catch (_) {
      throw ApiException(0, 'Không kết nối được máy chủ ($baseUrl).');
    } catch (e) {
      if (e.toString().contains('TimeoutException')) {
        throw ApiException(0, 'Máy chủ phản hồi quá lâu, vui lòng thử lại.');
      }
      rethrow;
    }
  }

  /// [6B] Gắn token Firebase App Check (nếu có) vào mọi request tới backend — xem app_check_service.dart.
  Future<Map<String, String>> _headers(Map<String, String>? headers) async {
    final out = <String, String>{'Content-Type': 'application/json', ...?headers};
    final appCheck = await AppCheckService.token();
    if (appCheck != null) out[AppCheckService.header] = appCheck;
    return out;
  }

  Future<Map<String, dynamic>> post(String endpoint, Map<String, dynamic> data) => _guard(() async {
    final response = await http.post(
      Uri.parse('$baseUrl/$endpoint'),
      headers: await _headers(null),
      body: jsonEncode(data),
    );
    return _decodeOrThrow(response);
  });

  Future<Map<String, dynamic>> get(String endpoint) => _guard(() async {
    final response = await http.get(Uri.parse('$baseUrl/$endpoint'), headers: await _headers(null));
    return _decodeOrThrow(response);
  });

  // ── Phiên bản có headers (Authorization: Bearer <Firebase ID token>) ──
  // Dùng cho các API cần xác thực người dùng thật, như module Đặt lịch
  // & Khớp đơn (/api/jobs/...).

  Future<Map<String, dynamic>> postWithHeaders(
    String endpoint,
    Map<String, dynamic> data, {
    Map<String, String>? headers,
    Duration? timeout,
  }) => _guard(() async {
    final response = await http.post(
      Uri.parse('$baseUrl/$endpoint'),
      headers: await _headers(headers),
      body: jsonEncode(data),
    );
    return _decodeOrThrow(response);
  }, timeout: timeout);

  Future<Map<String, dynamic>> putWithHeaders(
    String endpoint,
    Map<String, dynamic> data, {
    Map<String, String>? headers,
  }) => _guard(() async {
    final response = await http.put(
      Uri.parse('$baseUrl/$endpoint'),
      headers: await _headers(headers),
      body: jsonEncode(data),
    );
    return _decodeOrThrow(response);
  });

  Future<Map<String, dynamic>> deleteWithHeaders(
    String endpoint, {
    Map<String, String>? headers,
  }) => _guard(() async {
    final response = await http.delete(
      Uri.parse('$baseUrl/$endpoint'),
      headers: await _headers(headers),
    );
    return _decodeOrThrow(response);
  });

  Future<Map<String, dynamic>> getWithHeaders(
    String endpoint, {
    Map<String, String>? headers,
    Duration? timeout,
  }) => _guard(() async {
    final response = await http.get(Uri.parse('$baseUrl/$endpoint'), headers: await _headers(headers));
    return _decodeOrThrow(response);
  }, timeout: timeout);

  // ── Dành cho endpoint trả về JSON ARRAY thay vì object (vd:
  //    GET /api/wallet/transactions trả về List<transaction>) ──
  Future<List<dynamic>> getRawWithHeaders(
    String endpoint, {
    Map<String, String>? headers,
  }) => _guard(() async {
    final response = await http.get(Uri.parse('$baseUrl/$endpoint'), headers: await _headers(headers));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final decoded = jsonDecode(response.body);
      return decoded is List ? decoded : <dynamic>[];
    }
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }
    throw ApiException(
      response.statusCode,
      body['message']?.toString() ?? 'Lỗi không xác định',
      code: body['code']?.toString(),
      details: body,
    );
  });

  Map<String, dynamic> _decodeOrThrow(http.Response response) {
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    throw ApiException(
      response.statusCode,
      body['message']?.toString() ?? 'Lỗi không xác định',
      code: body['code']?.toString(),
      details: body,
    );
  }

// Thêm các phương thức delete khi cần
}
