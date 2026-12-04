// lib/views/customer/technicians/tech_widgets.dart
// Thành phần giao diện dùng chung cho danh bạ thợ: ảnh đại diện, huy hiệu thợ cũ / thân thiết,
// dòng đánh giá, thẻ thợ ngang trên trang chủ và thao tác "Đặt lại thợ".
import 'package:flutter/material.dart';

import 'package:appthuetho/models/technician_profile.dart';
import 'package:appthuetho/utils/image_upload_helper.dart';
import 'package:appthuetho/views/customer/post_job_screen.dart';
import 'package:appthuetho/widgets/fit_text.dart';

const kTechPrimary = Color(0xFF00AEEF);
const kTechText = Color(0xFF1A1A2E);
const kLoyalColor = Color(0xFFE11D48);
const kRegularColor = Color(0xFF0EA5E9);

/// Ảnh đại diện: ảnh thật nếu có, nếu không (hoặc lỗi tải) thì chữ cái đầu trên nền màu theo tên —
/// không dùng ảnh mạng ngẫu nhiên giả làm mặt thợ như trước.
class TechAvatar extends StatelessWidget {
  final TechnicianProfile tech;
  final double radius;
  final bool showOnline;

  const TechAvatar({super.key, required this.tech, this.radius = 28, this.showOnline = true});

  static const _palette = [
    Color(0xFF00AEEF), Color(0xFF8B5CF6), Color(0xFFF97316), Color(0xFF10B981),
    Color(0xFFEC4899), Color(0xFF6366F1), Color(0xFF0D9488), Color(0xFFF59E0B),
  ];

  @override
  Widget build(BuildContext context) {
    final color = _palette[tech.id.hashCode.abs() % _palette.length];
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: color.withValues(alpha: 0.15),
      child: Text(tech.initials, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: radius * 0.8)),
    );
    final avatar = tech.avatar == null
        ? fallback
        : ClipOval(
            child: SizedBox(
              width: radius * 2,
              height: radius * 2,
              child: Image(
                image: smartImageProvider(tech.avatar!),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              ),
            ),
          );
    if (!showOnline) return avatar;
    final dot = radius * 0.42;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: dot,
            height: dot,
            decoration: BoxDecoration(
              color: tech.isOnline ? const Color(0xFF22C55E) : Colors.grey.shade400,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

/// Huy hiệu "Thân thiết" / "Thợ cũ".
class LoyaltyBadge extends StatelessWidget {
  final LoyaltyLevel level;
  final bool compact;
  const LoyaltyBadge({super.key, required this.level, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (level == LoyaltyLevel.none) return const SizedBox.shrink();
    final loyal = level == LoyaltyLevel.loyal;
    final color = loyal ? kLoyalColor : kRegularColor;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 2 : 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(loyal ? Icons.favorite_rounded : Icons.history_rounded, size: compact ? 10 : 12, color: color),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              loyal ? 'Thân thiết' : 'Thợ cũ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: compact ? 9.5 : 11, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// "★ 4.8 (126)" — thợ chưa có đánh giá thì ghi "Thợ mới".
class TechRatingLine extends StatelessWidget {
  final TechnicianProfile tech;
  final double fontSize;
  const TechRatingLine({super.key, required this.tech, this.fontSize = 12});

  @override
  Widget build(BuildContext context) {
    if (tech.ratingCount == 0) {
      return Text('Thợ mới', style: TextStyle(fontSize: fontSize, color: Colors.grey.shade500, fontWeight: FontWeight.w600));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, color: const Color(0xFFFFC107), size: fontSize + 3),
        const SizedBox(width: 2),
        Text(tech.rating.toStringAsFixed(1), style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700)),
        const SizedBox(width: 3),
        Flexible(
          child: Text('(${tech.ratingCount})',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: fontSize - 1, color: Colors.grey.shade500)),
        ),
      ],
    );
  }
}

/// Thẻ thợ dạng dọc cho danh sách cuộn ngang ở trang chủ (chiều rộng cố định, chiều cao do
/// danh sách cha quy định — mọi dòng chữ đều 1 dòng để không tràn trên máy nhỏ).
class TechCompactCard extends StatelessWidget {
  final TechnicianProfile tech;
  final VoidCallback onTap;
  final Widget? footer;

  const TechCompactCard({super.key, required this.tech, required this.onTap, this.footer});

  @override
  Widget build(BuildContext context) {
    final subtitle = tech.serviceTypes.isNotEmpty ? tech.serviceTypes.first : '${tech.completedJobs} đơn';
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 132,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: tech.level == LoyaltyLevel.loyal ? Border.all(color: kLoyalColor.withValues(alpha: 0.35)) : null,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: Column(
          children: [
            TechAvatar(tech: tech, radius: 26),
            const SizedBox(height: 8),
            Text(tech.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: kTechText)),
            const SizedBox(height: 3),
            TechRatingLine(tech: tech, fontSize: 11),
            const SizedBox(height: 3),
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500)),
            const Spacer(),
            if (footer != null) footer!,
          ],
        ),
      ),
    );
  }
}

/// Nút nhỏ "Đặt lại" trên thẻ thợ cũ.
class RebookButton extends StatelessWidget {
  final TechnicianProfile tech;
  final bool dense;
  const RebookButton({super.key, required this.tech, this.dense = true});

  @override
  Widget build(BuildContext context) {
    final enabled = tech.canRebook && tech.isOnline;
    return SizedBox(
      width: double.infinity,
      height: dense ? 30 : 46,
      child: ElevatedButton(
        onPressed: () => openRebook(context, tech),
        style: ElevatedButton.styleFrom(
          backgroundColor: enabled ? (tech.level == LoyaltyLevel.loyal ? kLoyalColor : kTechPrimary) : Colors.grey.shade300,
          foregroundColor: enabled ? Colors.white : Colors.grey.shade700,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(dense ? 10 : 14)),
        ),
        child: FitText(
          enabled ? 'Đặt lại thợ này' : (tech.canRebook ? 'Đang ngoại tuyến' : 'Không đặt lại được'),
          style: TextStyle(fontSize: dense ? 11.5 : 15, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Mở form đặt đơn dành riêng cho thợ cũ. Server kiểm tra lại toàn bộ điều kiện khi tạo đơn.
void openRebook(BuildContext context, TechnicianProfile tech) {
  if (!tech.canRebook) {
    final reason = tech.relationship?.blockedReason;
    final msg = !tech.isActive
        ? 'Thợ này hiện tạm ngừng nhận việc.'
        : reason == 'DISPUTE'
            ? 'Đơn gần đây với thợ này có tranh chấp nên không áp dụng đặt lại thợ cũ.'
            : reason == 'LOW_RATING'
                ? 'Bạn từng đánh giá thợ này thấp nên hệ thống không ưu tiên ghép lại.'
                : 'Chỉ đặt lại được thợ đã từng hoàn tất đơn cho bạn.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    return;
  }
  if (!tech.isOnline) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Thợ đang ngoại tuyến. Hãy thử lại sau hoặc đặt đơn thường để hệ thống tìm thợ khác.')),
    );
    return;
  }
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => PostJobScreen(
        selectedService: tech.relationship?.lastServiceType,
        preferredTechnician: tech,
      ),
    ),
  );
}
