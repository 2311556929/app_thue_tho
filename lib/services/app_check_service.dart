// lib/services/app_check_service.dart
// ============================================================
// FIREBASE APP CHECK (Phase 6B) — chứng minh request tới backend đến từ app thật (Play Integrity trên
// Android, DeviceCheck trên iOS), không phải script dùng token đăng nhập lấy trộm.
//   - activate(): gọi một lần sau Firebase.initializeApp (main.dart).
//   - token(): ApiService gắn vào header X-Firebase-AppCheck của MỌI request tới backend. Thư viện tự
//     lưu đệm và làm mới token (khoảng nửa thời hạn), nên gọi mỗi request không tốn thêm mạng.
// Bản debug dùng debug provider: lần chạy đầu, logcat/Xcode in ra "debug token" — đăng ký token đó ở
// Firebase Console → App Check → Apps → Manage debug tokens (xem docs/PHASE_6B.md).
//
// Backend chỉ CHẶN request thiếu token khi đặt APP_CHECK_MODE=enforce (mặc định off; nên bật monitor
// trước để đo tỷ lệ người dùng còn app cũ).
//
// Gói firebase_app_check 0.4.x (đi cùng firebase_core 4.x): dùng tham số androidProvider/appleProvider.
// Khi nâng lên firebase_core 5 / firebase_app_check 0.5 phải đổi sang providerAndroid/providerApple.
// ============================================================
// ignore_for_file: deprecated_member_use
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

class AppCheckService {
  AppCheckService._();

  static const String header = 'X-Firebase-AppCheck';
  static bool _active = false;

  static Future<void> activate() async {
    if (kIsWeb) return; // web chưa cấu hình reCAPTCHA cho App Check
    try {
      await FirebaseAppCheck.instance.activate(
        androidProvider: kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
        appleProvider: kDebugMode ? AppleProvider.debug : AppleProvider.deviceCheck,
      );
      await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);
      _active = true;
    } catch (e) {
      // Không chặn mở app: backend ở chế độ off/monitor vẫn phục vụ; ở enforce sẽ báo cần cập nhật app.
      debugPrint('⚠️ Không bật được App Check: $e');
    }
  }

  /// Token hiện tại (đã lưu đệm) hoặc null nếu App Check chưa bật / thiết bị không chứng thực được.
  static Future<String?> token() async {
    if (!_active) return null;
    try {
      return await FirebaseAppCheck.instance.getToken();
    } catch (e) {
      debugPrint('⚠️ Không lấy được App Check token: $e');
      return null;
    }
  }
}
