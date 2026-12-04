// lib/utils/image_upload_helper.dart
//
// ĐÃ SỬA: trước đây upload ảnh lên Firebase Storage, nhưng Storage giờ
// yêu cầu bật gói Blaze (trả phí theo dung lượng/băng thông) để dùng
// được, nên không còn phù hợp cho dự án. Toàn bộ ảnh (job_images,
// chat_images, avatars, provider_docs...) giờ được upload lên chính
// BACKEND Node.js hiện có, lưu dạng nhị phân trong MongoDB (miễn phí,
// không phát sinh chi phí thêm) — xem backend/src/routes/images.js.
//
// Nếu backend không kết nối được (mất mạng, chưa bật server...), tự
// động fallback lưu ảnh dạng Base64 (data URI) ngay trong Firestore để
// không làm gián đoạn luồng đăng bài/gửi ảnh của người dùng.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/api_service.dart';

// Ảnh 1x1 trong suốt dùng làm giá trị dự phòng AN TOÀN khi không thể
// giải mã được base64 — luôn là bytes PNG hợp lệ nên KHÔNG BAO GIỜ ném
// exception, tránh lặp lại lỗi "Exception: Invalid image data" crash
// đỏ toàn màn hình (do base64Decode() chạy đồng bộ ngay trong lúc dựng
// widget, errorBuilder/onBackgroundImageError chỉ bắt được lỗi xảy ra
// KHÔNG ĐỒNG BỘ trong lúc tải ảnh, không bắt được exception đồng bộ này).
final Uint8List _kTransparentPixel = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Trả về đúng [ImageProvider] cho một chuỗi ảnh, dù đó là URL bình
/// thường (https://... — ảnh lưu ở backend MongoDB) hay data URI
/// base64 (data:image/...;base64,...) được tạo ra khi fallback.
/// Dùng hàm này thay cho NetworkImage(url) trực tiếp ở mọi nơi hiển
/// thị avatar / ảnh đính kèm để tránh crash khi gặp data URI.
///
/// ĐÃ SỬA: base64Decode() chạy ĐỒNG BỘ ngay tại đây — nếu chuỗi base64
/// bị hỏng/thiếu ký tự vì bất kỳ lý do gì, nó ném exception ngay lập
/// tức trong lúc dựng widget, TRƯỚC KHI Image/CircleAvatar kịp gắn
/// errorBuilder/onBackgroundImageError để bắt lỗi — Flutter hiển thị
/// thẳng màn hình lỗi đỏ mặc định ("Exception: Invalid image data").
/// Bọc try/catch tại đây để luôn trả về 1 ImageProvider hợp lệ, đẩy
/// mọi lỗi hiển thị (nếu có) sang đúng luồng bất đồng bộ mà
/// errorBuilder/onBackgroundImageError của nơi gọi có thể xử lý được.
ImageProvider smartImageProvider(String url) {
  if (url.startsWith('data:image')) {
    try {
      final base64Part = url.substring(url.indexOf(',') + 1);
      return MemoryImage(base64Decode(base64Part));
    } catch (e) {
      debugPrint('⚠️ Dữ liệu ảnh base64 không hợp lệ, dùng ảnh trống thay thế: $e');
      return MemoryImage(_kTransparentPixel);
    }
  }
  if (url.isEmpty) {
    return MemoryImage(_kTransparentPixel);
  }
  return NetworkImage(url);
}

class ImageUploadResult {
  final String url;
  final bool usedFallback;
  const ImageUploadResult({required this.url, required this.usedFallback});
}

class ImageUploadHelper {
  /// Giới hạn kích thước ảnh gửi đi (áp dụng cho cả 2 đường: upload lên
  /// backend lẫn fallback Base64 trong Firestore), để tránh request quá
  /// nặng. Ảnh nên được nén qua image_picker (imageQuality/maxWidth)
  /// trước khi gọi hàm này, như các màn hình đang làm.
  static const int _maxBytes = 1800 * 1024; // ~1.8MB (backend cho phép tới 2MB)
  static const int _maxFallbackBytes = 700 * 1024; // Firestore doc phải < 1MB

  /// Upload ảnh [file], gắn với [folder] (job_images, chat_images,
  /// avatars, provider_docs...) và [subId] (thường là uid người dùng).
  /// Trả về URL dùng để hiển thị (link backend hoặc data: URI base64).
  static Future<ImageUploadResult> upload({
    required File file,
    required String folder,
    required String subId,
  }) async {
    final bytes = await file.readAsBytes();
    return uploadBytes(bytes: bytes, folder: folder, subId: subId, fileName: 'photo.jpg');
  }

  /// Biến thể nhận thẳng [bytes] thay vì File — dùng cho ảnh được tạo
  /// trực tiếp trong app (không phải chụp/chọn từ máy), ví dụ ảnh chữ
  /// ký cảm ứng ở màn hình nghiệm thu SOP (signature_pad_screen.dart).
  static Future<ImageUploadResult> uploadBytes({
    required Uint8List bytes,
    required String folder,
    required String subId,
    String fileName = 'image.png',
  }) async {
    if (bytes.length > _maxBytes) {
      throw Exception(
        'Ảnh quá lớn (${(bytes.length / 1024).toStringAsFixed(0)}KB). '
        'Vui lòng chọn ảnh có dung lượng nhỏ hơn '
        '${(_maxBytes / 1024).toStringAsFixed(0)}KB.',
      );
    }

    final b64 = base64Encode(bytes);
    final mimeType = fileName.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
    final dataUri = 'data:$mimeType;base64,$b64';

    // 1) Thử upload lên backend (MongoDB) trước — đường đi chính, miễn phí.
    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      final response = await http
          .post(
            Uri.parse('${ApiService.baseUrl}/images'),
            headers: {
              'Content-Type': 'application/json',
              if (idToken != null) 'Authorization': 'Bearer $idToken',
            },
            body: jsonEncode({'folder': folder, 'base64': dataUri}),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final url = data['url'] as String?;
        if (url != null && url.isNotEmpty) {
          return ImageUploadResult(url: url, usedFallback: false);
        }
      }
      throw Exception('Backend trả về phản hồi không hợp lệ');
    } catch (e) {
      // 2) Backend lỗi (mất mạng, chưa bật server, sai địa chỉ...) ->
      //    fallback lưu Base64 trực tiếp trong Firestore, không chặn
      //    người dùng.
      debugPrint('⚠️ Upload ảnh lên backend thất bại, dùng fallback Base64: $e');
      if (bytes.length > _maxFallbackBytes) {
        throw Exception(
          'Không thể tải ảnh lên máy chủ, và ảnh quá lớn để lưu tạm '
          '(${(bytes.length / 1024).toStringAsFixed(0)}KB > '
          '${(_maxFallbackBytes / 1024).toStringAsFixed(0)}KB). '
          'Vui lòng kiểm tra kết nối mạng hoặc chọn ảnh nhỏ hơn.',
        );
      }
      return ImageUploadResult(url: dataUri, usedFallback: true);
    }
  }
}
