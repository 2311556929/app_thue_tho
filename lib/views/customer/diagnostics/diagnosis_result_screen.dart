// lib/views/customer/diagnostics/diagnosis_result_screen.dart
// ============================================================
// BƯỚC 2 (Lớp 2 - Hệ thống/AI) của luồng "Chẩn đoán 3 lớp":
// Hiển thị Top nguyên nhân khả thi (kèm %) + Khoảng chi phí dự kiến +
// Phí kiểm tra tận nơi (cố định) + Cảnh báo minh bạch — đúng nội dung
// "Bước 2" trong tài liệu đặc tả UX Flow, để tạo sự tin tưởng và minh
// bạch hóa cấu trúc chi phí NGAY TỪ ĐẦU, trước khi khách quyết định
// đặt thợ.
// ============================================================
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';

import '../../../models/diagnostic_models.dart';
import '../../../utils/formatters.dart';
import '../post_job_screen.dart';

const Color _kPrimary = Color(0xFF00AEEF);
const Color _kBackground = Color(0xFFF9FAFB);

class DiagnosisResultScreen extends StatelessWidget {
  final String deviceType;
  final String? deviceBrand;
  final List<DiagnosticSymptom> selectedSymptoms;
  final String extraNotes;
  final List<String> mediaUrls;
  final DiagnosisResult diagnosis;
  final bool isScheduling;
  final String? assetId;

  const DiagnosisResultScreen({
    super.key,
    required this.deviceType,
    this.deviceBrand,
    required this.selectedSymptoms,
    required this.extraNotes,
    required this.mediaUrls,
    required this.diagnosis,
    this.isScheduling = false,
    this.assetId,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBackground,
      appBar: AppBar(
        title: const Text('Kết quả chẩn đoán sơ bộ', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 17)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios, color: Colors.white, size: 20), onPressed: () => Navigator.pop(context)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _StepBadge(step: 2, total: 3, label: 'Chẩn đoán sơ bộ & khoảng giá'),
            const SizedBox(height: 16),

            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.build_circle_outlined, color: _kPrimary, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          deviceBrand != null && deviceBrand!.isNotEmpty ? '$deviceType — $deviceBrand' : deviceType,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: Color(0xFF1F2937)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: selectedSymptoms
                        .map((s) => Chip(
                              label: Text('${s.icon} ${s.label}', style: const TextStyle(fontSize: 12.5)),
                              backgroundColor: Colors.grey.shade100,
                              side: BorderSide(color: Colors.grey.shade300),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.auto_awesome, color: Colors.green, size: 20),
                      SizedBox(width: 8),
                      Expanded(child: Text('Nhóm nguyên nhân khả thi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Color(0xFF1F2937)))),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ...diagnosis.topCauses.map((c) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(c.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500))),
                                Text('${(c.probability * 100).round()}%', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _kPrimary)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: c.probability.clamp(0, 1),
                                minHeight: 8,
                                backgroundColor: Colors.grey.shade200,
                                valueColor: const AlwaysStoppedAnimation(_kPrimary),
                              ),
                            ),
                          ],
                        ),
                      )),
                ],
              ),
            ),
            const SizedBox(height: 16),

            _card(
              color: const Color(0xFFFFF7ED),
              borderColor: Colors.orange.shade200,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.payments_outlined, color: Colors.orange.shade800, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Khoảng chi phí dự kiến', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Colors.orange.shade900))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FitText(
                    '${formatVnd(diagnosis.priceMin)} - ${formatVnd(diagnosis.priceMax)}',
                    alignment: Alignment.centerLeft,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.orange.shade900),
                  ),
                  const SizedBox(height: 4),
                  Text('(Bao gồm phí công + vật tư dự kiến)', style: TextStyle(fontSize: 12, color: Colors.orange.shade800)),
                  const Divider(height: 24),
                  Row(
                    children: [
                      Icon(Icons.local_shipping_outlined, color: Colors.orange.shade800, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Phí kiểm tra tận nơi (cố định)', style: TextStyle(fontSize: 13, color: Colors.orange.shade900, fontWeight: FontWeight.w600))),
                      const SizedBox(width: 8),
                      Text(formatVnd(diagnosis.inspectionFee), style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.orange.shade900)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Chỉ mất phí này nếu sau khi kiểm tra bạn KHÔNG đồng ý sửa. '
                    'Nếu đồng ý sửa, phí này được khấu trừ thẳng vào tổng hóa đơn.',
                    style: TextStyle(fontSize: 12, color: Colors.orange.shade800, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            _card(
              color: const Color(0xFFF0F9FF),
              borderColor: Colors.blue.shade200,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.verified_user_outlined, color: Colors.blue.shade700, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Thợ chỉ được phép báo giá chính thức sau khi làm đủ các bước kiểm tra tiêu chuẩn '
                      'và xuất phiếu báo giá trên App — bạn sẽ được xem và duyệt giá trước khi thợ tiến hành sửa.',
                      style: TextStyle(fontSize: 12.5, color: Colors.blue.shade900, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PostJobScreen(
                        selectedService: deviceType,
                        isScheduling: isScheduling,
                        diagnosticDeviceType: deviceType,
                        diagnosticDeviceBrand: deviceBrand,
                        diagnosticSymptomCodes: selectedSymptoms.map((s) => s.code).toList(),
                        diagnosticMediaUrls: mediaUrls,
                        diagnosticNotes: extraNotes,
                        diagnosisResult: diagnosis,
                        assetId: assetId,
                      ),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  elevation: 4,
                ),
                child: const FitText('XÁC NHẬN ĐẶT THỢ CHẨN ĐOÁN', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, letterSpacing: 0.3)),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Quay lại chỉnh sửa triệu chứng', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card({required Widget child, Color? color, Color? borderColor}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: borderColor != null ? Border.all(color: borderColor) : null,
        boxShadow: color == null ? [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 20, offset: const Offset(0, 4))] : null,
      ),
      child: child,
    );
  }
}

class _StepBadge extends StatelessWidget {
  final int step;
  final int total;
  final String label;
  const _StepBadge({required this.step, required this.total, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: _kPrimary, shape: BoxShape.circle),
          child: Text('$step', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Bước $step/$total — $label',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF1F2937)),
          ),
        ),
      ],
    );
  }
}
