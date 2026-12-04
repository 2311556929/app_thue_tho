// lib/views/provider/tier/my_tier_screen.dart
// ============================================================
// TRỤ CỘT 3.2 — Màn hình "Hạng của tôi" (App Thợ): hiện hạng hiện tại,
// đặc quyền đang có, và phần còn thiếu để lên hạng tiếp theo — tạo
// động lực thợ gắn bó lâu dài & tuân thủ SOP/chất lượng dịch vụ.
// ============================================================
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';

import '../../../services/tier_service.dart';

const Color _kPrimary = Color(0xFF00AEEF);

const Map<String, Color> _tierColors = {
  'Đồng': Color(0xFFB08D57),
  'Bạc': Color(0xFF9CA3AF),
  'Vàng': Color(0xFFF59E0B),
  'Kim Cương': Color(0xFF38BDF8),
};

class MyTierScreen extends StatefulWidget {
  const MyTierScreen({super.key});

  @override
  State<MyTierScreen> createState() => _MyTierScreenState();
}

class _MyTierScreenState extends State<MyTierScreen> {
  final TierService _service = TierService();
  Map<String, dynamic>? _info;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final info = await _service.getMyTierInfo();
      if (!mounted) return;
      setState(() => _info = info);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Không tải được thông tin hạng: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text('Hạng của tôi', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 17)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _kPrimary))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center)))
              : RefreshIndicator(onRefresh: _load, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    final tier = Map<String, dynamic>.from(_info!['tier']);
    final stats = Map<String, dynamic>.from(_info!['stats']);
    final nextTier = _info!['nextTier'] != null ? Map<String, dynamic>.from(_info!['nextTier']) : null;
    final gap = _info!['gapToNext'] != null ? Map<String, dynamic>.from(_info!['gapToNext']) : null;
    final color = _tierColors[tier['name']] ?? Colors.grey;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildTierBadgeCard(tier, color),
        const SizedBox(height: 16),
        _buildStatsCard(stats),
        const SizedBox(height: 16),
        _buildBenefitsCard(tier, color),
        if (nextTier != null && gap != null) ...[
          const SizedBox(height: 16),
          _buildNextTierCard(nextTier, gap),
        ],
      ],
    );
  }

  Widget _buildTierBadgeCard(Map<String, dynamic> tier, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color, color.withOpacity(0.7)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: color.withOpacity(0.35), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Column(
        children: [
          const Icon(Icons.emoji_events_rounded, color: Colors.white, size: 44),
          const SizedBox(height: 10),
          Text('Hạng ${tier['name']}', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('Cảm ơn bạn đã đồng hành cùng chúng tôi', style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 12.5)),
        ],
      ),
    );
  }

  Widget _buildStatsCard(Map<String, dynamic> stats) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16)]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Số liệu của bạn', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.grey.shade800)),
          const SizedBox(height: 14),
          Row(
            children: [
              _statTile(Icons.task_alt, '${stats['completedJobsCount']}', 'Đơn hoàn thành'),
              _statTile(Icons.star, (stats['avgRating'] as num).toStringAsFixed(2), 'Rating TB'),
              _statTile(Icons.verified_user, '${(stats['avgSopScore'] as num).toStringAsFixed(0)}/100', 'SOP Score'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statTile(IconData icon, String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: _kPrimary, size: 22),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FitText(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade500), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildBenefitsCard(Map<String, dynamic> tier, Color color) {
    final discount = ((tier['commissionDiscount'] as num) * 100).toStringAsFixed(0);
    final priority = tier['priorityBonusSeconds'] as num;
    final insurance = tier['insuranceEligible'] == true;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16)]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Đặc quyền hiện có', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.grey.shade800)),
          const SizedBox(height: 12),
          if (double.parse(discount) > 0) _benefitRow(Icons.percent, 'Giảm $discount% hoa hồng nền tảng', color),
          if (priority > 0) _benefitRow(Icons.bolt, 'Ưu tiên nhận đơn trước $priority giây', color),
          if (insurance) _benefitRow(Icons.health_and_safety_outlined, 'Đủ điều kiện bảo hiểm tai nạn lao động', color),
          if (double.parse(discount) == 0 && priority == 0 && !insurance)
            Text('Hoàn thành thêm đơn, giữ rating cao và tuân thủ SOP để mở khoá đặc quyền!', style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500)),
        ],
      ),
    );
  }

  Widget _benefitRow(IconData icon, String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }

  Widget _buildNextTierCard(Map<String, dynamic> nextTier, Map<String, dynamic> gap) {
    final nextColor = _tierColors[nextTier['name']] ?? Colors.grey;
    final items = <String>[];
    if ((gap['jobs'] as num) > 0) items.add('Hoàn thành thêm ${gap['jobs']} đơn');
    if ((gap['rating'] as num) > 0) items.add('Tăng rating trung bình thêm ${gap['rating']}');
    if ((gap['sopScore'] as num) > 0) items.add('Tăng điểm SOP trung bình thêm ${gap['sopScore']}');
    if ((gap['severeViolationsOver'] as num) > 0) items.add('Giảm ${gap['severeViolationsOver']} vi phạm SOP nghiêm trọng gần đây');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: nextColor.withOpacity(0.08), borderRadius: BorderRadius.circular(18), border: Border.all(color: nextColor.withOpacity(0.3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.trending_up, color: nextColor, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text('Còn thiếu gì để lên hạng ${nextTier['name']}?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: nextColor))),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Text('Bạn đã đủ điều kiện! Hạng sẽ tự động cập nhật sau đơn hoàn thành tiếp theo.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))
          else
            ...items.map((t) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Icon(Icons.circle, size: 6, color: nextColor),
                      const SizedBox(width: 8),
                      Expanded(child: Text(t, style: const TextStyle(fontSize: 12.5))),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}
