// lib/views/customer/member_ship_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';

class MembershipScreen extends StatefulWidget {
  const MembershipScreen({super.key});

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  int _points = 0;
  int _completedOrders = 0;
  bool _loading = true;

  static const _levels = [
    {'name': 'Đồng',       'icon': Icons.emoji_events,       'color': Color(0xFFCD7F32), 'min': 0,    'max': 199},
    {'name': 'Bạc',        'icon': Icons.workspace_premium,  'color': Color(0xFF9E9E9E), 'min': 200,  'max': 499},
    {'name': 'Vàng',       'icon': Icons.star,                'color': Color(0xFFFFC107), 'min': 500,  'max': 999},
    {'name': 'Kim Cương',  'icon': Icons.diamond,             'color': Color(0xFF00D4FF), 'min': 1000, 'max': 9999999},
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) { setState(() => _loading = false); return; }

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (doc.exists && mounted) {
        final d = doc.data()!;
        setState(() {
          _points = (d['points'] ?? 0) as int;
          _completedOrders = (d['completedOrders'] ?? 0) as int;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> get _currentLevel {
    for (final l in _levels.reversed) {
      if (_points >= (l['min'] as int)) return l;
    }
    return _levels.first;
  }

  Map<String, dynamic>? get _nextLevel {
    final idx = _levels.indexWhere((l) => l['name'] == _currentLevel['name']);
    if (idx < _levels.length - 1) return _levels[idx + 1];
    return null;
  }

  double get _progress {
    final next = _nextLevel;
    if (next == null) return 1.0;
    final min = _currentLevel['min'] as int;
    final max = next['min'] as int;
    return (_points - min) / (max - min);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final level = _currentLevel;
    final next = _nextLevel;
    final levelColor = level['color'] as Color;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FA),
      appBar: AppBar(
        title: const Text('Thành viên'),
        backgroundColor: const Color(0xFF00AEEF),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Thẻ hạng hiện tại ──────────────────────────
            _buildLevelCard(level, next, levelColor),
            const SizedBox(height: 20),

            // ── Thống kê ───────────────────────────────────
            Row(children: [
              _buildStatCard('Điểm tích lũy', '$_points', Icons.star_rounded, Colors.amber),
              const SizedBox(width: 12),
              _buildStatCard('Đơn hoàn thành', '$_completedOrders', Icons.task_alt_rounded, Colors.green),
            ]),
            const SizedBox(height: 24),

            // ── Quyền lợi ──────────────────────────────────
            _sectionTitle('Quyền lợi của bạn'),
            const SizedBox(height: 12),
            ..._buildBenefits(level['name'] as String),
            const SizedBox(height: 24),

            // ── Cách tích điểm ─────────────────────────────
            _sectionTitle('Cách tích điểm'),
            const SizedBox(height: 12),
            _buildPointRule('Hoàn thành 1 đơn', '+10 điểm', Icons.handyman_rounded),
            _buildPointRule('Đánh giá sau dịch vụ', '+5 điểm', Icons.star_rounded),
            _buildPointRule('Giới thiệu bạn bè', '+50 điểm', Icons.share_rounded),
            _buildPointRule('Đặt lịch trước 24h', '+15 điểm', Icons.calendar_today_rounded),
            const SizedBox(height: 24),

            // ── Bảng hạng ──────────────────────────────────
            _sectionTitle('Bảng hạng thành viên'),
            const SizedBox(height: 12),
            ..._levels.map((l) => _buildLevelRow(l, l['name'] == level['name'])),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildLevelCard(Map<String, dynamic> level, Map<String, dynamic>? next, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color, color.withOpacity(0.6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: color.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                child: Icon(level['icon'] as IconData, color: Colors.white, size: 36),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FitText('Hạng ${level['name']}', alignment: Alignment.centerLeft, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text('$_points điểm tích lũy', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          if (next != null) ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text('Còn ${(next['min'] as int) - _points} điểm lên hạng ${next['name']}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ),
                const SizedBox(width: 8),
                Text('${(_progress * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: _progress.clamp(0.0, 1.0),
                backgroundColor: Colors.white30,
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                minHeight: 8,
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            const Row(
              children: [
                Icon(Icons.verified, color: Colors.white70, size: 16),
                SizedBox(width: 6),
                Expanded(child: Text('Bạn đã đạt hạng cao nhất!', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 10),
            FitText(value, alignment: Alignment.centerLeft, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: color)),
            const SizedBox(height: 4),
            FitText(label, alignment: Alignment.centerLeft, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildBenefits(String level) {
    final Map<String, List<String>> benefits = {
      'Đồng':       ['Giảm 5% phí dịch vụ', 'Hỗ trợ khách hàng ưu tiên'],
      'Bạc':        ['Giảm 8% phí dịch vụ', 'Miễn phí di chuyển trong 2km', 'Ưu tiên ghép thợ 4 sao'],
      'Vàng':       ['Giảm 10% phí dịch vụ', 'Miễn phí di chuyển trong 3km', 'Ưu tiên thợ 5 sao', 'Voucher sinh nhật đặc biệt'],
      'Kim Cương':  ['Giảm 15% phí dịch vụ', 'Miễn phí di chuyển không giới hạn', 'Thợ VIP chuyên dụng 5 sao', 'Voucher sinh nhật + ngày lễ', 'Đường dây hỗ trợ riêng 24/7'],
    };
    return (benefits[level] ?? []).map((b) => _buildBenefitItem(b)).toList();
  }

  Widget _buildBenefitItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(color: Color(0xFFE0F7FF), shape: BoxShape.circle),
            child: const Icon(Icons.check, color: Color(0xFF00AEEF), size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }

  Widget _buildPointRule(String label, String pts, IconData icon) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8)],
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF00AEEF), size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFFE0F7FF), borderRadius: BorderRadius.circular(20)),
            child: Text(pts, style: const TextStyle(color: Color(0xFF00AEEF), fontWeight: FontWeight.bold, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildLevelRow(Map<String, dynamic> level, bool isCurrentLevel) {
    final color = level['color'] as Color;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isCurrentLevel ? color.withOpacity(0.1) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: isCurrentLevel ? Border.all(color: color, width: 1.5) : null,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6)],
      ),
      child: Row(
        children: [
          Icon(level['icon'] as IconData, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Hạng ${level['name']}',
                    style: TextStyle(fontWeight: FontWeight.bold, color: isCurrentLevel ? color : Colors.black87)),
                Text('Từ ${level['min']} điểm', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),
          if (isCurrentLevel)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
              child: const Text('Hiện tại', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.black87));
  }
}
