import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import '../../models/job_status.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/warranty_service.dart';
import '../order_tracking_screen.dart';
import 'warranty_ticket_history_screen.dart';

class CustomerOrderHistoryScreen extends StatelessWidget {
  const CustomerOrderHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(title: const Text('Lịch sử đơn hàng')),
      body: userId == null
          ? const Center(child: Text('Vui lòng đăng nhập'))
          : StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('jobs')
            .where('customerId', isEqualTo: userId)
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text('Chưa có đơn hàng nào'));
          }

          final jobs = snapshot.data!.docs;

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: jobs.length,
            itemBuilder: (context, index) {
              final data = jobs[index].data() as Map<String, dynamic>;
              final status = data['status'] ?? '';
              final isCompleted = JobStatus.isClosed(status);

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'Đơn #${jobs[index].id.substring(0, 8)}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildStatusChip(status),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        data['serviceType'] ?? 'Dịch vụ',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text('Địa chỉ: ${data['customerAddress'] ?? ''}'),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => OrderTrackingScreen(
                                      jobId: jobs[index].id,
                                      isProvider: false,
                                    ),
                                  ),
                                );
                              },
                              child: const FitText('Xem tiến độ'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (isCompleted)
                            Expanded(
                              child: _buildWarrantyButton(context, jobs[index].id, data),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildStatusChip(String status) {
    String text;
    Color color;
    text = JobStatus.label(status);
    switch (JobStatus.normalize(status)) {
      case JobStatus.closed:
      case JobStatus.completedPendingConfirm:
        color = Colors.green;
        break;
      case JobStatus.inProgress:
        color = Colors.orange;
        break;
      case JobStatus.cancelled:
        color = Colors.red;
        break;
      case JobStatus.disputed:
        color = const Color(0xFFD35400);
        break;
      case JobStatus.pending:
        color = Colors.grey;
        break;
      default:
        color = Colors.blue;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w500)),
    );
  }

  // ── Trạng thái nút bảo hành: chỉ bật khi thợ đã đặt bảo hành VÀ
  //    còn trong hạn. Hết hạn (do server chuyển 'expired', hoặc do
  //    warrantyEndAt đã trôi qua) thì tự tắt nút.
  Widget _buildWarrantyButton(BuildContext context, String jobId, Map<String, dynamic> jobData) {
    final warrantyStatus = jobData['warrantyStatus'] ?? 'none';
    final warrantyEndAt = jobData['warrantyEndAt'];
    DateTime? endDate;
    if (warrantyEndAt is Timestamp) endDate = warrantyEndAt.toDate();

    final bool expiredByTime = endDate != null && endDate.isBefore(DateTime.now());
    final bool isExpired = warrantyStatus == 'expired' || expiredByTime;
    final bool isDisputed = warrantyStatus == 'disputed';
    final bool isActive = warrantyStatus == 'active' && !expiredByTime;

    if (warrantyStatus == 'none') {
      return const OutlinedButton(
        onPressed: null,
        child: FitText('Chờ thợ đặt bảo hành', style: TextStyle(fontSize: 12)),
      );
    }

    if (isExpired) {
      return const OutlinedButton(
        onPressed: null, // nút TẮT khi đã hết hạn bảo hành
        child: FitText('Hết hạn bảo hành'),
      );
    }

    if (isDisputed) {
      return ElevatedButton(
        style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
        onPressed: () => _showWarrantyDialog(context, jobId, jobData),
        child: const FitText('Đang xử lý khiếu nại', style: TextStyle(color: Colors.white, fontSize: 12)),
      );
    }

    final daysLeft = isActive && endDate != null
        ? endDate.difference(DateTime.now()).inDays + 1
        : null;

    return ElevatedButton(
      style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
      onPressed: () => _showWarrantyDialog(context, jobId, jobData),
      child: FitText(
        daysLeft != null ? 'Bảo hành (còn $daysLeft ngày)' : 'Bảo hành',
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );
  }

  void _showWarrantyDialog(BuildContext context, String jobId, Map<String, dynamic> jobData) {
    final TextEditingController descController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('Yêu cầu bảo hành'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Đơn: ${jobData['serviceType'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextField(
              controller: descController,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Mô tả vấn đề cần bảo hành (hỏng lại, lỗi cũ...)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            onPressed: () async {
              final userId = FirebaseAuth.instance.currentUser?.uid;
              if (userId == null || descController.text.trim().isEmpty) return;

              // TRỤ CỘT 1.2 (Bảo hành Tập trung): tạo ticket qua backend
              // thay vì ghi thẳng Firestore — backend tự động TRIAGE +
              // PHÂN BỔ thợ backup gần nhất (không nhất thiết thợ cũ) +
              // gắn SLA 24h, đúng nguyên tắc "khách tương tác 100% với
              // App/CSKH, không tự xử lý với thợ cũ".
              final result = await WarrantyService().createTicket(
                jobId: jobId,
                description: descController.text.trim(),
              );

              if (!context.mounted) return;

              if (result['success'] != true) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(result['message'] ?? 'Không thể gửi yêu cầu bảo hành'), backgroundColor: Colors.red),
                );
                return;
              }

              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('✅ Đã gửi yêu cầu bảo hành! Hệ thống đang tự động phân bổ thợ xử lý trong 24h.'),
                  backgroundColor: Colors.green,
                  action: SnackBarAction(
                    label: 'Xem tiến độ',
                    textColor: Colors.white,
                    onPressed: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const WarrantyTicketHistoryScreen()));
                    },
                  ),
                  duration: const Duration(seconds: 6),
                ),
              );
            },
            child: const Text('Gửi yêu cầu'),
          ),
        ],
      ),
    );
  }
}