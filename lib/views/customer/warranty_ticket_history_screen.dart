// lib/views/customer/warranty_ticket_history_screen.dart
// ============================================================
// TRỤ CỘT 1.2 — Lịch sử ticket bảo hành của khách hàng.
// Gọi GET /api/warranty/tickets/mine — mỗi ticket hiển thị theo dạng
// timeline 5 bước (reported → triaged → assigned → in_progress →
// resolved/escalated) để khách luôn biết yêu cầu của mình đang ở đâu,
// đúng tinh thần "khách tương tác 100% với App, không cần tự hỏi thợ".
// ============================================================
import 'package:flutter/material.dart';

import '../../services/warranty_service.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class WarrantyTicketHistoryScreen extends StatefulWidget {
  const WarrantyTicketHistoryScreen({super.key});

  @override
  State<WarrantyTicketHistoryScreen> createState() => _WarrantyTicketHistoryScreenState();
}

class _WarrantyTicketHistoryScreenState extends State<WarrantyTicketHistoryScreen> {
  final WarrantyService _warrantyService = WarrantyService();
  List<Map<String, dynamic>> _tickets = [];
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
      final tickets = await _warrantyService.getMyTickets();
      if (!mounted) return;
      setState(() => _tickets = tickets);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Không tải được lịch sử bảo hành: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text('Lịch sử yêu cầu bảo hành', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 16)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _kPrimary))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center)))
              : _tickets.isEmpty
                  ? _buildEmptyState()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _tickets.length,
                        itemBuilder: (context, i) => _TicketCard(ticket: _tickets[i]),
                      ),
                    ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 100, horizontal: 32),
          child: Column(
            children: [
              Icon(Icons.shield_outlined, size: 56, color: Colors.grey.shade300),
              const SizedBox(height: 16),
              Text(
                'Bạn chưa gửi yêu cầu bảo hành nào.\nNếu đơn hàng đã hoàn thành gặp lại sự cố, hãy vào "Lịch sử đơn hàng" để gửi yêu cầu.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade500, height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TicketCard extends StatelessWidget {
  final Map<String, dynamic> ticket;
  const _TicketCard({required this.ticket});

  @override
  Widget build(BuildContext context) {
    final status = ticket['status'] as String? ?? 'reported';
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(ticket['serviceType'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: Color(0xFF1F2937))),
              ),
              _StatusBadge(status: status),
            ],
          ),
          const SizedBox(height: 8),
          Text(ticket['description'] ?? '', style: TextStyle(color: Colors.grey.shade700, fontSize: 13, height: 1.4)),
          const SizedBox(height: 16),
          _TicketTimeline(status: status),
          if (status == 'resolved' && (ticket['resolutionNote'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(10)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle_outline, size: 15, color: Colors.green.shade700),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Ghi chú xử lý: ${ticket['resolutionNote']}', style: TextStyle(color: Colors.green.shade800, fontSize: 12, height: 1.4)),
                  ),
                ],
              ),
            ),
          ],
          if (status == 'escalated') ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(10)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.support_agent, size: 15, color: Colors.orange.shade700),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Yêu cầu này đang được đội ngũ CSKH ưu tiên hỗ trợ trực tiếp kèm bồi thường thiện chí do xử lý chậm hơn cam kết.',
                      style: TextStyle(color: Colors.orange.shade800, fontSize: 12, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (status == 'assigned' || status == 'in_progress') ...[
            const SizedBox(height: 10),
            _SlaCountdown(slaDeadline: ticket['slaDeadline']),
          ],
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final map = {
      'reported': ('Đã ghi nhận', Colors.grey),
      'triaged': ('Đang phân loại', Colors.grey),
      'assigned': ('Đang tìm thợ nhận', Colors.blue),
      'in_progress': ('Thợ đang xử lý', Colors.orange),
      'resolved': ('Đã xử lý xong', Colors.green),
      'escalated': ('CSKH đang hỗ trợ', Colors.red),
    };
    final entry = map[status] ?? (status, Colors.grey);
    final label = entry.$1;
    final color = entry.$2;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }
}

/// Timeline ngang 5 bước — chấm nào đã qua thì tô đầy màu brand, bước
/// hiện tại nhấp nháy nhẹ bằng viền đậm, các bước sau còn xám.
class _TicketTimeline extends StatelessWidget {
  final String status;
  const _TicketTimeline({required this.status});

  static const _steps = ['reported', 'triaged', 'assigned', 'in_progress', 'resolved'];
  static const _labels = ['Đã báo lỗi', 'Phân loại', 'Đã phân bổ', 'Đang xử lý', 'Hoàn tất'];

  @override
  Widget build(BuildContext context) {
    // 'escalated' hiển thị như đã đi hết các bước nhưng dừng ở mức cảnh báo
    final isEscalated = status == 'escalated';
    final currentIndex = isEscalated ? _steps.length - 1 : _steps.indexOf(status).clamp(0, _steps.length - 1);

    return Row(
      children: List.generate(_steps.length, (i) {
        final isDone = i < currentIndex || (i == currentIndex && status == 'resolved');
        final isCurrent = i == currentIndex && status != 'resolved';
        final color = isEscalated && i == currentIndex ? Colors.red : (isDone ? Colors.green : (isCurrent ? _kPrimary : Colors.grey.shade300));

        return Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  if (i > 0)
                    Expanded(
                      child: Container(height: 2, color: i <= currentIndex ? color.withOpacity(0.5) : Colors.grey.shade200),
                    ),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                      border: isCurrent ? Border.all(color: color, width: 2) : null,
                    ),
                  ),
                  if (i < _steps.length - 1)
                    Expanded(
                      child: Container(height: 2, color: i < currentIndex ? color.withOpacity(0.5) : Colors.grey.shade200),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _labels[i],
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 9.5, color: isCurrent || isDone ? Colors.grey.shade800 : Colors.grey.shade400, fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _SlaCountdown extends StatelessWidget {
  final dynamic slaDeadline;
  const _SlaCountdown({required this.slaDeadline});

  @override
  Widget build(BuildContext context) {
    DateTime? deadline;
    if (slaDeadline is String) deadline = DateTime.tryParse(slaDeadline);
    if (deadline == null) return const SizedBox.shrink();

    final remaining = deadline.difference(DateTime.now());
    if (remaining.isNegative) {
      return Row(
        children: [
          Icon(Icons.info_outline, size: 14, color: Colors.orange.shade700),
          const SizedBox(width: 4),
          Expanded(child: Text('Đã quá cam kết xử lý, hệ thống đang tự động ưu tiên hỗ trợ bạn', style: TextStyle(color: Colors.orange.shade700, fontSize: 11.5))),
        ],
      );
    }
    return Row(
      children: [
        Icon(Icons.timer_outlined, size: 14, color: Colors.grey.shade500),
        const SizedBox(width: 4),
        Expanded(child: Text('Cam kết xử lý trong ${remaining.inHours}h${remaining.inMinutes % 60}p nữa', style: TextStyle(color: Colors.grey.shade600, fontSize: 11.5))),
      ],
    );
  }
}
