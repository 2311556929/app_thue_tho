import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import '../../services/nameplate_scan_service.dart';
import '../../services/chat_service.dart';
import '../../services/contact_service.dart';
import '../../services/job_service.dart';
import '../../models/job_status.dart';
import '../shared/job_action_sheets.dart';
import 'completion_otp_screen.dart';
import '../../utils/formatters.dart';
import '../../utils/image_upload_helper.dart';
import '../customer/chat_detail_screen_realtime.dart';
import 'diagnostics/checklist_screen.dart';
import 'diagnostics/estimate_screen.dart';
import 'sop/sop_photo_capture_screen.dart';
import '../shared/nameplate/nameplate_capture_screen.dart';
import '../shared/nameplate/nameplate_cards.dart';
import '../shared/nameplate/nameplate_compare_card.dart';

class JobProgressScreen extends StatefulWidget {
  final String jobId;
  final Map<String, dynamic> jobData;

  const JobProgressScreen({
    super.key,
    required this.jobId,
    required this.jobData,
  });

  @override
  State<JobProgressScreen> createState() => _JobProgressScreenState();
}

class _JobProgressScreenState extends State<JobProgressScreen> {
  final JobService _jobService = JobService();
  late String currentStatus;
  bool _isUpdating = false;

  // ── Máy trạng thái (Phase 2A-2): trạng thái do BACKEND quyết định, màn hình chỉ hiển thị
  // và gọi đúng thao tác. Dữ liệu đơn được theo dõi realtime (khách duyệt báo giá, nghiệm thu,
  // Admin phân xử... đều cập nhật ngay tại đây).
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _jobSub;
  late Map<String, dynamic> _job;

  static const _allSteps = [
    JobStatus.accepted,
    JobStatus.enRoute,
    JobStatus.arrivedInspecting,
    JobStatus.quotedWaitingApproval,
    JobStatus.inProgress,
    JobStatus.completedPendingConfirm,
    JobStatus.closed,
  ];
  static const _stepLabels = {
    JobStatus.accepted: 'Đã nhận',
    JobStatus.enRoute: 'Đang tới',
    JobStatus.arrivedInspecting: 'Đã đến',
    JobStatus.quotedWaitingApproval: 'Báo giá',
    JobStatus.inProgress: 'Đang sửa',
    JobStatus.completedPendingConfirm: 'Chờ nghiệm thu',
    JobStatus.closed: 'Hoàn tất',
  };

  /// Đơn giá cố định không có bước báo giá.
  List<String> get _steps => _isDiagnosticFlow ? _allSteps : _allSteps.where((s) => s != JobStatus.quotedWaitingApproval).toList();

  int _getStepIndex(String status) {
    final effective = status == JobStatus.disputed ? JobStatus.normalize(_job['disputedFrom']) : status;
    final i = _steps.indexOf(effective);
    return i < 0 ? 0 : i;
  }

  // ── Luồng "Chẩn đoán 3 lớp" (Bước 4 & 5) ──
  bool get _isDiagnosticFlow => _job['flowType'] == 'diagnostic';
  late String? _checklistStatus; // null | 'pending' | 'submitted'
  late String? _estimateStatus; // null | 'pending_customer' | 'approved' | 'rejected'
  bool _isCheckingIn = false;

  // ── Trụ cột 1.1 — SOP Framework (điểm chạm xác thực) ──
  late Map<String, dynamic> _sop;
  bool get _tarpRequired => const {
        'Sửa nước', 'Sửa điều hòa', 'Vệ sinh máy lạnh', 'Sửa tủ lạnh', 'Sửa máy giặt',
        'Bình nóng lạnh', 'Máy lọc nước', 'Máy bơm nước', 'Thông tắc cống', 'Chống thấm',
      }.contains(_job['deviceType'] ?? _job['serviceType']);

  @override
  void initState() {
    super.initState();
    _job = Map<String, dynamic>.from(widget.jobData);
    currentStatus = JobStatus.normalize(_job['status'] ?? JobStatus.accepted);
    _checklistStatus = _job['checklistStatus'] as String?;
    _estimateStatus = _job['estimateStatus'] as String?;
    _sop = Map<String, dynamic>.from(_job['sop'] ?? {});
    _jobSub = FirebaseFirestore.instance.collection('jobs').doc(widget.jobId).snapshots().listen((snap) {
      final data = snap.data();
      if (data == null || !mounted) return;
      setState(() {
        _job = {...data, 'id': snap.id};
        currentStatus = JobStatus.normalize(data['status']);
        _checklistStatus = data['checklistStatus'] as String?;
        _estimateStatus = data['estimateStatus'] as String?;
        _sop = Map<String, dynamic>.from(data['sop'] ?? {});
      });
    });
  }

  @override
  void dispose() {
    _jobSub?.cancel();
    super.dispose();
  }

