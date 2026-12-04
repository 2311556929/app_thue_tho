// lib/views/customer/technicians/technician_profile_screen.dart
// Hồ sơ công khai của thợ: thống kê, dịch vụ, giới thiệu, đánh giá gần đây, quan hệ thợ cũ /
// thân thiết với khách đang xem và nút "Đặt lại thợ này".
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:appthuetho/models/technician_profile.dart';
import 'package:appthuetho/services/technician_directory_service.dart';
import 'package:appthuetho/views/customer/technicians/loyalty_policy_screen.dart';
import 'package:appthuetho/views/customer/technicians/tech_widgets.dart';
import 'package:appthuetho/widgets/fit_text.dart';

class TechnicianProfileScreen extends StatefulWidget {
  final String technicianId;
  /// Dữ liệu đã có (từ thẻ ở trang chủ) để hiện ngay trong lúc tải bản đầy đủ.
  final TechnicianProfile? initial;

  const TechnicianProfileScreen({super.key, required this.technicianId, this.initial});

  @override
  State<TechnicianProfileScreen> createState() => _TechnicianProfileScreenState();
}

class _TechnicianProfileScreenState extends State<TechnicianProfileScreen> {
  final _service = TechnicianDirectoryService();
  TechnicianProfile? _tech;
  LoyaltyPolicy _policy = const LoyaltyPolicy();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tech = widget.initial;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await _service.detail(widget.technicianId);
      if (!mounted) return;
      setState(() {
        _tech = r.profile;
        _policy = r.policy;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Không tải được hồ sơ thợ. Kiểm tra kết nối rồi thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tech = _tech;
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Hồ sơ thợ', style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: kTechPrimary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: tech == null
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : _ErrorRetry(message: _error ?? 'Không tìm thấy thợ', onRetry: _load),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  _header(tech),
                  const SizedBox(height: 12),
                  _stats(tech),
                  if (tech.relationship?.isPrevious == true || tech.relationship?.blockedReason != null) ...[
                    const SizedBox(height: 12),
                    _relationshipCard(tech),
                  ],
                  if (tech.serviceTypes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _section('Dịch vụ nhận làm', Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: tech.serviceTypes
                          .map((s) => Chip(
                                label: Text(s, style: const TextStyle(fontSize: 12)),
                                backgroundColor: kTechPrimary.withValues(alpha: 0.08),
                                side: BorderSide.none,
                                visualDensity: VisualDensity.compact,
                              ))
                          .toList(),
                    )),
                  ],
                  if (tech.bio.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _section('Giới thiệu', Text(tech.bio, style: TextStyle(color: Colors.grey.shade800, height: 1.45))),
                  ],
                  const SizedBox(height: 12),
                  _reviews(tech),
                  if (_error != null && !_loading) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                  ],
                ],
              ),
            ),
      bottomNavigationBar: tech != null && tech.relationship?.isPrevious == true
          ? SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: RebookButton(tech: tech, dense: false),
            )
          : null,
    );
  }

  Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(16)}) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 2))],
        ),
        child: child,
      );

  Widget _section(String title, Widget child) => _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: kTechText)),
            const SizedBox(height: 10),
            child,
          ],
        ),
      );

  Widget _header(TechnicianProfile tech) => _card(
        child: Row(
          children: [
            TechAvatar(tech: tech, radius: 36),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tech.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTechText)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      LoyaltyBadge(level: tech.level),
                      _pill(
                        tech.isOnline ? 'Đang trực tuyến' : 'Ngoại tuyến',
                        tech.isOnline ? const Color(0xFF16A34A) : Colors.grey.shade600,
                      ),
                      if (!tech.isActive) _pill('Tạm ngừng nhận việc', Colors.orange.shade800),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
      );

  Widget _stats(TechnicianProfile tech) {
    Widget cell(String value, String label, IconData icon, Color color) => Expanded(
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 4),
              FitText(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: kTechText)),
              const SizedBox(height: 2),
              FitText(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ],
          ),
        );
    return _card(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Row(
        children: [
          cell(tech.ratingCount == 0 ? '—' : tech.rating.toStringAsFixed(1), 'Đánh giá', Icons.star_rounded, const Color(0xFFFFC107)),
          cell('${tech.ratingCount}', 'Lượt đánh giá', Icons.reviews_outlined, kTechPrimary),
          cell('${tech.completedJobs}', 'Đơn hoàn thành', Icons.task_alt_rounded, const Color(0xFF16A34A)),
        ],
      ),
    );
  }

  Widget _relationshipCard(TechnicianProfile tech) {
    final rel = tech.relationship!;
    final loyal = rel.level == LoyaltyLevel.loyal;
    final blocked = rel.level == LoyaltyLevel.none;
    final color = blocked ? Colors.grey.shade700 : (loyal ? kLoyalColor : kRegularColor);
    final remaining = (_policy.loyalMinJobs - rel.completedJobs).clamp(0, 99);

    final lines = <String>[];
    if (blocked) {
      lines.add(rel.blockedReason == 'DISPUTE'
          ? 'Có tranh chấp trong các đơn gần đây với thợ này, nên chưa áp dụng ưu đãi thợ cũ.'
          : 'Bạn từng đánh giá thợ này từ 2★ trở xuống, nên hệ thống không ưu tiên ghép lại.');
    } else {
      lines.add('Đã làm ${rel.completedJobs} đơn cho bạn'
          '${rel.lastJobAt != null ? ', gần nhất ${DateFormat('dd/MM/yyyy').format(rel.lastJobAt!)}' : ''}.');
      lines.add('Đặt lại: đơn được gửi riêng cho thợ này trong ${_policy.preferredWindowLabel}.');
      if (loyal) {
        lines.add('Thân thiết: bảo hành tối thiểu ${_policy.loyalMinWarrantyDays} ngày cho đơn đặt lại.');
      } else if (remaining > 0) {
        lines.add('Thêm $remaining đơn (đánh giá TB từ ${_policy.loyalMinAvgRating.toStringAsFixed(0)}★) để thành thợ thân thiết.');
      }
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(blocked ? Icons.info_outline : (loyal ? Icons.favorite_rounded : Icons.history_rounded), color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  blocked ? 'Không áp dụng ưu đãi thợ cũ' : (loyal ? 'Thợ thân thiết của bạn' : 'Thợ cũ của bạn'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 14.5),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoyaltyPolicyScreen())),
                child: const Text('Chính sách', style: TextStyle(fontSize: 12.5)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ...lines.map((l) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6, right: 8),
                      child: Container(width: 5, height: 5, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                    ),
                    Expanded(child: Text(l, style: TextStyle(fontSize: 13, color: Colors.grey.shade800, height: 1.4))),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  Widget _reviews(TechnicianProfile tech) {
    if (_loading && tech.reviews.isEmpty) {
      return _section('Đánh giá gần đây', const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))));
    }
    if (tech.reviews.isEmpty) {
      return _section('Đánh giá gần đây', Text('Chưa có đánh giá nào.', style: TextStyle(color: Colors.grey.shade600)));
    }
    return _section(
      'Đánh giá gần đây',
      Column(
        children: [
          for (var i = 0; i < tech.reviews.length; i++) ...[
            if (i > 0) Divider(height: 20, color: Colors.grey.shade200),
            _reviewTile(tech.reviews[i]),
          ],
        ],
      ),
    );
  }

  Widget _reviewTile(TechReview r) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(r.customerName,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
              ),
              ...List.generate(
                5,
                (i) => Icon(i < r.rating ? Icons.star_rounded : Icons.star_border_rounded, size: 15, color: const Color(0xFFFFC107)),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            [if (r.serviceType.isNotEmpty) r.serviceType, if (r.at != null) DateFormat('dd/MM/yyyy').format(r.at!)].join(' · '),
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
          ),
          if (r.review.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(r.review, style: TextStyle(fontSize: 13, color: Colors.grey.shade800, height: 1.4)),
          ],
        ],
      );
}

class _ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorRetry({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Thử lại')),
          ],
        ),
      );
}
