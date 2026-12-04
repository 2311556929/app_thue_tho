import 'dart:async';
import '../../models/job_status.dart';
import 'package:appthuetho/services/api_service.dart' show ApiException;
import 'package:appthuetho/services/chat_service.dart';
import 'package:appthuetho/services/contact_service.dart';
import 'package:appthuetho/services/job_service.dart';
import 'package:appthuetho/views/provider/job_progress_screen.dart';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../utils/formatters.dart';
import '../customer/chat_detail_screen_realtime.dart';
import 'wallet_screen.dart';
import 'kyc/kyc_screen.dart';
import 'kyc/kyc_status_banner.dart';
class NewJobsScreen extends StatefulWidget {
  const NewJobsScreen({super.key});

  @override
  State<NewJobsScreen> createState() => _NewJobsScreenState();
}

class _NewJobsScreenState extends State<NewJobsScreen> {
  bool _isLoading = false;
  final JobService _jobService = JobService();

  // Hai nguồn, gộp ở client:
  //  1) Đơn đang mời thợ này: qua backend GET /api/jobs/pending, tải lại mỗi 20 giây
  //     (rules không cho thợ đọc thẳng đơn chưa thuộc về mình; backend đã bỏ
  //     SĐT khách và serial tem, chỉ trả đơn có thợ trong candidateIds).
  //  2) Đơn của chính thợ: Firestore technicianId == uid (rules cho phép), realtime.
  StreamSubscription<List<Map<String, dynamic>>>? _pendingSub;
  StreamSubscription<QuerySnapshot>? _mySub;

  List<Map<String, dynamic>> _pendingJobs = [];
  List<QueryDocumentSnapshot> _myDocs = [];
  bool _pendingLoaded = false;
  bool _myLoaded = false;
  String? _pendingError;
  String? _myError;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  void _subscribe() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    _pendingSub?.cancel();
    _mySub?.cancel();

    _pendingSub = _jobService.watchPendingJobs().listen((rows) {
      if (!mounted) return;
      setState(() {
        _pendingJobs = rows;
        _pendingLoaded = true;
        _pendingError = null;
      });
    }, onError: (Object e) {
      if (!mounted) return;
      setState(() {
        _pendingLoaded = true;
        _pendingError = e is ApiException ? e.message : e.toString();
      });
    });

