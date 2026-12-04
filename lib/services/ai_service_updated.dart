// lib/services/ai_service_updated.dart
// ============================================================
// AiService — mọi lệnh gọi AI đi qua backend (/api/vision/*).
// App KHÔNG còn giữ API key Gemini. Khi mạng lỗi hoặc backend không khả
// dụng, chat của khách hàng rơi về tra cứu CSV cục bộ (fallback offline).
// ============================================================
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

import 'package:appthuetho/data/csv_knowledge_base.dart';
import 'package:appthuetho/services/api_service.dart';

class AiService {
  final ApiService _api = ApiService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  static final AiService _instance = AiService._();
  AiService._();

  Future<Map<String, String>> _headers() async {
    final idToken = await _auth.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  static Future<String> _encodeImage(File imageFile) async {
    final bytes = await imageFile.readAsBytes();
    return base64Encode(bytes);
  }

  /// Chat của KHÁCH với Thợ AI (có ảnh hoặc chỉ mô tả).
  static Future<String> chatWithAI(String message, File? imageFile) async {
    try {
      final body = <String, dynamic>{'scope': 'customer', 'message': message};
      if (imageFile != null) body['imageBase64'] = await _encodeImage(imageFile);

      final result = await _instance._api
          .postWithHeaders('vision/assistant', body, headers: await _instance._headers())
          .timeout(const Duration(seconds: 25));
      final text = (result['text'] as String? ?? '').trim();

      if (text.length < 25) return _fallbackFromCsv(message);
      return text;
    } catch (_) {
      return _fallbackFromCsv(message);
    }
  }

  /// Trợ lý hỗ trợ dành cho THỢ. Ném lỗi thật để màn hình hiển thị nguyên nhân.
  static Future<String> askProviderSupport(String message) async {
    final result = await _instance._api
        .postWithHeaders(
          'vision/assistant',
          {'scope': 'provider', 'message': message},
          headers: await _instance._headers(),
        )
        .timeout(const Duration(seconds: 25));
    final text = (result['text'] as String? ?? '').trim();
    if (text.isEmpty) throw Exception('Trợ lý không trả về nội dung');
    return text;
  }

  /// Gợi ý 3 chẩn đoán ngắn từ ảnh thiết bị.
  static Future<List<String>> analyzeAppliance(File imageFile) async {
    try {
      final result = await _instance._api
          .postWithHeaders(
            'vision/appliance-diagnosis',
            {'imageBase64': await _encodeImage(imageFile)},
            headers: await _instance._headers(),
          )
          .timeout(const Duration(seconds: 25));
      final list = (result['suggestions'] as List?) ?? const [];
      if (list.isEmpty) throw Exception('empty');
      return list.map((e) => e.toString()).toList();
    } catch (_) {
      return ['Kiểm tra nguồn điện', 'Kiểm tra dây kết nối', 'Gọi thợ kiểm tra'];
    }
  }

  /// Fallback offline: tra cứu CSV cục bộ khi không gọi được backend.
  static Future<String> _fallbackFromCsv(String message) async {
    final results = await CsvKnowledgeBase.search(message);

    if (results.isNotEmpty) {
      final item = results.first;
      final priceStr = CsvKnowledgeBase.formatPrice(
        item['price_min'] as int? ?? 0,
        item['price_max'] as int? ?? 0,
      );
      final warning = item['warning']?.toString() ?? '';
      final hasWarning = warning.isNotEmpty;

      return '''${hasWarning ? '$warning\n\n' : ''}🔧 Dựa vào mô tả, đây có thể là: **${item['fault_name']}**

✅ Làm ngay: ${item['safe_action']}

📋 Triệu chứng: ${item['symptoms']}

💰 Chi phí dự kiến: $priceStr

Gửi thêm ảnh thiết bị để tôi tư vấn chính xác hơn nhé! 📸''';
    }

    return '''🔧 Tôi cần thêm thông tin để tư vấn chính xác!

Bạn cho tôi biết:
• Thiết bị bị hỏng là gì? (điều hòa, tủ lạnh, điện, nước...)
• Triệu chứng cụ thể ra sao?
• Sự cố xảy ra từ khi nào?

Hoặc gửi ảnh thiết bị cho tôi phân tích nhé! 📸 😊''';
  }
}
