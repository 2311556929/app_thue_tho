// lib/views/customer/technicians/home_technician_sections.dart
// Hai mục trên trang chủ khách hàng:
//   - HomeMyTechniciansSection : "Thợ của bạn" (thợ cũ / thân thiết) — tự ẩn khi khách chưa có thợ cũ.
//   - HomeFeaturedTechniciansSection : "Thợ nổi bật" — dữ liệu server, bấm thẻ mở hồ sơ, "Xem tất cả".
import 'package:flutter/material.dart';

import 'package:appthuetho/models/technician_profile.dart';
import 'package:appthuetho/services/technician_directory_service.dart';
import 'package:appthuetho/views/customer/technicians/loyalty_policy_screen.dart';
import 'package:appthuetho/views/customer/technicians/tech_widgets.dart';
import 'package:appthuetho/views/customer/technicians/technician_directory_screen.dart';
import 'package:appthuetho/views/customer/technicians/technician_profile_screen.dart';

Widget _header(BuildContext context, String title, {String? subtitle, Widget? trailing}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTechText)),
                if (subtitle != null)
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );

Widget _seeAll(VoidCallback onTap) => TextButton(
      onPressed: onTap,
      child: const Text('Xem tất cả', style: TextStyle(color: kTechPrimary, fontWeight: FontWeight.w600)),
    );

void _openProfile(BuildContext context, TechnicianProfile t) => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TechnicianProfileScreen(technicianId: t.id, initial: t)),
    );

// ─────────────────────────────── Thợ của bạn ───────────────────────────────
class HomeMyTechniciansSection extends StatefulWidget {
  const HomeMyTechniciansSection({super.key});
  @override
  State<HomeMyTechniciansSection> createState() => _HomeMyTechniciansSectionState();
}

class _HomeMyTechniciansSectionState extends State<HomeMyTechniciansSection> {
  List<TechnicianProfile> _list = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await TechnicianDirectoryService().mine();
      if (mounted) setState(() => _list = r.technicians);
    } catch (_) {
      // Không tải được thì ẩn mục (đây là mục phụ, không chặn trang chủ).
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_list.isEmpty) return const SizedBox.shrink();
    final loyalCount = _list.where((t) => t.level == LoyaltyLevel.loyal).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(
            context,
            'Thợ của bạn',
            subtitle: loyalCount > 0 ? '$loyalCount thợ thân thiết · đặt lại được ưu tiên' : 'Thợ từng làm cho bạn · đặt lại được ưu tiên',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Chính sách thợ cũ & thân thiết',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.info_outline_rounded, color: kTechPrimary, size: 20),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoyaltyPolicyScreen())),
                ),
                _seeAll(() async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const TechnicianDirectoryScreen(initialTab: 1)));
                  _load();
                }),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 232,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 2, 4, 8),
              itemCount: _list.length,
              itemBuilder: (_, i) {
                final t = _list[i];
                return TechCompactCard(
                  tech: t,
                  onTap: () => _openProfile(context, t),
                  footer: Column(
                    children: [
                      LoyaltyBadge(level: t.level, compact: true),
                      const SizedBox(height: 4),
                      Text('${t.relationship?.completedJobs ?? 0} đơn với bạn',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600)),
                      const SizedBox(height: 6),
                      RebookButton(tech: t),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────── Thợ nổi bật ───────────────────────────────
class HomeFeaturedTechniciansSection extends StatefulWidget {
  const HomeFeaturedTechniciansSection({super.key});
  @override
  State<HomeFeaturedTechniciansSection> createState() => _HomeFeaturedTechniciansSectionState();
}

class _HomeFeaturedTechniciansSectionState extends State<HomeFeaturedTechniciansSection> {
  late Future<List<TechnicianProfile>> _future;

  @override
  void initState() {
    super.initState();
    _future = TechnicianDirectoryService().featured(limit: 10);
  }

  void _retry() => setState(() => _future = TechnicianDirectoryService().featured(limit: 10));

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(
          context,
          'Thợ nổi bật',
          subtitle: 'Đã xác minh · xếp theo đánh giá & kinh nghiệm',
          trailing: _seeAll(() => Navigator.push(context, MaterialPageRoute(builder: (_) => const TechnicianDirectoryScreen()))),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 186,
          child: FutureBuilder<List<TechnicianProfile>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 2, 4, 8),
                  itemCount: 4,
                  itemBuilder: (_, __) => Container(
                    width: 132,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  ),
                );
              }
              if (snap.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Không tải được danh sách thợ', style: TextStyle(color: Colors.grey.shade500)),
                      TextButton(onPressed: _retry, child: const Text('Thử lại')),
                    ],
                  ),
                );
              }
              final list = snap.data ?? const [];
              if (list.isEmpty) {
                return Center(child: Text('Chưa có thợ nào được xác minh', style: TextStyle(color: Colors.grey.shade400)));
              }
              return ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 2, 4, 8),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final t = list[i];
                  return TechCompactCard(
                    tech: t,
                    onTap: () => _openProfile(context, t),
                    footer: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(color: kTechPrimary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
                      child: Text('${t.completedJobs} đơn hoàn thành',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5, color: kTechPrimary, fontWeight: FontWeight.w600)),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
