// lib/views/customer/technicians/loyalty_policy_screen.dart
// Chính sách thợ cũ / thợ thân thiết — số liệu lấy từ server (settings/loyalty), có mặc định khi offline.
import 'package:flutter/material.dart';

import 'package:appthuetho/models/technician_profile.dart';
import 'package:appthuetho/services/technician_directory_service.dart';
import 'package:appthuetho/views/customer/technicians/tech_widgets.dart';

class LoyaltyPolicyScreen extends StatelessWidget {
  const LoyaltyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Chính sách thợ cũ & thân thiết', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17)),
        backgroundColor: kTechPrimary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: FutureBuilder<LoyaltyPolicy>(
        future: TechnicianDirectoryService().policy(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final p = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _intro(),
              const SizedBox(height: 16),
              _tierCard(
                color: kRegularColor,
                icon: Icons.history_rounded,
                title: 'Thợ cũ',
                condition: 'Thợ đã hoàn tất ít nhất ${p.regularMinJobs} đơn cho bạn trong ${p.relationshipWindowDays} ngày gần nhất.',
                benefits: [
                  'Xuất hiện trong mục "Thợ của bạn" ở trang chủ để đặt lại nhanh.',
                  'Đặt lại thợ: đơn được gửi RIÊNG cho thợ đó trong ${p.preferredWindowLabel} trước khi mở cho thợ khác.',
                  'Thợ bận hoặc từ chối: hệ thống tự tìm thợ khác gần bạn ngay, bạn không phải đặt lại. Thợ không bị trừ điểm khi từ chối đơn đặt lại.',
                ],
              ),
              const SizedBox(height: 12),
              _tierCard(
                color: kLoyalColor,
                icon: Icons.favorite_rounded,
                title: 'Thợ thân thiết',
                condition: 'Từ ${p.loyalMinJobs} đơn hoàn tất trở lên, điểm đánh giá trung bình bạn chấm từ ${p.loyalMinAvgRating.toStringAsFixed(p.loyalMinAvgRating % 1 == 0 ? 0 : 1)}★.',
                benefits: [
                  'Toàn bộ quyền lợi của thợ cũ.',
                  'Bảo hành tối thiểu ${p.loyalMinWarrantyDays} ngày cho đơn đặt lại thợ thân thiết — hệ thống tự nâng nếu thợ chọn ít hơn.',
                  'Thợ được giảm ${p.commissionDiscountLabel} phí hoa hồng nền tảng ở đơn đặt lại — giá bạn trả không đổi, thợ có thêm động lực phục vụ khách quen.',
                ],
              ),
              const SizedBox(height: 16),
              _rules(p),
            ],
          );
        },
      ),
    );
  }

  Widget _intro() => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF00AEEF), Color(0xFF0284C7)]),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          children: [
            Icon(Icons.handshake_rounded, color: Colors.white, size: 36),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Hài lòng với thợ nào, cứ đặt lại người đó. Thợ quen hiểu nhà bạn, bạn yên tâm hơn — và cả hai đều có ưu đãi.',
                style: TextStyle(color: Colors.white, fontSize: 13.5, height: 1.45, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      );

  Widget _tierCard({
    required Color color,
    required IconData icon,
    required String title,
    required String condition,
    required List<String> benefits,
  }) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(radius: 18, backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, color: color, size: 20)),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color))),
              ],
            ),
            const SizedBox(height: 10),
            Text('Điều kiện', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.grey.shade600)),
            const SizedBox(height: 4),
            Text(condition, style: const TextStyle(fontSize: 13.5, height: 1.4)),
            const SizedBox(height: 10),
            Text('Quyền lợi', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.grey.shade600)),
            ...benefits.map((b) => Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 16, color: color),
                      const SizedBox(width: 8),
                      Expanded(child: Text(b, style: const TextStyle(fontSize: 13.5, height: 1.4))),
                    ],
                  ),
                )),
          ],
        ),
      );

  Widget _rules(LoyaltyPolicy p) {
    final rules = [
      'Chỉ tính các đơn đặt và hoàn tất qua ứng dụng (đã nghiệm thu bằng mã OTP hoặc tự đóng). Đơn hủy không được tính.',
      'Đơn có tranh chấp, hoặc bạn đánh giá thợ từ 2★ trở xuống, sẽ tạm dừng quan hệ thợ cũ với thợ đó.',
      'Quan hệ được tính trong ${p.relationshipWindowDays} ngày gần nhất; lâu không đặt lại thì cấp độ sẽ giảm dần.',
      'Chỉ đặt lại được khi thợ đang trực tuyến, đã được duyệt và có nhận đúng loại dịch vụ bạn cần.',
      'Không trao đổi để thanh toán ngoài ứng dụng: đơn ngoài app không được bảo hành, không được tính quyền lợi.',
      'Hệ thống tính toàn bộ cấp độ và quyền lợi tự động; chính sách có thể điều chỉnh và sẽ cập nhật tại màn hình này.',
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Quy định chung', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kTechText)),
          const SizedBox(height: 6),
          for (var i = 0; i < rules.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 20, child: Text('${i + 1}.', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.grey.shade600))),
                  Expanded(child: Text(rules[i], style: TextStyle(fontSize: 13, color: Colors.grey.shade800, height: 1.4))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
