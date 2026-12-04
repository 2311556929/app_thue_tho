// lib/views/provider/warranty/warranty_tickets_screen.dart
// ============================================================
// TRỤ CỘT 1.2 — Danh sách ticket bảo hành phía Thợ:
//   Tab 1 "Đang mời": ticket hệ thống tự động phân bổ, ai bấm nhận
//   trước sẽ được xử lý (backend chống nhận trùng bằng transaction).
//   Tab 2 "Đang xử lý": ticket thợ này đã nhận, có thể báo hoàn thành.
// ============================================================
import 'package:flutter/material.dart';

import '../../../services/warranty_service.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class WarrantyTicketsScreen extends StatefulWidget {
  const WarrantyTicketsScreen({super.key});

  @override
  State<WarrantyTicketsScreen> createState() => _WarrantyTicketsScreenState();
}

class _WarrantyTicketsScreenState extends State<WarrantyTicketsScreen> with SingleTickerProviderStateMixin {
  final WarrantyService _warrantyService = WarrantyService();
  late TabController _tabController;

  List<Map<String, dynamic>> _available = [];
  List<Map<String, dynamic>> _assigned = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _warrantyService.getAvailableTickets(),
        _warrantyService.getAssignedTickets(),
      ]);
      if (!mounted) return;
      setState(() {
        _available = results[0];
        _assigned = results[1];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Không tải được danh sách: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _accept(String ticketId) async {
    final result = await _warrantyService.acceptTicket(ticketId);
    if (!mounted) return;
    if (result['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'] ?? 'Không thể nhận ticket này')));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('✅ Đã nhận xử lý — vui lòng liên hệ khách sớm nhất có thể'), backgroundColor: Colors.green),
    );
    _loadData();
  }

  Future<void> _resolve(String ticketId) async {
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Xác nhận đã xử lý xong'),
        content: TextField(
          controller: noteController,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Ghi chú cách xử lý (không bắt buộc)', border: OutlineInputBorder()),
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

    final result = await _warrantyService.resolveTicket(ticketId, note: noteController.text.trim());
    if (!mounted) return;
    if (result['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'] ?? 'Không thể cập nhật')));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('✅ Đã báo hoàn thành cho khách'), backgroundColor: Colors.green),
    );
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text('Đơn bảo hành', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 17)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(text: 'Đang mời (${_available.length})'),
            Tab(text: 'Đang xử lý (${_assigned.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _kPrimary))
          : _error != null
              ? Center(child: Text(_error!, style: const TextStyle(color: Colors.red)))
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildAvailableList(),
                      _buildAssignedList(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildAvailableList() {
    if (_available.isEmpty) {
      return ListView(children: const [_EmptyState(text: 'Hiện chưa có ticket bảo hành nào mời bạn xử lý.')]);
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _available.length,
      itemBuilder: (context, i) => _ticketCard(_available[i], showAccept: true),
    );
  }

  Widget _buildAssignedList() {
    if (_assigned.isEmpty) {
      return ListView(children: const [_EmptyState(text: 'Bạn chưa nhận xử lý ticket bảo hành nào.')]);
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _assigned.length,
      itemBuilder: (context, i) => _ticketCard(_assigned[i], showResolve: _assigned[i]['status'] == 'in_progress'),
    );
  }

  Widget _ticketCard(Map<String, dynamic> ticket, {bool showAccept = false, bool showResolve = false}) {
    final status = ticket['status'] as String? ?? '';
    final slaDeadline = ticket['slaDeadline'];
    DateTime? deadline;
    if (slaDeadline is String) deadline = DateTime.tryParse(slaDeadline);
    final remaining = deadline?.difference(DateTime.now());

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 14)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(ticket['serviceType'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
              _statusChip(status),
            ],
          ),
          const SizedBox(height: 8),
          Text(ticket['description'] ?? '', style: TextStyle(color: Colors.grey.shade700, fontSize: 13, height: 1.4)),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.location_on_outlined, size: 14, color: Colors.grey.shade500),
              const SizedBox(width: 4),
              Expanded(child: Text(ticket['customerAddress'] ?? '', style: TextStyle(color: Colors.grey.shade600, fontSize: 12))),
            ],
          ),
          if (remaining != null && !remaining.isNegative && status != 'resolved') ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.timer_outlined, size: 14, color: Colors.orange.shade700),
                const SizedBox(width: 4),
                Expanded(child: Text('Còn ${remaining.inHours}h${remaining.inMinutes % 60}p để xử lý (SLA 24h)', style: TextStyle(color: Colors.orange.shade700, fontSize: 12, fontWeight: FontWeight.w600))),
              ],
            ),
          ],
          if (showAccept || showResolve) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => showAccept ? _accept(ticket['id'] as String) : _resolve(ticket['id'] as String),
                style: ElevatedButton.styleFrom(backgroundColor: _kPrimary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
                child: Text(showAccept ? 'Nhận xử lý' : 'Báo hoàn thành', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusChip(String status) {
    final map = {
      'assigned': ('Đang mời', Colors.blue),
      'in_progress': ('Đang xử lý', Colors.orange),
      'resolved': ('Đã xong', Colors.green),
      'escalated': ('Đã báo CSKH', Colors.red),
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

class _EmptyState extends StatelessWidget {
  final String text;
  const _EmptyState({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 80, horizontal: 32),
      child: Column(
        children: [
          Icon(Icons.verified_outlined, size: 48, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade500)),
        ],
      ),
    );
  }
}
