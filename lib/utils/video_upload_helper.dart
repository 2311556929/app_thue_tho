// lib/utils/video_upload_helper.dart
// ============================================================
// TRỤ CỘT 2.1 — Upload clip video ngắn (10-15s) mô tả sự cố lên backend
// (MongoDB, xem routes/media.js) — cùng kiến trúc với
// image_upload_helper.dart nhưng KHÔNG có fallback Base64-trong-Firestore
// như ảnh, vì video luôn lớn hơn nhiều so với giới hạn ~1MB/document
// của Firestore. Nếu backend không tải lên được, người dùng cần thử
// lại (kiểm tra mạng) thay vì âm thầm lưu tạm một đường dẫn không dùng
// được về sau.
// ============================================================
import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import '../services/api_service.dart';

class VideoUploadResult {
  final String url;
  final int sizeBytes;
  const VideoUploadResult({required this.url, required this.sizeBytes});
}

class VideoUploadHelper {
  /// Giới hạn dung lượng video gửi đi — khớp với MAX_VIDEO_BYTES ở
  /// backend (routes/media.js) để báo lỗi SỚM ngay trên máy, không đợi
  /// upload xong rồi mới bị backend từ chối.
  static const int maxBytes = 8 * 1024 * 1024; // 8MB

  /// Upload video [file] (đã quay/giới hạn thời lượng qua ImagePicker,
  /// xem symptom_selection_screen.dart), gắn với [folder]
  /// ('diagnosis_videos' | 'incident_clips') và [subId] (uid người dùng).
  static Future<VideoUploadResult> upload({
    required File file,
    required String folder,
    required String subId,
  }) async {
    final bytes = await file.readAsBytes();
    if (bytes.length > maxBytes) {
      throw Exception(
        'Video quá lớn (${(bytes.length / 1024 / 1024).toStringAsFixed(1)}MB). '
        'Vui lòng quay clip ngắn hơn hoặc chất lượng thấp hơn '
        '(tối đa ${(maxBytes / 1024 / 1024).toStringAsFixed(0)}MB).',
      );
    }

    final b64 = base64Encode(bytes);
    final dataUri = 'data:video/mp4;base64,$b64';

    final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    final response = await http
        .post(
          Uri.parse('${ApiService.baseUrl}/media/video'),
          headers: {
            'Content-Type': 'application/json',
            if (idToken != null) 'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode({'folder': folder, 'base64': dataUri}),
        )
        .timeout(const Duration(seconds: 45)); // video nặng hơn ảnh, cho thêm thời gian

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final url = data['url'] as String?;
      if (url != null && url.isNotEmpty) {
        return VideoUploadResult(url: url, sizeBytes: bytes.length);
      }
    }

    String message = 'Không thể tải video lên, vui lòng thử lại';
    try {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['message'] is String) message = data['message'];
    } catch (_) {}
    throw Exception(message);
  }
}
