// lib/views/customer/subscription_plans_screen.dart
// ============================================================
// TRỤ CỘT 3.1 — Mô hình Đăng ký Định kỳ cho Hộ gia đình (B2C Subscription)
// Hiển thị gói đang active (nếu có) + bảng 3 gói để đăng ký/gia hạn/
// nâng cấp. Thanh toán qua ví nội bộ (nhất quán với toàn hệ thống).
// ============================================================
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';

import '../../services/subscription_service.dart';
import '../../utils/formatters.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class SubscriptionPlansScreen extends StatefulWidget {
  const SubscriptionPlansScreen({super.key});

  @override
  State<SubscriptionPlansScreen> createState() => _SubscriptionPlansScreenState();
}

class _SubscriptionPlansScreenState extends State<SubscriptionPlansScreen> {
  final SubscriptionService _service = SubscriptionService();

  List<Map<String, dynamic>> _plans = [];
  Map<String, dynamic>? _mySubscription;
  bool _isLoading = true;
  String? _error;
  bool _isPurchasing = false;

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
      final results = await Future.wait([_service.getPlans(), _service.getMySubscription()]);
      if (!mounted) return;
      setState(() {
        _plans = results[0] as List<Map<String, dynamic>>;
        _mySubscription = results[1] as Map<String, dynamic>?;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Không tải được danh sách gói: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _purchase(Map<String, dynamic> plan) async {
    final isCurrentPlan = _mySubscription != null && _mySubscription!['planId'] == plan['_id'];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(isCurrentPlan ? 'Gia hạn ${plan['name']}?' : 'Đăng ký ${plan['name']}?'),
        content: Text(
          isCurrentPlan
              ? 'Gói sẽ được gia hạn thêm 1 năm, cộng dồn vào thời hạn hiện tại.\n\nSố tiền trừ từ ví: ${formatVnd(plan['pricePerYear'])}'
              : (_mySubscription != null
                  ? 'Bạn đang có gói "${_mySubscription!['planName']}" active. Đăng ký gói này sẽ THAY THẾ gói hiện tại (không hoàn lại phí gói cũ).\n\nSố tiền trừ từ ví: ${formatVnd(plan['pricePerYear'])}'
                  : 'Số tiền sẽ trừ từ ví: ${formatVnd(plan['pricePerYear'])}/năm'),
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _kPrimary),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xác nhận', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isPurchasing = true);
    final result = await _service.purchase(plan['_id'] as String);
    if (!mounted) return;
    setState(() => _isPurchasing = false);

    if (result['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['message'] ?? 'Đăng ký thất bại'), backgroundColor: Colors.red),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result['renewed'] == true ? '✅ Đã gia hạn gói thành công!' : '✅ Đã đăng ký gói thành công!'),
        backgroundColor: Colors.green,
      ),
    );
    _load();
  }

  Future<void> _cancelSubscription() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Hủy gói thuê bao?'),
        content: const Text('Bạn sẽ mất toàn bộ quyền lợi ngay lập tức. Phí đã đóng KHÔNG được hoàn lại.', style: TextStyle(height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Suy nghĩ thêm')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hủy gói', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final result = await _service.cancel();
    if (!mounted) return;
    if (result['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'] ?? 'Không thể hủy gói')));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã hủy gói thuê bao')));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text('Gói thuê bao bảo trì', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 17)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _kPrimary))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_mySubscription != null && _mySubscription!.isNotEmpty) _buildCurrentSubscriptionCard(),
                      const SizedBox(height: 8),
                      Text(
                        _mySubscription != null && _mySubscription!.isNotEmpty ? 'Nâng cấp / đổi gói khác' : 'Chọn gói phù hợp với gia đình bạn',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1F2937)),
                      ),
                      const SizedBox(height: 12),
                      ..._plans.map(_buildPlanCard),
                    ],
                  ),
                ),
    );
  }

  Widget _buildCurrentSubscriptionCard() {
    final sub = _mySubscription!;
    DateTime? endDate;
    if (sub['endDate'] is String) endDate = DateTime.tryParse(sub['endDate']);
    final daysLeft = endDate?.difference(DateTime.now()).inDays;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [_kPrimary, Color(0xFF0077B6)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified, color: Colors.white, size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text('Đang dùng: ${sub['planName']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16))),
            ],
          ),
          const SizedBox(height: 8),
          if (daysLeft != null)
            Text('Còn $daysLeft ngày (hết hạn ${_formatDate(endDate!)})', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
          const SizedBox(height: 4),
          Text('Đã dùng ${sub['usedMaintenanceVisits'] ?? 0} lượt bảo trì miễn phí', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _cancelSubscription,
              style: TextButton.styleFrom(backgroundColor: Colors.white.withOpacity(0.15)),
              child: const Text('Hủy gói', style: TextStyle(color: Colors.white, fontSize: 12.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanCard(Map<String, dynamic> plan) {
    final isCurrentPlan = _mySubscription != null && _mySubscription!['planId'] == plan['_id'];
    final isPremium = plan['code'] == 'premium';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isPremium ? _kPrimary : Colors.grey.shade200, width: isPremium ? 1.6 : 1),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(plan['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF1F2937)))),
              if (isPremium)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: _kPrimary.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                  child: Text('PHỔ BIẾN', style: TextStyle(color: _kPrimary, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(child: FitText(formatVnd(plan['pricePerYear']), alignment: Alignment.centerLeft, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22, color: _kPrimary))),
              const SizedBox(width: 4),
              Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('/năm', style: TextStyle(color: Colors.grey.shade500, fontSize: 12.5))),
            ],
          ),
          const SizedBox(height: 12),
          Text(plan['description'] ?? '', style: TextStyle(color: Colors.grey.shade700, fontSize: 12.5, height: 1.5)),
          const SizedBox(height: 12),
          _benefitRow(Icons.build_circle_outlined, '${_visitsLabel(plan['freeMaintenanceVisitsPerYear'])} lượt bảo trì miễn phí/năm'),
          _benefitRow(Icons.bolt_outlined, 'Ưu tiên điều thợ khẩn cấp trong ${plan['emergencySlaHours']}h'),
          if (plan['freeInspection'] == true) _benefitRow(Icons.search_off_outlined, 'Miễn phí kiểm tra tận nơi'),
          if ((plan['materialDiscountPercent'] ?? 0) > 0) _benefitRow(Icons.discount_outlined, 'Giảm ${plan['materialDiscountPercent']}% giá vật tư'),
          _benefitRow(Icons.home_repair_service_outlined, 'Quản lý tối đa ${_visitsLabel(plan['maxAssets'])} thiết bị trong Tủ đồ'),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: _isPurchasing ? null : () => _purchase(plan),
              style: ElevatedButton.styleFrom(
                backgroundColor: isCurrentPlan ? Colors.grey.shade200 : _kPrimary,
                foregroundColor: isCurrentPlan ? Colors.grey.shade700 : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                elevation: isCurrentPlan ? 0 : 2,
              ),
              child: FitText(
                isCurrentPlan ? 'GIA HẠN THÊM 1 NĂM' : 'ĐĂNG KÝ NGAY',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _benefitRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.green.shade600),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, color: Color(0xFF374151)))),
        ],
      ),
    );
  }

  String _visitsLabel(dynamic n) {
    final val = (n is num) ? n.toInt() : 0;
    return val >= 999 ? 'Không giới hạn' : '$val';
  }

  String _formatDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