  /// Chạy một thao tác backend, hiện kết quả, cập nhật trạng thái tạm (stream sẽ xác nhận lại).
  Future<ActionResult?> _run(Future<ActionResult> Function() action, {required String success}) async {
    if (_isUpdating) return null;
    setState(() => _isUpdating = true);
    try {
      final r = await action();
      if (!mounted) return r;
      if (r.ok && r.status != null) setState(() => currentStatus = r.status!);
      showActionResult(context, r, success: success);
      return r;
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Future<void> _departNow() => _run(() => _jobService.enRoute(widget.jobId), success: 'Đã báo khách: bạn đang trên đường tới');

  Future<void> _startRepair() => _run(() => _jobService.startWork(widget.jobId), success: 'Bắt đầu sửa chữa');

  /// Check-in GPS tại nhà khách — backend CHẶN nếu ngoài bán kính cho phép (mặc định 100 m).
  Future<void> _checkInAtSite() async {
    if (_isCheckingIn) return;
    setState(() => _isCheckingIn = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw 'Vui lòng bật GPS/Định vị trên điện thoại';
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) throw 'Chưa cấp quyền truy cập vị trí';
      if (permission == LocationPermission.deniedForever) throw 'Quyền vị trí đã bị tắt vĩnh viễn. Hãy bật lại trong Cài đặt của điện thoại.';

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 20)),
      );
      final r = await _jobService.checkIn(
        widget.jobId,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
        isMocked: position.isMocked,
      );
      if (!mounted) return;
      if (r.ok) {
        setState(() => currentStatus = JobStatus.arrivedInspecting);
        final d = r.data['distanceM'];
        showActionResult(context, r, success: '✅ Đã xác nhận có mặt tại nhà khách${d != null ? ' (cách $d m)' : ''}');
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
          title: Text(r.code == 'GEOFENCE_TOO_FAR' ? 'Bạn chưa ở đúng địa chỉ' : 'Chưa xác nhận được vị trí'),
          content: Text(r.message ?? 'Không thể xác nhận vị trí'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đã hiểu'))],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể lấy vị trí GPS: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isCheckingIn = false);
    }
  }

  /// Báo đã sửa xong → hệ thống sinh mã nghiệm thu trên app khách.
  Future<void> _reportCompleted() async {
    final warrantyDays = await _askWarrantyDays();
    if (warrantyDays == null || !mounted) return;
    final r = await _run(
      () => _jobService.completeWork(widget.jobId, warrantyDays: warrantyDays),
      success: 'Đã báo hoàn thành. Mời khách kiểm tra và đọc mã nghiệm thu.',
    );
    if (r != null && r.ok && mounted) await _enterOtp();
  }

