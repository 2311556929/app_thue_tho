// lib/views/customer/technicians/technician_directory_screen.dart
// Danh sách đầy đủ, 2 tab: "Thợ nổi bật" (lọc theo dịch vụ) và "Thợ của bạn" (thợ cũ / thân thiết).
import 'package:flutter/material.dart';

import 'package:appthuetho/models/technician_profile.dart';
import 'package:appthuetho/services/technician_directory_service.dart';
import 'package:appthuetho/views/customer/technicians/loyalty_policy_screen.dart';
import 'package:appthuetho/views/customer/technicians/tech_widgets.dart';
import 'package:appthuetho/views/customer/technicians/technician_profile_screen.dart';

class TechnicianDirectoryScreen extends StatelessWidget {
  /// 0 = Thợ nổi bật, 1 = Thợ của bạn
  final int initialTab;
  const TechnicianDirectoryScreen({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        appBar: AppBar(
          title: const Text('Thợ sửa chữa', style: TextStyle(fontWeight: FontWeight.w600)),
          backgroundColor: kTechPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          actions: [
            IconButton(
              tooltip: 'Chính sách thợ cũ & thân thiết',
              icon: const Icon(Icons.card_giftcard_rounded),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoyaltyPolicyScreen())),
            ),
          ],
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            labelStyle: TextStyle(fontWeight: FontWeight.w700),
            tabs: [Tab(text: 'Thợ nổi bật'), Tab(text: 'Thợ của bạn')],
          ),
        ),
        body: const TabBarView(children: [_FeaturedTab(), _MineTab()]),
      ),
    );
  }
}

class _FeaturedTab extends StatefulWidget {
  const _FeaturedTab();
  @override
  State<_FeaturedTab> createState() => _FeaturedTabState();
}

class _FeaturedTabState extends State<_FeaturedTab> with AutomaticKeepAliveClientMixin {
  static const _filters = ['Tất cả', 'Sửa điện', 'Sửa nước', 'Sửa điều hòa', 'Vệ sinh máy lạnh', 'Sửa tủ lạnh', 'Sửa máy giặt', 'Sửa TV'];
  final _service = TechnicianDirectoryService();
  String _filter = 'Tất cả';
  late Future<List<TechnicianProfile>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<List<TechnicianProfile>> _fetch() =>
      _service.featured(limit: 50, serviceType: _filter == 'Tất cả' ? null : _filter);

  Future<void> _reload() async {
    setState(() => _future = _fetch());
    await _future.catchError((_) => <TechnicianProfile>[]);
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            itemCount: _filters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final f = _filters[i];
              final selected = f == _filter;
              return ChoiceChip(
                label: Text(f, style: TextStyle(fontSize: 12.5, color: selected ? Colors.white : kTechText)),
                selected: selected,
                selectedColor: kTechPrimary,
                backgroundColor: Colors.white,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                onSelected: (_) {
                  if (selected) return;
                  _filter = f;
                  _reload();
                },
              );
            },
          ),
        ),
        Expanded(
          child: FutureBuilder<List<TechnicianProfile>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (snap.hasError) {
                return _EmptyState(icon: Icons.cloud_off_rounded, text: 'Không tải được danh sách thợ.', actionLabel: 'Thử lại', onAction: _reload);
              }
              final list = snap.data ?? const [];
              if (list.isEmpty) {
                return _EmptyState(icon: Icons.engineering_outlined, text: 'Chưa có thợ phù hợp với bộ lọc này.');
              }
              return RefreshIndicator(
                onRefresh: _reload,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => TechListTile(tech: list[i], rank: i < 3 && _filter == 'Tất cả' ? i + 1 : null),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MineTab extends StatefulWidget {
  const _MineTab();
  @override
  State<_MineTab> createState() => _MineTabState();
}

class _MineTabState extends State<_MineTab> with AutomaticKeepAliveClientMixin {
  final _service = TechnicianDirectoryService();
  late Future<MyTechniciansResult> _future;

  @override
  void initState() {
    super.initState();
    _future = _service.mine();
  }

  Future<void> _reload() async {
    setState(() => _future = _service.mine());
    await _future.catchError((_) => const MyTechniciansResult([], LoyaltyPolicy()));
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<MyTechniciansResult>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) {
          return _EmptyState(icon: Icons.cloud_off_rounded, text: 'Không tải được danh sách.', actionLabel: 'Thử lại', onAction: _reload);
        }
        final list = snap.data!.technicians;
        if (list.isEmpty) {
          return _EmptyState(
            icon: Icons.handshake_outlined,
            text: 'Chưa có thợ cũ.\nSau khi một đơn hoàn tất, thợ đã làm cho bạn sẽ xuất hiện ở đây để đặt lại nhanh.',
            actionLabel: 'Xem chính sách',
            onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoyaltyPolicyScreen())),
          );
        }
        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => TechListTile(tech: list[i], showRebook: true),
          ),
        );
      },
    );
  }
}

/// Một dòng thợ trong danh sách đầy đủ.
class TechListTile extends StatelessWidget {
  final TechnicianProfile tech;
  final int? rank;
  final bool showRebook;
  const TechListTile({super.key, required this.tech, this.rank, this.showRebook = false});

  @override
  Widget build(BuildContext context) {
    final rel = tech.relationship;
    final detail = rel != null && rel.isPrevious
        ? 'Đã làm ${rel.completedJobs} đơn cho bạn${rel.lastServiceType != null ? ' · ${rel.lastServiceType}' : ''}'
        : tech.serviceTypes.take(3).join(' · ');
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => TechnicianProfileScreen(technicianId: tech.id, initial: tech)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                children: [
                  TechAvatar(tech: tech, radius: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (rank != null) ...[
                              Icon(Icons.workspace_premium_rounded,
                                  size: 16, color: const [Color(0xFFF59E0B), Color(0xFF94A3B8), Color(0xFFB45309)][rank! - 1]),
                              const SizedBox(width: 3),
                            ],
                            Flexible(
                              child: Text(tech.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: kTechText)),
                            ),
                            const SizedBox(width: 6),
                            LoyaltyBadge(level: tech.level, compact: true),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            TechRatingLine(tech: tech),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text('${tech.completedJobs} đơn',
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                            ),
                          ],
                        ),
                        if (detail.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
                        ],
                      ],
                    ),
                  ),
                  if (!showRebook) Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
                ],
              ),
              if (showRebook) ...[
                const SizedBox(height: 10),
                RebookButton(tech: tech, dense: false),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  const _EmptyState({required this.icon, required this.text, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700, height: 1.45)),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 14),
                OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      );
}
