// lib/config/app_config.dart
// ============================================================
// Cấu hình theo môi trường, truyền khi build bằng --dart-define.
// Để trống = chưa cấu hình: màn hình sẽ hiển thị "đang cập nhật" thay vì số giả.
//   flutter run --dart-define=SUPPORT_HOTLINE=0283xxxxxxx --dart-define=SUPPORT_EMAIL=help@...
// hoặc gom vào file:  flutter run --dart-define-from-file=config/dart_defines.json
//   (mẫu: config/dart_defines.example.json)
// ============================================================
class AppConfig {
  /// Địa chỉ backend, kết thúc bằng /api (vd https://api.appthuetho.vn/api).
  /// Trống = mặc định theo nền tảng (Android emulator 10.0.2.2, còn lại localhost).
  /// Địa chỉ người dùng tự đổi trong app (Cài đặt › Địa chỉ máy chủ) vẫn được ưu tiên hơn.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: '');

  /// true = dùng Firebase Emulator (Firestore :8080, Auth :9099) — CHỈ cho máy dev / kiểm thử.
  static const useFirebaseEmulator = bool.fromEnvironment('USE_FIREBASE_EMULATOR', defaultValue: false);

  /// Máy chạy emulator. Trống = 10.0.2.2 trên Android emulator, localhost trên nền tảng khác.
  /// Điện thoại thật: đặt IP LAN của máy chạy emulator (emulator phải lắng nghe 0.0.0.0).
  static const firebaseEmulatorHost = String.fromEnvironment('FIREBASE_EMULATOR_HOST', defaultValue: '');

  static const supportHotline = String.fromEnvironment('SUPPORT_HOTLINE', defaultValue: '');
  static const supportEmail = String.fromEnvironment('SUPPORT_EMAIL', defaultValue: '');
  // [6B] Khóa VNPAY/MoMo KHÔNG nằm trong app (ai giải nén APK cũng đọc được): backend giữ khóa, ký link thanh
  // toán và nhận IPN — xem lib/views/wallet/topup_screen.dart.
}
