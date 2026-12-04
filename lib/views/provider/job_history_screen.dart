import 'package:flutter/material.dart';
import '../../models/job_status.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../utils/formatters.dart';

class JobHistoryScreen extends StatefulWidget {
  const JobHistoryScreen({super.key});

  @override
  State<JobHistoryScreen> createState() => _JobHistoryScreenState();
}

class _JobHistoryScreenState extends State<JobHistoryScreen> {
  String _selectedFilter = 'all'; // all, completed, cancelled

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Lịch sử nhận đơn'),
        backgroundColor: const Color(0xFF00AEEF),
      ),
      body: Column(
        children: [
          // Filter tabs
          // ĐÃ SỬA: 3 FilterChip ('Tất cả', 'Hoàn thành', 'Đã hủy') đặt
          // trong Row thường không co giãn được, nên trên màn hình hẹp
          // hoặc cỡ chữ lớn sẽ bị "RenderFlex overflowed... on the right"
          // (sọc vàng đen). Bọc trong SingleChildScrollView để cuộn ngang
          // thay vì tràn ra ngoài.
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('Tất cả', 'all'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Hoàn thành', 'completed'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Đã hủy', 'cancelled'),
                ],
              ),
            ),
          ),

          // Jobs list
          Expanded(
            child: _buildJobsList(),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _selectedFilter == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() => _selectedFilter = value);
      },
      selectedColor: const Color(0xFF00AEEF),
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : Colors.black87,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }

  Widget _buildJobsList() {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return const Center(child: Text('Vui lòng đăng nhập'));
    }

    Query query = FirebaseFirestore.instance
        .collection('jobs')
        .where('technicianId', isEqualTo: userId)
        .orderBy('createdAt', descending: true);

    // Apply filter
    // Bộ lọc gồm cả giá trị chuẩn lẫn giá trị cũ (dữ liệu chưa chạy migrate:jobs)
    if (_selectedFilter == 'completed') {
      query = query.where('status', whereIn: JobStatus.closedValues);
    } else if (_selectedFilter == 'cancelled') {
      query = query.where('status', whereIn: const [JobStatus.cancelled, 'cancelled', 'no_technician_found']);
    }

    return StreamBuilder<QuerySnapshot>(
      stream: query.limit(50).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Không tải được lịch sử:\n${snapshot.error}',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[600]),
              ),
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return _buildEmptyState();
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: snapshot.data!.docs.length,
          itemBuilder: (context, index) {
            final job = snapshot.data!.docs[index];
            final jobData = job.data() as Map<String, dynamic>;
            return _buildJobCard(jobData);
          },
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history, size: 80, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            'Chưa có lịch sử',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Các đơn bạn nhận sẽ hiển thị ở đây',
            style: TextStyle(color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  Widget _buildJobCard(Map<String, dynamic> jobData) {
    final status = jobData['status'] ?? '';
    final serviceType = jobData['serviceType'] ?? 'Dịch vụ';
    final customerName = jobData['customerName'] ?? 'Khách hàng';
    // ĐÃ SỬA: label bên dưới ghi "Thu nhập:" nhưng lại hiển thị
    // estimatedPrice (giá GỐC đơn, trước khi trừ hoa hồng hệ thống) —
    // gây hiểu lầm thợ nhận được nhiều hơn số tiền thật đã vào ví. Ưu
    // tiên hiển thị "technicianEarning" (đã trừ hoa hồng) khi có.
    final netEarning = jobData['technicianEarning'];
    final displayedAmount = netEarning != null
        ? (netEarning as num).toDouble()
        : (jobData['estimatedPrice'] ?? 0).toDouble();
    final completedAt = jobData['completedAt'] as Timestamp?;

    String dateString = 'N/A';
    if (completedAt != null) {
      dateString = DateFormat('dd/MM/yyyy HH:mm').format(completedAt.toDate());
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    serviceType,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getStatusColor(status),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _getStatusText(status),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.person_outline, size: 16, color: Colors.grey),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    customerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey[700]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.calendar_today, size: 16, color: Colors.grey),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    dateString,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey[700]),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Thu nhập:',
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    formatPriceOrNegotiable(displayedAmount),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (JobStatus.normalize(status)) {
      case JobStatus.closed:
        return Colors.green;
      case JobStatus.cancelled:
        return Colors.red;
      case JobStatus.disputed:
        return const Color(0xFFD35400);
      default:
        return Colors.orange;
    }
  }

  String _getStatusText(String status) => JobStatus.label(status);
}