    _mySub = FirebaseFirestore.instance
        .collection('jobs')
        .where('technicianId', isEqualTo: uid)
        .where('status', whereIn: const [JobStatus.accepted, JobStatus.enRoute, JobStatus.arrivedInspecting, JobStatus.quotedWaitingApproval, JobStatus.inProgress, JobStatus.completedPendingConfirm, JobStatus.disputed, 'accepted', 'on_the_way', 'in_progress'])
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .listen((snap) {
      if (!mounted) return;
      setState(() {
        _myDocs = snap.docs;
        _myLoaded = true;
        _myError = null;
      });
    }, onError: (e) {
      if (!mounted) return;
      setState(() {
        _myLoaded = true;
        _myError = e.toString();
      });
    });
  }

  /// Kéo để làm mới: tải ngay danh sách đơn mời (không chờ chu kỳ 20 giây).
  Future<void> _refreshPending() async {
    try {
      final rows = await _jobService.fetchPendingJobs();
      if (mounted) setState(() => _pendingJobs = rows);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Không tải được đơn mới, vui lòng thử lại')),
      );
    }
  }

  @override
  void dispose() {
    _pendingSub?.cancel();
    _mySub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Đơn mới', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF00AEEF),
        elevation: 0,
      ),
      // [6B] Thợ chưa được duyệt: dải nhắc trạng thái hồ sơ KYC + nút nộp hồ sơ.
      body: Column(
        children: [
          const KycStatusBanner(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (!_pendingLoaded || !_myLoaded) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_pendingError != null || _myError != null) {
      return _buildErrorState((_pendingError ?? _myError)!);
    }

    // Đơn mời (đã bỏ đơn thợ từ chối) + đơn của mình; một đơn vừa nhận có thể
    // còn trong danh sách mời tới lần tải sau nên bỏ trùng theo id.
    final mine = _myDocs.map((d) => {...(d.data() as Map<String, dynamic>), 'id': d.id}).toList();
    final mineIds = mine.map((m) => m['id']).toSet();
    final myJobs = [..._pendingJobs.where((j) => !mineIds.contains(j['id'])), ...mine];
    // Sắp xếp lại theo thời gian tạo (mới nhất trước) sau khi gộp 2 nguồn.
    myJobs.sort((a, b) {
      final ta = _toDate(a['createdAt']);
      final tb = _toDate(b['createdAt']);
      if (ta == null || tb == null) return 0;
      return tb.compareTo(ta);
    });

    if (myJobs.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      onRefresh: _refreshPending,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: myJobs.length,
        itemBuilder: (context, index) {
          final jobData = myJobs[index];
          return _buildJobCard(jobData['id'].toString(), jobData);
        },
      ),
    );
  }

  /// Banner "Khách quen chọn bạn" — kèm ưu đãi thân thiết (giảm hoa hồng, bảo hành tối thiểu).
  Widget _buildPreferredBanner(bool loyal, Map<String, dynamic> loyalty) {
    final color = loyal ? const Color(0xFFE11D48) : const Color(0xFF0EA5E9);
    final discount = (loyalty['commissionDiscount'] as num?)?.toDouble() ?? 0;
    final minDays = (loyalty['minWarrantyDays'] as num?)?.toInt() ?? 0;
    final perks = <String>[
      if (discount > 0) 'Giảm ${(discount * 100).toStringAsFixed(discount * 100 % 1 == 0 ? 0 : 1)}% hoa hồng',
      if (minDays > 0) 'bảo hành tối thiểu $minDays ngày',
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Row(
        children: [
          Icon(loyal ? Icons.favorite_rounded : Icons.history_rounded, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loyal ? 'Khách thân thiết chọn riêng bạn' : 'Khách cũ chọn riêng bạn',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                Text(
                  perks.isEmpty ? 'Đơn ưu tiên dành cho bạn trước khi mở cho thợ khác.' : '${perks.join(' · ')} cho đơn này.',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            'Chưa có đơn mới',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey[600]),
          ),
          const SizedBox(height: 8),
          Text(
            'Hệ thống sẽ thông báo khi có đơn mới gần bạn',
            style: TextStyle(color: Colors.grey[500]),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // FILE MỚI/HÀM MỚI: hiện thông báo lỗi rõ ràng thay vì màn hình trống
  // khi Firestore trả về lỗi (vd: permission-denied do Security Rules).
  Widget _buildErrorState(String error) {
    final isPermission = error.contains('permission-denied') || error.contains('Không có quyền');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
            const SizedBox(height: 16),
            Text(
              isPermission ? 'Không có quyền truy cập danh sách đơn' : 'Không thể tải danh sách đơn',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey[700]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              isPermission
                  ? 'Vui lòng đăng nhập lại. Nếu vẫn lỗi, hãy liên hệ hỗ trợ.'
                  : error,
              style: TextStyle(color: Colors.grey[500], fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  _pendingLoaded = false;
                  _myLoaded = false;
                  _pendingError = null;
                  _myError = null;
                });
                _subscribe();
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJobCard(String jobId, Map<String, dynamic> jobData) {
    final status = jobData['status'] ?? 'pending';
    final customerId = jobData['customerId'] ?? '';
    final customerName = jobData['customerName'] ?? 'Khách hàng';

    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final isMyJob = jobData['technicianId'] == currentUserId;

    String timeAgo = _getTimeAgo(jobData['createdAt']);
    double estimatedPrice = (jobData['estimatedPrice'] ?? 0).toDouble();
    final jobType = jobData['jobType'] ?? 'immediate';
    final isScheduled = jobType == 'scheduled';
    final depositAmount = (jobData['depositAmount'] ?? 0).toDouble();
    // Khách cũ đặt lại ĐÍCH DANH thợ này (server mời riêng trong vài phút đầu).
    final isPreferredForMe = !isMyJob && currentUserId != null && jobData['preferredTechnicianId'] == currentUserId;
    final loyalty = jobData['loyalty'] is Map ? Map<String, dynamic>.from(jobData['loyalty'] as Map) : const <String, dynamic>{};
    final isLoyalJob = loyalty['level'] == 'loyal';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: isMyJob ? Border.all(color: const Color(0xFF00AEEF), width: 2) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status banner nếu đã nhận
          if (isMyJob) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: _getStatusColor(status),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_getStatusIcon(status), color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _getStatusText(status),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (isPreferredForMe) _buildPreferredBanner(isLoyalJob, loyalty),
          // Header: Customer Info
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 25,
                  backgroundImage: NetworkImage('https://i.pravatar.cc/150?img=1'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customerName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Row(
                        children: [
                          Icon(Icons.location_on, size: 14, color: Colors.grey[600]),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              jobData['customerAddress'] ?? 'N/A',
                              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!isMyJob)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      timeAgo,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Service Details
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00AEEF).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        _getServiceIcon(jobData['serviceType']),
                        color: const Color(0xFF00AEEF),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            jobData['serviceType'] ?? 'Dịch vụ',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            jobData['description'] ?? 'Không có mô tả',
                            style: TextStyle(color: Colors.grey[700], fontSize: 14),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (isScheduled)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.event_available_rounded, color: Colors.orange.shade700, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Đơn ĐẶT LỊCH — cần cọc ${formatVnd(depositAmount)} khi nhận. Nếu hủy sau khi nhận, bạn sẽ mất cọc.',
                        style: TextStyle(fontSize: 12, color: Colors.orange.shade800, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // Actions
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Thu nhập dự kiến
                // ĐÃ SỬA: text giá tiền (vd: "Thương lượng") ở fontSize 20 bold
                // không được bọc trong Expanded/Flexible nên khi không đủ chỗ
                // ngang sẽ bị RenderFlex overflow (hiện sọc đen-vàng chéo).
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Thu nhập dự kiến:',
                      style: TextStyle(fontSize: 14, color: Colors.grey[600], fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        formatPriceOrNegotiable(estimatedPrice),
                        style: const TextStyle(
                          fontSize: 20,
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
                const SizedBox(height: 16),
                // Đơn chưa nhận: 3 nút (Chi tiết, Từ chối, Nhận đơn)
                if (!isMyJob)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.grey[700],
                            side: BorderSide(color: Colors.grey[300]!),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => JobProgressScreen(jobId: jobId, jobData: jobData),
                              ),
                            );
                          },
                          child: const FitText('Chi tiết'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: const BorderSide(color: Colors.red),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: _isLoading ? null : () => _rejectJob(jobId),
                          child: const FitText('Từ chối', style: TextStyle(fontWeight: FontWeight.w500)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF00AEEF),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            elevation: 0,
                          ),
                          onPressed: _isLoading ? null : () => _acceptJobAndNavigate(jobId, customerId, jobData),
                          child: const FitText('Nhận đơn', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                // Đơn đã nhận: các nút Gọi, Chat, Xem tiến trình
                if (isMyJob) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.call, size: 20),
                          label: const FitText('Gọi khách'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.green,
                            side: const BorderSide(color: Colors.green),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () => _makePhoneCall(jobId),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.chat, size: 20),
                          label: const FitText('Chat'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF00AEEF),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            elevation: 0,
                          ),
                          onPressed: () => _openChat(customerId, customerName, jobId),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.timeline),
                      label: const Text('Xem tiến trình'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00AEEF),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => JobProgressScreen(jobId: jobId, jobData: jobData),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _getServiceIcon(String? serviceType) {
    switch (serviceType) {
      case 'Sửa điện':
        return Icons.electrical_services;
      case 'Sửa nước':
        return Icons.plumbing;
      case 'Sửa điều hòa':
      case 'Vệ sinh máy lạnh':
        return Icons.ac_unit;
      case 'Sửa tủ lạnh':
        return Icons.kitchen;
      case 'Sửa máy giặt':
        return Icons.local_laundry_service;
      default:
        return Icons.build;
    }
  }

  /// createdAt: Timestamp (Firestore) hoặc DateTime (đơn mời từ API).
  static DateTime? _toDate(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    return null;
  }

  String _getTimeAgo(dynamic timestamp) {
    final createdAt = _toDate(timestamp);
    if (createdAt == null) return 'Vừa xong';
    final diff = DateTime.now().difference(createdAt);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút';
    if (diff.inHours < 24) return '${diff.inHours} giờ';
    return '${diff.inDays} ngày';
  }

  Color _getStatusColor(String status) {
    switch (JobStatus.normalize(status)) {
      case JobStatus.closed:
        return Colors.green;
      case JobStatus.cancelled:
        return Colors.red;
      case JobStatus.disputed:
        return const Color(0xFFD35400);
      case JobStatus.inProgress:
      case JobStatus.completedPendingConfirm:
        return Colors.orange;
      case JobStatus.pending:
        return Colors.grey;
      default:
        return const Color(0xFF00AEEF);
    }
  }

  IconData _getStatusIcon(String status) {
    switch (JobStatus.normalize(status)) {
      case JobStatus.accepted:
        return Icons.check_circle_outline;
      case JobStatus.enRoute:
        return Icons.directions_car;
      case JobStatus.arrivedInspecting:
      case JobStatus.quotedWaitingApproval:
        return Icons.location_on;
      case JobStatus.inProgress:
        return Icons.pending_actions;
      case JobStatus.completedPendingConfirm:
        return Icons.verified_outlined;
      case JobStatus.closed:
        return Icons.done_all;
      case JobStatus.disputed:
        return Icons.gavel;
      default:
        return Icons.info_outline;
    }
  }

  String _getStatusText(String status) {
    final s = JobStatus.normalize(status);
    return s == JobStatus.pending ? 'Đơn mới' : JobStatus.label(s);
  }

  // Nhận đơn
  // ĐÃ SỬA: trước đây hàm này ghi thẳng vào Firestore
  // (`jobs/{id}.update({status:'accepted', technicianId: ...})`) mà KHÔNG
  // kiểm tra lại xem đơn còn 'pending' hay không trước khi ghi. Nếu hai
  // thợ cùng bấm "Nhận đơn" trong cùng khoảnh khắc, Firestore không chặn
  // cả hai lần ghi (last-write-wins) → một đơn có thể bị "gán" cho cả
  // hai thợ cùng lúc, gây tranh chấp thật ngoài đời.
  // Giờ hàm gọi qua JobService.acceptJob(), vốn gọi API backend xử lý
  // bằng Firestore Transaction nguyên tử: chỉ MỘT thợ duy nhất có thể
  // nhận thành công; thợ chậm chân nhận lại lỗi rõ ràng "đơn đã bị nhận".
  Future<void> _showInsufficientDepositDialog(String? message) {
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('💰 Số dư ví không đủ'),
        content: Text(
          message ??
              'Đơn đặt lịch này yêu cầu bạn cọc 10% giá trị đơn. Vui lòng nạp thêm tiền vào ví trước khi nhận.',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Để sau'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00AEEF)),
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
            },
            child: const Text('Nạp tiền ngay'),
          ),
        ],
      ),
    );
  }

  Future<void> _acceptJobAndNavigate(String jobId, String customerId, Map<String, dynamic> jobData) async {
    setState(() => _isLoading = true);
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) throw Exception('Vui lòng đăng nhập');

      final result = await _jobService.acceptJob(jobId, currentUser.uid);

      if (result['success'] != true) {
        final alreadyTaken = result['alreadyTaken'] == true;
        final insufficientDeposit = result['insufficientDeposit'] == true;
        if (mounted) {
          if (insufficientDeposit) {
            await _showInsufficientDepositDialog(result['message'] as String?);
          } else if (result['notApproved'] == true) {
            await _showNotApprovedDialog();
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(alreadyTaken
                    ? 'Đơn này vừa được thợ khác nhận, vui lòng chọn đơn khác.'
                    : (result['message'] as String? ?? 'Không thể nhận đơn, vui lòng thử lại')),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
        return; // dừng lại, KHÔNG tạo phòng chat / điều hướng khi nhận đơn thất bại
      }

      final chatService = ChatService();
      await chatService.createOrGetChatRoom(customerId, currentUser.uid);

      if (mounted) {
        // Chuyển sang màn hình tiến trình sau khi nhận đơn thành công
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => JobProgressScreen(jobId: jobId, jobData: {...jobData, 'status': JobStatus.accepted}),
          ),
        );
      }
    } catch (e) {
      print('Lỗi nhận đơn: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: ${e.toString()}'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
  /// Thợ chưa được duyệt (backend 403 TECHNICIAN_NOT_APPROVED) → mời nộp/xem hồ sơ KYC.
  Future<void> _showNotApprovedDialog() async {
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('Chưa thể nhận đơn'),
        content: const Text('Tài khoản thợ cần được duyệt hồ sơ xác minh danh tính (ảnh CCCD + chân dung) trước khi nhận đơn.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xem hồ sơ')),
        ],
      ),
    );
    if (open == true && mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const KycScreen()));
    }
  }

  // Từ chối đơn
  Future<void> _rejectJob(String jobId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('Từ chối đơn?'),
        content: const Text('Bạn có chắc chắn muốn từ chối đơn này?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Từ chối'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _isLoading = true);
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) throw Exception('Chưa đăng nhập');
      await FirebaseFirestore.instance.collection('jobs').doc(jobId).update({
        'rejectedBy': FieldValue.arrayUnion([currentUser.uid]),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã từ chối đơn'),
            backgroundColor: Colors.orange,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      print('Lỗi từ chối đơn: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: ${e.toString()}'), backgroundColor: Colors.red),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // ĐÃ XÓA: _startJob() và _completeJob() trước đây ghi thẳng Firestore,
  // bỏ qua hoàn toàn backend (không tính hoa hồng, không hoàn cọc lịch
  // hẹn) — đúng lỗi bảo mật/nghiệp vụ đã sửa ở job_progress_screen.dart.
  // 2 hàm này không được gọi ở đâu trong file (dead code) nên xóa hẳn
  // để tránh ai đó nối lại nút bấm vào chúng trong tương lai. Luồng cập
  // nhật tiến trình đơn (bắt đầu/hoàn thành) đã đi qua JobProgressScreen
  // → JobService → backend một cách nhất quán.


  Future<void> _openChat(String customerId, String customerName, String jobId) async {
    try {
      final currentUserId = FirebaseAuth.instance.currentUser?.uid;
      if (currentUserId == null) {
        _showSnackBar('Vui lòng đăng nhập lại');
        return;
      }

      setState(() => _isLoading = true);

      final chatService = ChatService();
      final chatRoomId = await chatService.createOrGetChatRoom(customerId, currentUserId);
      print('✅ ChatRoomId: $chatRoomId');

      if (!mounted) return;

      // [6B] Không đọc số khách từ Firestore nữa: nút "Gọi" trong chat hỏi server theo mã đơn.
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatDetailScreen(
            chatRoomId: chatRoomId,
            otherUserId: customerId,
            otherUserName: customerName,
            otherUserAvatar: 'https://i.pravatar.cc/150?img=1',
            jobId: jobId,
          ),
        ),
      );
    } catch (e, stackTrace) {
      print('❌ Lỗi mở chat: $e');
      print(stackTrace);
      if (mounted) {
        _showSnackBar('Không thể mở chat: ${e.toString()}');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

// Thêm helper hiển thị snackbar
  void _showSnackBar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red),
    );
  }

  // Gọi điện — [6B] số khách lấy từ server, chỉ khi thợ đang phụ trách đơn còn chạy.
  Future<void> _makePhoneCall(String jobId) => ContactService().callForJob(context, jobId);
}
