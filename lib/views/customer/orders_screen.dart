import 'dart:math';
import '../../models/job_status.dart';
import 'package:appthuetho/models/job_model.dart';
import 'package:appthuetho/views/order_tracking_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Đơn hàng của tôi', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF00AEEF),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: user == null
          ? const Center(child: Text('Vui lòng đăng nhập'))
          : StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('jobs')
            .where('customerId', isEqualTo: user.uid)
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Lỗi: ${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            );
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return _buildEmptyState();
          }

          final jobs = snapshot.data!.docs.map((doc) {
            return Job.fromJson(
              doc.data() as Map<String, dynamic>,
              doc.id,
            );
          }).toList();

          // Chuyển Map để lấy thêm các field không có trong Job model (ví dụ paymentStatus)
          final rawDocs = snapshot.data!.docs;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const SizedBox(height: 16),
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: jobs.length,
                  itemBuilder: (context, index) {
                    final job = jobs[index];
                    // Luồng escrow: đơn CLOSED nghĩa là tiền đã được quyết toán (backend không ghi paymentStatus nữa).
                    final rawData = rawDocs[index].data() as Map<String, dynamic>;
                    final paymentStatus = rawData['paymentStatus'] == 'paid' || JobStatus.isClosed(rawData['status'])
                        ? 'paid'
                        : 'unpaid';

                    return _buildOrderCard(context, job, paymentStatus);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            'Bạn chưa có đơn hàng nào',
            style: TextStyle(fontSize: 18, color: Colors.grey[600], fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(BuildContext context, Job job, String paymentStatus) {
    final normalized = JobStatus.normalize(job.status);
    final String statusText = JobStatus.label(normalized);
    final Color statusColor;
    switch (normalized) {
      case JobStatus.pending:
      case JobStatus.quotedWaitingApproval:
        statusColor = Colors.orange;
        break;
      case JobStatus.inProgress:
        statusColor = Colors.purple;
        break;
      case JobStatus.completedPendingConfirm:
      case JobStatus.closed:
        statusColor = Colors.green;
        break;
      case JobStatus.cancelled:
        statusColor = Colors.red;
        break;
      case JobStatus.disputed:
        statusColor = const Color(0xFFD35400);
        break;
      default:
        statusColor = Colors.blue;
    }

    // Phase 3: không còn nút "thanh toán sau khi hoàn thành" — khách chọn ví (escrow) hoặc tiền mặt
    // ngay khi đặt đơn/duyệt báo giá; nghiệm thu bằng mã ở màn Theo dõi đơn.

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      margin: const EdgeInsets.only(bottom: 16),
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
                    'Đơn #${job.id.substring(0, min(8, job.id.length)).toUpperCase()}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              job.serviceType,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            // ── Luồng "Chẩn đoán 3 lớp": nhắc khách vào duyệt báo giá ──
            if (job.flowType == 'diagnostic' && job.estimateStatus == 'pending_customer')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.orange.shade200)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.receipt_long_rounded, size: 14, color: Colors.orange.shade800),
                      const SizedBox(width: 6),
                      Flexible(child: Text('Thợ đã gửi báo giá — cần bạn duyệt', style: TextStyle(fontSize: 11.5, color: Colors.orange.shade800, fontWeight: FontWeight.w600))),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.location_on, size: 16, color: Colors.grey[600]),
                const SizedBox(width: 4),
                Expanded(child: Text(job.customerAddress, style: TextStyle(color: Colors.grey[700]), maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Tổng tiền', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                const SizedBox(width: 12),
                Flexible(
                 child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FitText(
                      '${(job.estimatedPrice ?? 0).toStringAsFixed(0)}đ',
                      alignment: Alignment.centerRight,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF00AEEF)),
                    ),
                    // Hiển thị nhãn Đã thanh toán nếu đã trả tiền
                    if (paymentStatus == 'paid')
                      const Text('✓ Đã thanh toán', style: TextStyle(color: Colors.green, fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                 ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      side: BorderSide(color: Colors.grey.shade300),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => OrderTrackingScreen(
                            jobId: job.id,
                            isProvider: false,
                          ),
                        ),
                      );
                    },
                    child: const Text('Xem Tiến Độ', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}