// lib/utils/technician_tier.dart
//
// Hạng thợ hiển thị phía client — PHẢI khớp với ngưỡng (minJobs) và tên
// hạng trong backend `src/services/commissionService.js` (DEFAULT_SETTINGS
// .tiers). Đây chỉ dùng để HIỂN THỊ cho thợ biết mình đang ở hạng nào;
// con số hoa hồng THẬT vẫn do backend tính khi đơn hoàn thành, dựa trên
// cấu hình Admin có thể chỉnh — nên nếu Admin đổi ngưỡng bên backend,
// giá trị hiển thị ở đây có thể lệch cho tới khi được cập nhật lại.
import 'package:flutter/material.dart';

class TechnicianTier {
  final String name;
  final int minJobs;
  final Color color;
  final IconData icon;

  const TechnicianTier(this.name, this.minJobs, this.color, this.icon);
}

const List<TechnicianTier> kTechnicianTiers = [
  TechnicianTier('Đồng', 0, Color(0xFFCD7F32), Icons.emoji_events),
  TechnicianTier('Bạc', 20, Color(0xFF9E9E9E), Icons.workspace_premium),
  TechnicianTier('Vàng', 50, Color(0xFFFFC107), Icons.star),
  TechnicianTier('Kim cương', 100, Color(0xFF00D4FF), Icons.diamond),
];

/// Trả về hạng hiện tại dựa trên số đơn đã hoàn thành.
TechnicianTier resolveTechnicianTier(int completedJobsCount) {
  TechnicianTier current = kTechnicianTiers.first;
  for (final tier in kTechnicianTiers) {
    if (completedJobsCount >= tier.minJobs) current = tier;
  }
  return current;
}

/// Trả về hạng kế tiếp (null nếu đã ở hạng cao nhất).
TechnicianTier? resolveNextTechnicianTier(int completedJobsCount) {
  for (final tier in kTechnicianTiers) {
    if (completedJobsCount < tier.minJobs) return tier;
  }
  return null;
}
