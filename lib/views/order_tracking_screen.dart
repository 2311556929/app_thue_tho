import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:appthuetho/services/chat_service.dart';
import 'package:appthuetho/services/job_service.dart';
import 'package:appthuetho/views/customer/chat_detail_screen_realtime.dart';
import 'package:appthuetho/services/contact_service.dart';
import 'package:appthuetho/utils/formatters.dart';
import 'customer/diagnostics/estimate_approval_card.dart';
import 'tracking_map_card.dart';
import 'package:appthuetho/models/job_status.dart';
import 'shared/completion_code_screen.dart';
import 'shared/job_action_sheets.dart';
import 'provider/job_progress_screen.dart';
import 'shared/nameplate/nameplate_cards.dart';
import 'shared/nameplate/nameplate_compare_card.dart';

class OrderTrackingScreen extends StatefulWidget {
  final String jobId;
  final bool isProvider; // true nếu là thợ, false nếu là khách

  const OrderTrackingScreen({
    super.key,
    required this.jobId,
    this.isProvider = false,
  });

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  final JobService _jobService = JobService();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isProvider ? 'Theo dõi công việc' : 'Theo dõi đơn hàng'),
        backgroundColor: const Color(0xFF00AEEF),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('jobs').doc(widget.jobId).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: Text('Không tìm thấy đơn hàng'));
          }

          Map<String, dynamic> jobData = snapshot.data!.data() as Map<String, dynamic>;
          final String status = JobStatus.normalize(jobData['status']);

          return SingleChildScrollView(
            child: Column(
              children: [
                // Timeline status
                _buildStatusTimeline(status, diagnostic: jobData['flowType'] == 'diagnostic'),

                // ĐÃ THÊM: bản đồ theo dõi vị trí thợ realtime (kiểu Grab) —
                // trước đây màn này chỉ có timeline chữ, không có gì trực
                // quan để khách/thợ biết đối phương đang ở đâu, còn bao xa.
                if (jobData['technicianId'] != null &&
                    const [JobStatus.accepted, JobStatus.enRoute].contains(status))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TrackingMapCard(
                      technicianId: jobData['technicianId'] as String,
                      destinationLat: (jobData['latitude'] as num).toDouble(),
                      destinationLng: (jobData['longitude'] as num).toDouble(),
                      destinationLabel: jobData['customerAddress'] ?? 'Địa chỉ khách hàng',
                    ),
                  ),

                const SizedBox(height: 24),

                // Job Details
                _buildJobDetails(jobData),

                // [Phase 7] Thông số thiết bị: tem khách / tem thợ (GET jobs/:id/nameplates).
                // Tải lại khi backend ghi tem mới lên doc đơn.
                if (status != JobStatus.cancelled)
                  JobNameplatesCard(
                    jobId: widget.jobId,
                    viewer: widget.isProvider ? NameplateViewer.technician : NameplateViewer.customer,
                    status: status,
                    refreshToken: jobNameplateRefreshToken(jobData, status),
                  ),

                // ── Luồng "Chẩn đoán 3 lớp" (Bước 5): khách duyệt/từ chối
                // báo giá số do thợ vừa gửi — Kịch bản A/B khép kín tại đây.
                if (!widget.isProvider &&
                    jobData['flowType'] == 'diagnostic' &&
                    jobData['estimateStatus'] == 'pending_customer')
                  EstimateApprovalCard(jobId: widget.jobId, jobData: jobData),

                const SizedBox(height: 24),

                // Thông tin thợ/khách hàng
                if (status != JobStatus.pending) _buildContactInfo(jobData, widget.isProvider),

                const SizedBox(height: 24),

                // Action buttons
                if (!widget.isProvider) _buildCustomerActions(status, jobData), // Truyền thêm jobData vào đây
                if (widget.isProvider) _buildProviderActions(status, jobData),

                const SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );
  }

  // Hàm xử lý khi bấm nút Nhắn tin
  Future<void> _handleChat(Map<String, dynamic> jobData) async {
    try {
      String customerId = (jobData['customerId'] ?? '').toString();
      String providerId = (jobData['technicianId'] ?? jobData['providerId'] ?? '').toString();

      if (customerId.isEmpty || providerId.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chưa có đủ thông tin Khách và Thợ để chat!')),
        );
        return;
      }

      String otherUserId = widget.isProvider ? customerId : providerId;
      String otherUserName = widget.isProvider
          ? (jobData['customerName'] ?? 'Khách hàng').toString()
          : (jobData['technicianName'] ?? jobData['providerName'] ?? 'Thợ').toString();

      String otherUserAvatar = widget.isProvider
          ? (jobData['customerAvatar'] ?? '').toString()
          : (jobData['technicianAvatar'] ?? jobData['providerAvatar'] ?? '').toString();

      if (otherUserAvatar.isEmpty) {
        otherUserAvatar = widget.isProvider
            ? 'https://i.pravatar.cc/150?img=1'
            : 'https://i.pravatar.cc/150?img=11';
      }

      String chatRoomId = await ChatService().createOrGetChatRoom(customerId, providerId);

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ChatDetailScreen(
            chatRoomId: chatRoomId,
            otherUserId: otherUserId,
            otherUserName: otherUserName,
            otherUserAvatar: otherUserAvatar,
            jobId: widget.jobId,
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi hệ thống: $e')));
    }
  }

  // Hàm xử lý gọi điện — [6B] số của bên kia không còn nằm trong đơn: server chỉ trả số khi hai bên đang có
  // đơn với nhau (từ lúc thợ nhận đơn tới khi hoàn thành).
  Future<void> _makePhoneCall() => ContactService().callForJob(context, widget.jobId);

  Widget _buildStatusTimeline(String currentStatus, {bool diagnostic = false}) {
    final List<Map<String, dynamic>> statuses = [
      {'title': 'Đang tìm thợ', 'status': JobStatus.pending, 'icon': Icons.search},
      {'title': 'Đã có thợ nhận', 'status': JobStatus.accepted, 'icon': Icons.check_circle},
      {'title': 'Thợ đang tới', 'status': JobStatus.enRoute, 'icon': Icons.directions_car},
      {'title': 'Thợ đã đến, đang kiểm tra', 'status': JobStatus.arrivedInspecting, 'icon': Icons.location_on},
      if (diagnostic) {'title': 'Chờ bạn duyệt báo giá', 'status': JobStatus.quotedWaitingApproval, 'icon': Icons.request_quote},
      {'title': 'Đang sửa chữa', 'status': JobStatus.inProgress, 'icon': Icons.build},
      {'title': 'Chờ bạn nghiệm thu', 'status': JobStatus.completedPendingConfirm, 'icon': Icons.verified_outlined},
      {'title': 'Hoàn tất', 'status': JobStatus.closed, 'icon': Icons.done_all},
    ];

    if (currentStatus == JobStatus.cancelled || currentStatus == JobStatus.disputed) {
      final cancelled = currentStatus == JobStatus.cancelled;
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: (cancelled ? Colors.red : const Color(0xFFD35400)).withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(cancelled ? Icons.cancel : Icons.gavel, color: cancelled ? Colors.red : const Color(0xFFD35400)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                cancelled
                    ? 'Đơn đã hủy. Khoản tiền bạn đã trả trước (nếu có) được hoàn về ví theo chính sách.'
                    : 'Đơn đang được bộ phận hỗ trợ xử lý tranh chấp. Tiền được giữ an toàn cho đến khi có quyết định.',
                style: const TextStyle(height: 1.4),
              ),
            ),
          ],
        ),
      );
    }

    final int currentIndex = statuses.indexWhere((s) => s['status'] == currentStatus);

    return Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: List.generate(statuses.length, (index) {
          bool isCompleted = index <= currentIndex;
          bool isCurrent = index == currentIndex;

          return Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: isCompleted ? const Color(0xFF00AEEF) : Colors.grey[300],
                      shape: BoxShape.circle,
                    ),
                    child: Icon(statuses[index]['icon'], color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          statuses[index]['title'],
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                            color: isCompleted ? Colors.black87 : Colors.grey,
                          ),
                        ),
                        if (isCurrent)
                          const Text('Đang xử lý...', style: TextStyle(fontSize: 12, color: Color(0xFF00AEEF))),
                      ],
                    ),
                  ),
                ],
              ),
              if (index < statuses.length - 1)
                Container(
                  margin: const EdgeInsets.only(left: 25, top: 8, bottom: 8),
                  width: 2,
                  height: 40,
                  color: isCompleted ? const Color(0xFF00AEEF) : Colors.grey[300],
                ),
            ],
          );
        }),
      ),
    );
  }

  /// Trạng thái thanh toán suy ra từ escrow do backend ghi lên đơn (`paymentMethod`, `escrow.customerHeld`,
  /// `escrowStatus`, `cashPortion`). Luồng escrow không dùng `paymentStatus` nữa.
  ({String label, Color color})? _paymentBadge(Map<String, dynamic> jobData) {
    final status = JobStatus.normalize(jobData['status']);
    final method = (jobData['paymentMethod'] ?? 'CASH').toString();
    final escrow = jobData['escrow'];
    final held = escrow is Map ? ((escrow['customerHeld'] ?? 0) as num) : 0;
    final escrowStatus = (jobData['escrowStatus'] ?? '').toString();

    if (jobData['paymentStatus'] == 'paid' || status == JobStatus.closed) {
      return (label: 'Đã thanh toán', color: Colors.green);
    }
    if (escrowStatus == 'FROZEN' || status == JobStatus.disputed) {
      return (label: 'Tiền đang tạm giữ', color: Colors.orange);
    }
    if (status == JobStatus.cancelled) {
      return held > 0 || escrowStatus == 'RESOLVED' ? (label: 'Đã xử lý hoàn tiền', color: Colors.grey) : null;
    }
    if (held > 0) return (label: 'Đã giữ ${formatVnd(held)} trong ví', color: const Color(0xFF00AEEF));
    if (method == 'CASH') return (label: 'Trả tiền mặt khi xong', color: Colors.blueGrey);
    return null;
  }

  Widget _buildJobDetails(Map<String, dynamic> jobData) {
    final badge = _paymentBadge(jobData);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Text('Chi tiết đơn hàng',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              if (badge != null)
                Flexible(
                  child: Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: badge.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                    child: Text(badge.label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: badge.color, fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ),
            ],
          ),
          const Divider(height: 24),
          _buildDetailRow('Dịch vụ', jobData['serviceType'] ?? 'N/A'),
          _buildDetailRow('Mô tả', jobData['description'] ?? 'Không có'),
          _buildDetailRow('Địa chỉ', jobData['customerAddress'] ?? 'N/A'),
          _buildDetailRow('Giá dự kiến', formatPriceOrNegotiable(jobData['estimatedPrice'])),
          _buildDetailRow('Mã đơn', '#${widget.jobId.substring(0, 8).toUpperCase()}'),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 100, child: Text(label, style: TextStyle(color: Colors.grey[600]))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }

  Widget _buildContactInfo(Map<String, dynamic> jobData, bool isProvider) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue[200]!),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 30,
                backgroundImage: NetworkImage(isProvider ? 'https://i.pravatar.cc/150?img=1' : 'https://i.pravatar.cc/150?img=11'),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isProvider ? (jobData['customerName'] ?? 'Khách hàng') : (jobData['technicianName'] ?? 'Thợ'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      isProvider ? 'Khách hàng · bấm Gọi để liên hệ' : 'Thợ phụ trách · bấm Gọi để liên hệ',
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _makePhoneCall,
                  icon: const Icon(Icons.phone),
                  label: const FitText('Gọi điện'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _handleChat(jobData),
                  icon: const Icon(Icons.chat),
                  label: const FitText('Nhắn tin'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00AEEF), foregroundColor: Colors.white),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // =====================================================================
  // NÚT HÀNH ĐỘNG CỦA KHÁCH (Phase 3): nghiệm thu bằng mã, hủy, báo sự cố, đánh giá.
  // Thanh toán: chọn ví (tiền giữ trong escrow) hoặc tiền mặt ngay khi đặt đơn/duyệt báo giá;
  // không còn bước "thanh toán sau" giả lập ghi thẳng Firestore như trước.
  // =====================================================================
  Widget _buildCustomerActions(String status, Map<String, dynamic> jobData) {
    final children = <Widget>[];
    final paymentMethod = (jobData['paymentMethod'] ?? 'CASH').toString();

    if (status == JobStatus.completedPendingConfirm) {
      children.add(_fullButton(
        icon: Icons.verified_outlined,
        label: 'XEM MÃ NGHIỆM THU',
        color: Colors.green,
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CompletionCodeScreen(jobId: widget.jobId, serviceType: (jobData['serviceType'] ?? '').toString()),
          ),
        ),
      ));
    }

    if (status == JobStatus.closed) {
      final cash = (jobData['cashPortion'] ?? 0) as num;
      children.add(Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.green.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
        child: Text(
          paymentMethod == 'WALLET'
              ? 'Đơn đã hoàn tất. Khoản thanh toán qua ví đã được chuyển cho thợ sau khi bạn nghiệm thu.'
              : cash > 0
                  ? 'Đơn đã hoàn tất. Phần trả tiền mặt cho thợ: ${formatVnd(cash)}.'
                  : 'Đơn đã hoàn tất.',
          style: TextStyle(color: Colors.green[800], height: 1.4),
        ),
      ));
      if (jobData['customerRating'] == null) {
        children.add(const SizedBox(height: 12));
        children.add(_fullButton(icon: Icons.star, label: 'ĐÁNH GIÁ THỢ', color: Colors.amber, onPressed: _showRatingDialog));
      }
    }

    if (JobStatus.canCancel(status)) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 12));
      children.add(OutlinedButton.icon(
        onPressed: () => _cancelAsCustomer(status, jobData),
        icon: const Icon(Icons.cancel, color: Colors.red),
        label: const Text('Hủy đơn', style: TextStyle(color: Colors.red)),
        style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48), side: const BorderSide(color: Colors.red)),
      ));
    }

    if (JobStatus.customerCanDispute(status)) {
      children.add(const SizedBox(height: 8));
      children.add(TextButton.icon(
        onPressed: () async {
          final r = await showDisputeSheet(context, jobId: widget.jobId, asTechnician: false);
          if (r != null && mounted) showActionResult(context, r, success: 'Đã gửi yêu cầu xử lý. Tiền của bạn được giữ an toàn.');
        },
        icon: const Icon(Icons.report_problem_outlined, color: Color(0xFFD35400)),
        label: const Flexible(
          child: Text('Báo sự cố / mở tranh chấp',
              textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFD35400))),
        ),
      ));
    }

    if (children.isEmpty) return const SizedBox();
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Column(children: children));
  }

  Widget _fullButton({required IconData icon, required String label, required Color color, required VoidCallback onPressed}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: FitText(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Future<void> _cancelAsCustomer(String status, Map<String, dynamic> jobData) async {
    String? warning;
    if (jobData['jobType'] == 'scheduled' && status != JobStatus.pending) {
      warning = 'Đây là đơn ĐẶT LỊCH đã có thợ nhận: hủy lúc này bạn sẽ MẤT tiền cọc.';
    } else if (JobStatus.isAtSite(status) && jobData['flowType'] == 'diagnostic') {
      warning = 'Thợ đã đến nơi: phí kiểm tra sẽ được tính cho thợ, các khoản khác được hoàn về ví.';
    }
    final r = await showCancelJobDialog(context, jobId: widget.jobId, asTechnician: false, warning: warning);
    if (r != null && mounted) showActionResult(context, r, success: 'Đã hủy đơn');
  }

  // =====================================================================

  // Thợ: mọi thao tác (xuất phát, check-in GPS, báo giá, hoàn thành, nhập mã nghiệm thu) nằm ở
  // màn Tiến trình công việc — một nơi duy nhất theo máy trạng thái, tránh hai màn hình làm lệch nhau.
  Widget _buildProviderActions(String status, Map<String, dynamic> jobData) {
    if (JobStatus.isTerminal(status)) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: _fullButton(
        icon: Icons.play_circle_outline,
        label: 'MỞ TIẾN TRÌNH CÔNG VIỆC',
        color: const Color(0xFF00AEEF),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => JobProgressScreen(jobId: widget.jobId, jobData: {...jobData, 'id': widget.jobId})),
        ),
      ),
    );
  }

  void _showRatingDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        int rating = 5;
        TextEditingController reviewController = TextEditingController();

        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
              ),
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom + 24, top: 16, left: 24, right: 24),
              child: SingleChildScrollView(
               child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
                  const SizedBox(height: 20),
                  const Text('Đánh giá dịch vụ', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text('Vui lòng đánh giá trải nghiệm của bạn với thợ', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[600], fontSize: 14)),
                  const SizedBox(height: 24),
                  FittedBox(
                   fit: BoxFit.scaleDown,
                   child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(5, (index) {
                      return GestureDetector(
                        onTap: () => setModalState(() => rating = index + 1),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(index < rating ? Icons.star_rounded : Icons.star_outline_rounded, color: Colors.amber, size: 48),
                        ),
                      );
                    }),
                   ),
                  ),
                  const SizedBox(height: 12),
                  Text(_getRatingText(rating), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.amber)),
                  const SizedBox(height: 24),
                  TextField(
                    controller: reviewController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Để lại nhận xét của bạn (Không bắt buộc)...',
                      hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey[300]!)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey[300]!)),
                      focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide(color: Color(0xFF00AEEF), width: 2)),
                      filled: true,
                      fillColor: Colors.grey[50],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        final navigatorContext = context;
                        final result = await _jobService.rateJob(
                          widget.jobId,
                          rating: rating,
                          review: reviewController.text.trim(),
                        );
                        if (!navigatorContext.mounted) return;
                        Navigator.pop(navigatorContext);
                        ScaffoldMessenger.of(navigatorContext).showSnackBar(
                          SnackBar(
                            content: Text(result['success'] == true ? 'Cảm ơn bạn đã gửi đánh giá!' : (result['message'] ?? 'Không thể gửi đánh giá')),
                            backgroundColor: result['success'] == true ? Colors.green : Colors.red,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00AEEF),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      child: const Text('Gửi đánh giá', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                  ),
                ],
               ),
              ),
            );
          },
        );
      },
    );
  }

  String _getRatingText(int rating) {
    switch (rating) {
      case 1: return 'Rất tệ 😞';
      case 2: return 'Không hài lòng 😕';
      case 3: return 'Bình thường 😐';
      case 4: return 'Hài lòng 🙂';
      case 5: return 'Tuyệt vời! 😍';
      default: return '';
    }
  }

}