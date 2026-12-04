// lib/models/diagnostic_models.dart
// ============================================================
// Model cho luồng "Chẩn đoán 3 lớp" (Bước 1 & 2):
//   - DiagnosticSymptom : 1 triệu chứng trong checklist icon (Bước 1),
//     lấy từ GET /api/diagnostics/symptoms — khớp với dữ liệu do
//     diagnosticService.js (backend) trả về.
//   - DiagnosisCause     : 1 nguyên nhân khả thi kèm xác suất (%).
//   - DiagnosisResult     : kết quả rule engine (Bước 2) — Top nguyên
//     nhân + khoảng giá dự kiến + phí kiểm tra cố định, từ
//     POST /api/diagnostics/analyze.
// ============================================================

class DiagnosisCause {
  final String name;
  final double probability; // 0.0 - 1.0

  DiagnosisCause({required this.name, required this.probability});

  factory DiagnosisCause.fromJson(Map<String, dynamic> json) {
    return DiagnosisCause(
      name: json['name'] ?? '',
      probability: (json['probability'] ?? 0).toDouble(),
    );
  }
}

class DiagnosticSymptom {
  final String code;
  final String label;
  final String icon; // emoji, hiển thị trực quan như trong tài liệu đặc tả
  final List<DiagnosisCause> causes;
  final double priceMin;
  final double priceMax;

  DiagnosticSymptom({
    required this.code,
    required this.label,
    required this.icon,
    required this.causes,
    required this.priceMin,
    required this.priceMax,
  });

  factory DiagnosticSymptom.fromJson(Map<String, dynamic> json) {
    return DiagnosticSymptom(
      code: json['code'] ?? '',
      label: json['label'] ?? '',
      icon: json['icon'] ?? '❓',
      causes: (json['causes'] as List<dynamic>? ?? [])
          .map((c) => DiagnosisCause.fromJson(c as Map<String, dynamic>))
          .toList(),
      priceMin: (json['priceMin'] ?? 0).toDouble(),
      priceMax: (json['priceMax'] ?? 0).toDouble(),
    );
  }
}

class MatchedSymptomRef {
  final String code;
  final String label;
  MatchedSymptomRef({required this.code, required this.label});

  factory MatchedSymptomRef.fromJson(Map<String, dynamic> json) {
    return MatchedSymptomRef(code: json['code'] ?? '', label: json['label'] ?? '');
  }
}

class DiagnosisResult {
  final List<DiagnosisCause> topCauses;
  final double priceMin;
  final double priceMax;
  final double inspectionFee;
  final List<MatchedSymptomRef> matchedSymptoms;

  DiagnosisResult({
    required this.topCauses,
    required this.priceMin,
    required this.priceMax,
    required this.inspectionFee,
    required this.matchedSymptoms,
  });

  factory DiagnosisResult.fromJson(Map<String, dynamic> json) {
    return DiagnosisResult(
      topCauses: (json['topCauses'] as List<dynamic>? ?? [])
          .map((c) => DiagnosisCause.fromJson(c as Map<String, dynamic>))
          .toList(),
      priceMin: (json['priceMin'] ?? 0).toDouble(),
      priceMax: (json['priceMax'] ?? 0).toDouble(),
      inspectionFee: (json['inspectionFee'] ?? 0).toDouble(),
      matchedSymptoms: (json['matchedSymptoms'] as List<dynamic>? ?? [])
          .map((s) => MatchedSymptomRef.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}

// ============================================================
// Model cho luồng "Chẩn đoán 3 lớp" phía App Thợ (Bước 4 & 5):
//   - PartCatalogItem : 1 hạng mục vật tư/công NIÊM YẾT, lấy từ
//     GET /api/diagnostics/parts?deviceType=... — thợ chọn từ đây khi
//     xuất Báo giá số, KHÔNG được tự nhập giá tay (chống "hét giá").
// ============================================================
class PartCatalogItem {
  final String code;
  final String name;
  final double price;
  final bool isLabor;

  PartCatalogItem({required this.code, required this.name, required this.price, required this.isLabor});

  factory PartCatalogItem.fromJson(Map<String, dynamic> json) {
    return PartCatalogItem(
      code: json['code'] ?? '',
      name: json['name'] ?? '',
      price: (json['price'] ?? 0).toDouble(),
      isLabor: json['isLabor'] == true,
    );
  }
}