  Future<void> _enterOtp() async {
    final closed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CompletionOtpScreen(jobId: widget.jobId)),
    );
    if (closed == true && mounted) setState(() => currentStatus = JobStatus.closed);
  }

  Future<void> _cancelJob() async {
    final scheduled = _job['jobType'] == 'scheduled';
    final r = await showCancelJobDialog(
      context,
      jobId: widget.jobId,
      asTechnician: true,
      warning: scheduled ? 'Đây là đơn đặt lịch: hủy sau khi đã nhận bạn sẽ MẤT tiền cọc.' : null,
    );
    if (r != null && mounted) showActionResult(context, r, success: 'Đã hủy đơn');
  }

  Future<void> _openDispute() async {
    final r = await showDisputeSheet(context, jobId: widget.jobId, asTechnician: true);
    if (r != null && mounted) showActionResult(context, r, success: 'Đã gửi yêu cầu xử lý tranh chấp');
  }

  Future<void> _openChecklist() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChecklistScreen(jobId: widget.jobId, jobData: _job)),
    );
    if (mounted) setState(() => _checklistStatus = 'submitted');
  }

  Future<void> _openEstimate() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EstimateScreen(jobId: widget.jobId, jobData: _job)),
    );
    if (mounted) setState(() => _estimateStatus = 'pending_customer');
  }

  // ── Trụ cột 1.1 — SOP Framework ──
  Future<void> _openSopPhoto(String type, String title, String instruction, String stateField) async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SopPhotoCaptureScreen(jobId: widget.jobId, sopType: type, title: title, instruction: instruction),
      ),
    );
    if (ok == true && mounted) setState(() => _sop[stateField] = DateTime.now().toIso8601String());
  }

  Widget _buildSopCard() {
    final hasArrived = JobStatus.isAtSite(currentStatus) || currentStatus == JobStatus.closed;
    final repairing = currentStatus == JobStatus.inProgress;
    final uniformDone = _sop['uniformPhotoUrl'] != null;
    final tarpDone = _sop['tarpBeforeUrl'] != null;
    final cleanupBeforeDone = _sop['cleanupBeforeUrl'] != null;
    final cleanupAfterDone = _sop['cleanupAfterUrl'] != null;
    final acceptanceDone = currentStatus == JobStatus.closed;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.checklist_rtl_rounded, color: Colors.grey.shade700, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text('Quy trình chuẩn (SOP)', style: TextStyle(color: Colors.grey.shade800, fontWeight: FontWeight.bold, fontSize: 13))),
            ],
          ),
          const SizedBox(height: 10),
          _flowStepRow(
            label: 'Đồng phục & bảng tên',
            done: uniformDone,
            enabled: hasArrived && !uniformDone,
            statusText: !hasArrived ? 'Cần đến nơi trước' : (uniformDone ? 'Đã chụp' : 'Chưa chụp'),
            buttonLabel: 'Chụp ảnh',
            onPressed: hasArrived && !uniformDone
                ? () => _openSopPhoto('uniform', 'Đồng phục & bảng tên', 'Chụp ảnh selfie bạn đang mặc đồng phục và đeo bảng tên trước khi bắt đầu làm việc.', 'uniformPhotoUrl')
                : null,
          ),
          const SizedBox(height: 8),
          _flowStepRow(
            label: _tarpRequired ? 'Bạt lót sàn (bắt buộc)' : 'Bạt lót sàn (không bắt buộc)',
            done: tarpDone,
            enabled: hasArrived && !tarpDone,
            statusText: !hasArrived ? 'Cần đến nơi trước' : (tarpDone ? 'Đã chụp' : (_tarpRequired ? 'Chưa chụp' : 'Dịch vụ này không yêu cầu')),
            buttonLabel: 'Chụp ảnh',
            onPressed: hasArrived && !tarpDone
                ? () => _openSopPhoto('tarp_before', 'Bạt lót sàn', 'Chụp ảnh đã trải bạt lót sàn TRƯỚC khi bắt đầu thao tác, tránh làm bẩn nhà khách.', 'tarpBeforeUrl')
                : null,
          ),
          const SizedBox(height: 8),
          _flowStepRow(
            label: 'Dọn dẹp — ảnh TRƯỚC',
            done: cleanupBeforeDone,
            enabled: hasArrived && !cleanupBeforeDone,
            statusText: !hasArrived ? 'Cần đến nơi trước' : (cleanupBeforeDone ? 'Đã chụp' : 'Chưa chụp'),
            buttonLabel: 'Chụp ảnh',
            onPressed: hasArrived && !cleanupBeforeDone
                ? () => _openSopPhoto('cleanup_before', 'Dọn dẹp — Ảnh trước', 'Chụp hiện trạng khu vực làm việc TRƯỚC khi thao tác, để đối chiếu với ảnh "sau" lúc nghiệm thu.', 'cleanupBeforeUrl')
                : null,
          ),
          const SizedBox(height: 8),
          _flowStepRow(
            label: 'Dọn dẹp — ảnh SAU',
            done: cleanupAfterDone,
            enabled: repairing && !cleanupAfterDone,
            statusText: !repairing && !cleanupAfterDone ? 'Thực hiện khi đang sửa chữa' : (cleanupAfterDone ? 'Đã chụp' : 'Chưa chụp'),
            buttonLabel: 'Chụp ảnh',
            onPressed: repairing && !cleanupAfterDone
                ? () => _openSopPhoto('cleanup_after', 'Dọn dẹp — Ảnh sau', 'Chụp lại khu vực làm việc SAU khi đã dọn dẹp sạch sẽ, trước khi mời khách nghiệm thu.', 'cleanupAfterUrl')
                : null,
          ),
          const SizedBox(height: 8),
          _flowStepRow(
            label: 'Khách nghiệm thu bằng mã OTP',
            done: acceptanceDone,
            enabled: currentStatus == JobStatus.completedPendingConfirm,
            statusText: acceptanceDone
                ? 'Khách đã xác nhận'
                : currentStatus == JobStatus.completedPendingConfirm
                    ? 'Mời khách đọc mã 6 số'
                    : 'Sau khi báo hoàn thành',
            buttonLabel: 'Nhập mã',
            onPressed: currentStatus == JobStatus.completedPendingConfirm ? _enterOtp : null,
          ),
        ],
      ),
    );
  }

  Widget _buildDiagnosticFlowCard() {
    final hasArrived = JobStatus.isAtSite(currentStatus) || currentStatus == JobStatus.closed;
    final canQuote = currentStatus == JobStatus.arrivedInspecting || currentStatus == JobStatus.quotedWaitingApproval;
    final checklistDone = _checklistStatus == 'submitted';
    final estimateApproved = _estimateStatus == 'approved';
    final estimateRejected = _estimateStatus == 'rejected';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.fact_check_outlined, color: Colors.blue.shade700, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text('Đơn chẩn đoán 3 lớp', style: TextStyle(color: Colors.blue.shade900, fontWeight: FontWeight.bold, fontSize: 13))),
            ],
          ),
          const SizedBox(height: 10),

          _flowStepRow(
            label: 'Checklist kiểm tra tiêu chuẩn',
            done: checklistDone,
            enabled: hasArrived && !checklistDone,
            statusText: !hasArrived
                ? 'Cần xác nhận "Đã tới nơi" trước'
                : (checklistDone ? 'Đã hoàn thành' : 'Chưa thực hiện'),
            buttonLabel: 'Làm checklist',
            onPressed: hasArrived && !checklistDone ? _openChecklist : null,
          ),
          const SizedBox(height: 10),
          _flowStepRow(
            label: 'Báo giá số',
            done: estimateApproved,
            enabled: checklistDone && canQuote && !estimateApproved,
            statusText: !checklistDone
                ? 'Cần hoàn thành checklist trước'
                : estimateApproved
                    ? 'Khách đã DUYỆT — có thể bắt đầu sửa'
                    : estimateRejected
                        ? 'Khách đã từ chối sửa — đơn đóng, phí kiểm tra được tính cho bạn'
                        : _estimateStatus == 'pending_customer'
                            ? 'Đang chờ khách duyệt giá...'
                            : 'Chưa gửi báo giá',
            buttonLabel: _estimateStatus == 'pending_customer' ? 'Gửi lại báo giá' : 'Xuất báo giá',
            onPressed: checklistDone && canQuote && !estimateApproved ? _openEstimate : null,
          ),
        ],
      ),
    );
  }

  Widget _flowStepRow({
    required String label,
    required bool done,
    required bool enabled,
    required String statusText,
    required String buttonLabel,
    required VoidCallback? onPressed,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(done ? Icons.check_circle : Icons.radio_button_unchecked, size: 18, color: done ? Colors.green : Colors.grey.shade400),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF1F2937))),
              Text(statusText, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ],
          ),
        ),
        if (onPressed != null)
          TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), minimumSize: Size.zero),
            child: Text(buttonLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF00AEEF))),
          ),
      ],
    );
  }

  // ── Số ngày bảo hành: gửi kèm khi báo hoàn thành; bảo hành bắt đầu khi khách nghiệm thu ──
  Future<int?> _askWarrantyDays() async {
    // Đơn khách thân thiết: server tự nâng bảo hành lên mức tối thiểu đã chốt trong đơn.
    final loyalty = _job['loyalty'] is Map ? Map<String, dynamic>.from(_job['loyalty'] as Map) : const <String, dynamic>{};
    final minDays = (loyalty['minWarrantyDays'] as num?)?.toInt() ?? 0;
    final daysController = TextEditingController(text: '${minDays > 30 ? minDays : 30}');
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('Báo hoàn thành công việc'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nhập số ngày bảo hành cho đơn này (0 nếu không bảo hành). Bảo hành tính từ lúc '
              'khách xác nhận nghiệm thu; hệ thống tự kết thúc khi hết hạn.',
            ),
            if (minDays > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(10)),
                child: Text(
                  'Đơn khách thân thiết: bảo hành tối thiểu $minDays ngày. Nhập ít hơn, hệ thống sẽ tự nâng lên $minDays ngày.',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFFBE123C)),
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: daysController,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Số ngày bảo hành', suffixText: 'ngày', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Chưa xong')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00AEEF)),
            onPressed: () {
              final days = int.tryParse(daysController.text.trim());
              if (days == null || days < 0 || days > 365) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('Số ngày bảo hành phải từ 0 đến 365')),
                );
                return;
              }
              Navigator.pop(dialogContext, days);
            },
            child: const Text('Xác nhận hoàn thành'),
          ),
        ],
      ),
    );
    daysController.dispose();
    return result;
  }

  Future<void> _openChat() async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final customerId = widget.jobData['customerId'];
    final customerName = widget.jobData['customerName'] ?? 'Khách hàng';
    if (currentUserId == null || customerId == null) return;

    final chatService = ChatService();
    final chatRoomId = await chatService.createOrGetChatRoom(customerId, currentUserId);

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatDetailScreen(
            chatRoomId: chatRoomId,
            otherUserId: customerId,
            otherUserName: customerName,
            otherUserAvatar: 'https://i.pravatar.cc/150?img=1',
            jobId: widget.jobId,
          ),
        ),
      );
    }
  }

  // [6B] Số khách không còn nằm trong đơn: hỏi server (chỉ trả khi thợ đang phụ trách đơn còn chạy).
  Future<void> _makePhoneCall() => ContactService().callForJob(context, widget.jobId);

  // ── [Phase 7] Xác minh thiết bị: thợ chụp tem TẠI CHỖ (camera + GPS), đối chiếu tem khách ──

  /// Backend nhận ảnh tem của thợ từ lúc đến nơi tới khi chờ nghiệm thu.
  bool get _canVerifyDevice =>
      JobStatus.isAtSite(currentStatus) &&
      currentStatus != JobStatus.completedPendingConfirm &&
      currentStatus != JobStatus.disputed;

  /// Tem của đơn tải qua `GET jobs/:id/nameplates` (doc đơn không còn tem đầy đủ — backend lưu ở
  /// `job_nameplates`, chỉ server đọc). [JobNameplatesCard] tải và báo lại qua `onLoaded`.
  JobNameplates? _plates;

  /// Tăng sau khi thợ chụp tem để thẻ thông số tải lại ngay (không chờ doc đơn đổi).
  int _plateRev = 0;

  /// Tín hiệu không nhạy cảm trên doc đơn (nếu backend ghi): `{ customer, technician, overall }`.
  Map? get _plateCheck => _job['nameplateCheck'] is Map ? _job['nameplateCheck'] as Map : null;

  bool get _deviceVerified =>
      _plates?.technician != null || _plateCheck?['technician'] == true || _job['providerNameplate'] is Map;

  bool get _hasCustomerTem =>
      _plates?.customer != null ||
      _plateCheck?['customer'] == true ||
      _job['nameplateSummary'] is Map ||
      _job['nameplate'] is Map;

  MatchStatus get _nameplateOverall {
    if (_plates?.comparison case final c?) return c.overall;
    if (_plateCheck case final check?) return parseMatchStatus(check['overall']);
    final legacy = _job['nameplateComparison'];
    return legacy is Map ? parseMatchStatus(legacy['overall']) : MatchStatus.unknown;
  }

  Future<void> _verifyDevice() async {
    final outcome = await NameplateCaptureScreen.open(
      context,
      purpose: NameplatePurpose.technicianOnsite,
      jobId: widget.jobId,
    );
    if (outcome == null || !mounted) return;
    setState(() => _plateRev++);
    final overall = outcome.comparison?.overall ?? MatchStatus.unknown;
    final message = switch (overall) {
      MatchStatus.match => 'Đã xác minh: thông số khớp tem khách đã chụp.',
      MatchStatus.partial || MatchStatus.mismatch => 'Đã lưu thông số và lý do. CSKH sẽ kiểm tra nếu cần.',
      MatchStatus.unknown => 'Đã lưu thông số thiết bị.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildDeviceVerifyCard() {
    final verified = _deviceVerified;
    final overall = _nameplateOverall;
    final hasCustomerTem = _hasCustomerTem;
    final (String badgeText, Color badgeColor) = !verified
        ? ('Chưa xác minh', Colors.grey.shade600)
        : switch (overall) {
            MatchStatus.match => ('Khớp tem khách', Colors.green.shade700),
            MatchStatus.partial || MatchStatus.mismatch => ('Khác tem khách', Colors.orange.shade800),
            MatchStatus.unknown => (hasCustomerTem ? 'Đã xác minh' : 'Đã lưu (khách chưa chụp tem)', Colors.blue.shade700),
          };
    final String hint;
    if (_canVerifyDevice) {
      hint = verified
          ? 'Có thể chụp lại nếu bạn đã chụp nhầm máy.'
          : 'Chụp tem dán trên máy để xác nhận đúng thiết bị. App lấy GPS ngay khi chụp.';
    } else if (verified) {
      hint = 'Đã ghi nhận thông số tại nhà khách.';
    } else {
      hint = 'Thực hiện sau khi check-in tại nhà khách.';
    }

    return Container(
      key: const Key('device-verify-card'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          Icon(verified ? Icons.verified : Icons.document_scanner_outlined,
              size: 22, color: verified ? badgeColor : Colors.grey.shade600),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Xác minh thiết bị',
                        style: TextStyle(color: Colors.grey.shade800, fontWeight: FontWeight.bold, fontSize: 13)),
                    Container(
                      key: const Key('device-verify-badge'),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(badgeText,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeColor)),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(hint, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
              ],
            ),
          ),
          if (_canVerifyDevice)
            TextButton(
              key: const Key('device-verify-button'),
              onPressed: _verifyDevice,
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), minimumSize: Size.zero),
              child: Text(verified ? 'Chụp lại' : 'Chụp tem',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF00AEEF))),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final estimatedPrice = ((_job['estimatedPrice'] ?? 0) as num).toDouble();
    final customerName = widget.jobData['customerName'] ?? 'Khách hàng';
    final customerAddress = widget.jobData['customerAddress'] ?? 'N/A';
    final serviceType = widget.jobData['serviceType'] ?? 'Dịch vụ';
    final description = widget.jobData['description'] ?? '';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Chi tiết đơn', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF00AEEF),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.chat),
            onPressed: _openChat,
          ),
          IconButton(
            icon: const Icon(Icons.call),
            onPressed: _makePhoneCall,
          ),
        ],
      ),
      // ĐÃ SỬA: trước đây toàn bộ nội dung (banner cọc, thẻ chẩn đoán,
      // thẻ SOP, ảnh đính kèm, thông tin khách, thông tin dịch vụ) nằm
      // trực tiếp trong 1 Column KHÔNG CUỘN ĐƯỢC, cùng cấp với khung
      // slider tiến trình được bọc Expanded ở cuối. Khi các phần phía
      // trên cộng lại cao hơn phần còn lại của màn hình (vd đơn có cả
      // banner đặt lịch + thẻ chẩn đoán + ảnh đính kèm), Column không
      // còn chỗ cho Expanded → Flutter báo lỗi RenderFlex overflow, hiện
      // sọc đen-vàng "BOTTOM OVERFLOWED BY x PIXELS" và cắt mất khung
      // slider. Giờ bọc toàn bộ phần nội dung phía trên trong
      // Expanded + SingleChildScrollView để nó tự cuộn khi dài, còn
      // khung slider tiến trình được giữ cố định chiều cao (SizedBox)
      // ở dưới, luôn hiển thị đủ và không bị tràn.
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
          // ĐÃ THÊM: banner cho đơn ĐẶT LỊCH nhắc thợ về khoản cọc đã giữ
          // và hậu quả nếu hủy sau khi đã nhận — trước đây chỉ có ở màn
          // danh sách "Đơn mới", màn chi tiết này lại không hiển thị gì.
          if (widget.jobData['jobType'] == 'scheduled')
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_outlined, color: Colors.orange.shade700, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Đơn đặt lịch — bạn đã cọc ${formatVnd(widget.jobData['depositAmount'] ?? 0)}. '
                      'Cọc sẽ hoàn lại khi hoàn thành đơn; nếu hủy sau khi đã nhận, bạn sẽ mất cọc.',
                      style: TextStyle(color: Colors.orange.shade800, fontSize: 12, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          // ── Luồng "Chẩn đoán 3 lớp" (Bước 4 & 5) ──
          // [Phase 7] Tem khách (xem trước khi tới) / so sánh với tem thợ + bước xác minh tại chỗ.
          if (currentStatus != JobStatus.cancelled)
            JobNameplatesCard(
              jobId: widget.jobId,
              viewer: NameplateViewer.technician,
              status: currentStatus,
              refreshToken: '${jobNameplateRefreshToken(_job, currentStatus)}|$_plateRev',
              onLoaded: (plates) {
                if (mounted) setState(() => _plates = plates);
              },
            ),
          _buildDeviceVerifyCard(),
          if (_isDiagnosticFlow) _buildDiagnosticFlowCard(),
          _buildSopCard(),
          // Phần thông tin khách hàng
          // KIỂM TRA VÀ HIỂN THỊ ẢNH KHÁCH CHỤP
          if (widget.jobData['imagePath'] != null && widget.jobData['imagePath'].toString().isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Hình ảnh đính kèm:',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () {
                // Tính năng: Bấm vào để phóng to ảnh
                showDialog(
                  context: context,
                  builder: (_) => Dialog(
                    backgroundColor: Colors.transparent,
                    insetPadding: const EdgeInsets.all(8),
                    child: InteractiveViewer( // Cho phép zoom bằng 2 ngón tay
                      clipBehavior: Clip.none,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image(
                          image: smartImageProvider(widget.jobData['imagePath']),
                          fit: BoxFit.contain,
                          // ĐÃ SỬA: trước đây Image trong dialog phóng to
                          // KHÔNG có errorBuilder — khi ảnh lỗi (dữ liệu
                          // hỏng, URL không truy cập được từ thiết bị này...)
                          // Flutter hiện thẳng màn hình lỗi đỏ xấu xí kiểu
                          // "Exception: Invalid image data" thay vì thông
                          // báo thân thiện như ở khung ảnh thu nhỏ bên
                          // ngoài. Giờ xử lý nhất quán ở cả 2 nơi.
                          errorBuilder: (context, error, stackTrace) => Container(
                            width: 260,
                            height: 200,
                            color: Colors.grey[850],
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.broken_image,
                                    color: Colors.grey[400], size: 40),
                                const SizedBox(height: 8),
                                Text('Không thể tải ảnh',
                                    style: TextStyle(color: Colors.grey[300])),
                              ],
                            ),
                          ),
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return const SizedBox(
                              width: 100,
                              height: 100,
                              child: Center(
                                child: CircularProgressIndicator(
                                    color: Color(0xFF00AEEF)),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image(
                  image: smartImageProvider(widget.jobData['imagePath']),
                  width: double.infinity,
                  height: 180, // Chiều cao khung ảnh mặc định
                  fit: BoxFit.cover,
                  // Hiệu ứng load ảnh chuyên nghiệp
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Container(
                      height: 180,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF00AEEF),
                        ),
                      ),
                    );
                  },
                  // Xử lý khi đường dẫn ảnh bị lỗi
                  errorBuilder: (context, error, stackTrace) => Container(
                    height: 150,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.broken_image, color: Colors.grey[400], size: 40),
                        const SizedBox(height: 8),
                        Text('Không thể tải ảnh', style: TextStyle(color: Colors.grey[500])),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 30,
                  backgroundImage: NetworkImage('https://i.pravatar.cc/150?img=1'),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customerName,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.location_on, size: 16, color: Colors.grey[600]),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              customerAddress,
                              style: TextStyle(color: Colors.grey[600]),
                              maxLines: 2,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Dịch vụ
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.build, color: const Color(0xFF00AEEF), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        serviceType,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(description, style: TextStyle(color: Colors.grey[700])),
                ],
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Thu nhập dự kiến:'),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        formatPriceOrNegotiable(estimatedPrice),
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
                ],
              ),
            ),
          ),
          // Khung tiến trình không được chiếm quá ~55% màn hình: máy thấp vẫn còn chỗ cho phần
          // thông tin phía trên, và khung tự cuộn khi có thêm banner/tiền mặt thay vì tràn.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55),
            child: SingleChildScrollView(child: _buildActionPanel()),
          ),
        ],
      ),
    );
  }

  // ── Khung tiến trình + hành động theo trạng thái (máy trạng thái của backend) ──
  Widget _buildActionPanel() {
    final steps = _steps;
    final currentStep = _getStepIndex(currentStatus);
    final terminalBanner = _statusBanner();

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -2))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'TIẾN TRÌNH CÔNG VIỆC',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 1.2, color: Colors.grey),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 72,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final progress = steps.length <= 1 ? 1.0 : currentStep / (steps.length - 1);
                return Stack(
                  children: [
                    Positioned(left: 14, right: 14, top: 13, child: Container(height: 3, color: Colors.grey[300])),
                    Positioned(
                      left: 14,
                      top: 13,
                      child: Container(height: 3, width: (w - 28) * progress, color: const Color(0xFF00AEEF)),
                    ),
                    // Nhãn bước rộng theo khoảng cách giữa 2 chấm (máy hẹp + đơn 7 bước không bị chồng chữ)
                    // và được kẹp trong khung để bước đầu/cuối không bị cắt mép.
                    ...List.generate(steps.length, (index) {
                      final isActive = index <= currentStep && currentStatus != JobStatus.cancelled;
                      final x = 14 + (w - 28) * (steps.length <= 1 ? 0 : index / (steps.length - 1));
                      final slot = steps.length <= 1 ? 64.0 : (w - 28) / (steps.length - 1);
                      final labelW = slot.clamp(36.0, 64.0).toDouble();
                      final labelLeft = (x - labelW / 2).clamp(0.0, math.max(0.0, w - labelW)).toDouble();
                      return [
                        Positioned(
                          left: x - 14,
                          top: 0,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isActive ? const Color(0xFF00AEEF) : Colors.white,
                              border: Border.all(color: isActive ? const Color(0xFF00AEEF) : Colors.grey[400]!, width: 2),
                            ),
                            child: Icon(_getStepIcon(steps[index]), color: isActive ? Colors.white : Colors.grey[400], size: 15),
                          ),
                        ),
                        Positioned(
                          left: labelLeft,
                          top: 34,
                          width: labelW,
                          child: Text(
                            _stepLabels[steps[index]] ?? '',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: labelW < 50 ? 9 : 10,
                              height: 1.15,
                              fontWeight: index == currentStep ? FontWeight.bold : FontWeight.normal,
                              color: isActive ? const Color(0xFF00AEEF) : Colors.grey[600],
                            ),
                          ),
                        ),
                      ];
                    }).expand((e) => e),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          if (terminalBanner != null) terminalBanner,
          // Tiền mặt được quyết toán khi đơn đóng (escrow trừ hoa hồng từ ký quỹ); không còn bước "xác nhận đã thu".
          if (currentStatus == JobStatus.closed && ((_job['cashPortion'] ?? 0) as num) > 0) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(10)),
              child: Text(
                'Tiền mặt thu trực tiếp từ khách: ${formatVnd(_job['cashPortion'])}. '
                'Hoa hồng của đơn đã được trừ từ ký quỹ khi đóng đơn.',
                style: TextStyle(color: Colors.green.shade800, height: 1.4),
              ),
            ),
            const SizedBox(height: 10),
          ],
          _primaryAction(),
          _secondaryActions(),
        ],
      ),
    );
  }

  /// Nút hành động chính: đúng MỘT việc tiếp theo hợp lệ ở trạng thái hiện tại.
  Widget _primaryAction() {
    String? label;
    VoidCallback? onPressed;
    Color color = const Color(0xFF00AEEF);
    final busy = _isUpdating || _isCheckingIn;

    switch (currentStatus) {
      case JobStatus.accepted:
        label = 'XUẤT PHÁT ĐẾN NHÀ KHÁCH';
        onPressed = _departNow;
        break;
      case JobStatus.enRoute:
        label = _isCheckingIn ? 'ĐANG LẤY VỊ TRÍ GPS...' : 'XÁC NHẬN ĐÃ ĐẾN (CHECK-IN GPS)';
        onPressed = _checkInAtSite;
        break;
      case JobStatus.arrivedInspecting:
        if (_isDiagnosticFlow) {
          label = 'LÀM CHECKLIST & GỬI BÁO GIÁ Ở MỤC TRÊN';
        } else {
          label = 'BẮT ĐẦU SỬA CHỮA';
          onPressed = _startRepair;
        }
        break;
      case JobStatus.quotedWaitingApproval:
        label = 'ĐANG CHỜ KHÁCH DUYỆT BÁO GIÁ...';
        break;
      case JobStatus.inProgress:
        label = 'BÁO ĐÃ SỬA XONG';
        color = Colors.green;
        onPressed = _reportCompleted;
        break;
      case JobStatus.completedPendingConfirm:
        label = 'NHẬP MÃ NGHIỆM THU CỦA KHÁCH';
        color = Colors.green;
        onPressed = _enterOtp;
        break;
      case JobStatus.closed:
      case JobStatus.cancelled:
        label = 'QUAY LẠI';
        color = Colors.grey;
        onPressed = () => Navigator.pop(context);
        break;
      case JobStatus.disputed:
        label = 'ĐANG CHỜ BỘ PHẬN HỖ TRỢ XỬ LÝ';
        break;
    }
    if (label == null) return const SizedBox.shrink();

    // Khách mở tranh chấp khi đang chờ nghiệm thu → thợ thấy trạng thái DISPUTED, không thao tác được nữa.
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.grey.shade300,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: busy || onPressed == null ? null : onPressed,
        child: busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : FitText(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _secondaryActions() {
    final canCancel = JobStatus.canCancel(currentStatus) && currentStatus != JobStatus.pending;
    final canDispute = JobStatus.technicianCanDispute(currentStatus);
    if (!canCancel && !canDispute) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          if (canCancel)
            Expanded(
              child: TextButton.icon(
                onPressed: _isUpdating ? null : _cancelJob,
                icon: const Icon(Icons.close, size: 18, color: Colors.red),
                label: const FitText('Hủy đơn', style: TextStyle(color: Colors.red)),
              ),
            ),
          if (canDispute)
            Expanded(
              child: TextButton.icon(
                onPressed: _isUpdating ? null : _openDispute,
                icon: const Icon(Icons.report_problem_outlined, size: 18, color: Color(0xFFD35400)),
                label: const FitText('Báo sự cố', style: TextStyle(color: Color(0xFFD35400))),
              ),
            ),
        ],
      ),
    );
  }

  /// Thông báo cho các trạng thái đặc biệt (chờ nghiệm thu, tranh chấp, đã hủy, đã đóng).
  Widget? _statusBanner() {
    String? text;
    Color color = Colors.blue;
    switch (currentStatus) {
      case JobStatus.completedPendingConfirm:
        text = 'Mời khách kiểm tra và đọc mã nghiệm thu 6 số. Nếu khách không khiếu nại, đơn tự xác nhận sau thời hạn quy định.';
        color = Colors.teal;
        break;
      case JobStatus.disputed:
        text = 'Đơn đang tranh chấp. Tiền được giữ an toàn cho đến khi bộ phận hỗ trợ phân xử.';
        color = const Color(0xFFD35400);
        break;
      case JobStatus.cancelled:
        text = 'Đơn đã hủy${_job['cancelReason'] != null ? ': ${_job['cancelReason']}' : ''}.';
        color = Colors.red;
        break;
      case JobStatus.closed:
        final payout = _job['walletPayout'];
        text = 'Đơn đã hoàn tất.${payout != null && (payout as num) > 0 ? ' Đã cộng ${formatVnd(payout)} vào ví.' : ''}';
        color = Colors.green;
        break;
    }
    if (text == null) return null;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(color: color, fontSize: 12.5, height: 1.4)),
    );
  }

  IconData _getStepIcon(String status) {
    switch (status) {
      case JobStatus.accepted:
        return Icons.check_circle_outline;
      case JobStatus.enRoute:
        return Icons.directions_car;
      case JobStatus.arrivedInspecting:
        return Icons.location_on;
      case JobStatus.quotedWaitingApproval:
        return Icons.request_quote;
      case JobStatus.inProgress:
        return Icons.handyman;
      case JobStatus.completedPendingConfirm:
        return Icons.verified_outlined;
      case JobStatus.closed:
        return Icons.done_all;
      default:
        return Icons.circle;
    }
  }
}
