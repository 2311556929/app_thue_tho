// lib/views/shared/completion_code_screen.dart
// ============================================================
// KHÁCH HÀNG — MÃ NGHIỆM THU (Lớp 1 chống gian lận: escrow + OTP/QR).
//
// Khi thợ báo đã sửa xong, khách kiểm tra thiết bị rồi ĐỌC mã 6 số (hoặc cho thợ quét QR).
// Thợ chỉ nhận được tiền khi nhập đúng mã này. Nếu khách không khiếu nại, hệ thống tự
// xác nhận sau thời hạn hiển thị trên màn hình. Có vấn đề → mở tranh chấp, tiền được giữ lại.
// Màn hình tự đóng khi đơn chuyển sang CLOSED (thợ đã nhập đúng mã).
// ============================================================
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../models/job_status.dart';
import '../../services/job_service.dart';
import 'job_action_sheets.dart';

class CompletionCodeScreen extends StatefulWidget {
  final String jobId;
  final String serviceType;

  const CompletionCodeScreen({super.key, required this.jobId, this.serviceType = ''});

  @override
  State<CompletionCodeScreen> createState() => _CompletionCodeScreenState();
}

class _CompletionCodeScreenState extends State<CompletionCodeScreen> {
  final _jobService = JobService();
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _jobSub;
  Timer? _ticker;

  bool _loading = true;
  String? _error;
  String? _code;
  String? _qrPayload;
  DateTime? _expiresAt;
  DateTime? _lockedUntil;
  bool _closedHandled = false;

  @override
  void initState() {
    super.initState();
    _load();
    _jobSub = FirebaseFirestore.instance.collection('jobs').doc(widget.jobId).snapshots().listen(_onJobChanged);
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _jobSub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  DateTime? _fromMs(dynamic v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final r = await _jobService.getCompletionCode(widget.jobId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.ok) {
        _code = r.data['code']?.toString();
        _qrPayload = r.data['qrPayload']?.toString();
        _expiresAt = _fromMs(r.data['expiresAt']);
        _lockedUntil = _fromMs(r.data['lockedUntil']);
      } else {
        _code = null;
        _error = r.message ?? 'Không lấy được mã nghiệm thu';
      }
    });
  }

  void _onJobChanged(DocumentSnapshot<Map<String, dynamic>> snap) {
    final status = JobStatus.normalize(snap.data()?['status']);
    if (status == JobStatus.closed && !_closedHandled) {
      _closedHandled = true;
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
          title: const Text('✅ Nghiệm thu thành công'),
          content: const Text('Thợ đã xác nhận mã. Đơn hàng đã hoàn tất — cảm ơn bạn! Hãy dành chút thời gian đánh giá thợ nhé.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context, true);
              },
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    } else if (status == JobStatus.disputed || status == JobStatus.cancelled) {
      if (mounted) Navigator.pop(context, false);
    }
  }

  String _remaining(DateTime until) {
    final d = until.difference(DateTime.now());
    if (d.isNegative) return 'sắp hết hạn';
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    return h > 0 ? '$h giờ $m phút' : '$m phút';
  }

  Future<void> _openDispute() async {
    final r = await showDisputeSheet(context, jobId: widget.jobId, asTechnician: false);
    if (r != null && mounted) {
      showActionResult(context, r, success: 'Đã gửi yêu cầu xử lý. Tiền của bạn được giữ an toàn.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = _lockedUntil != null && _lockedUntil!.isAfter(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mã nghiệm thu'),
        backgroundColor: const Color(0xFF00AEEF),
        foregroundColor: Colors.white,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              widget.serviceType.isEmpty ? 'Thợ báo đã hoàn thành công việc' : 'Thợ báo đã hoàn thành: ${widget.serviceType}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Hãy KIỂM TRA thiết bị trước. Chỉ đọc mã (hoặc cho thợ quét QR) khi bạn hài lòng — '
              'thợ chỉ nhận tiền sau khi nhập đúng mã này.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700, height: 1.4),
            ),
            const SizedBox(height: 24),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
            else if (_code == null)
              Column(
                children: [
                  Icon(Icons.error_outline, color: Colors.red.shade400, size: 48),
                  const SizedBox(height: 8),
                  Text(_error ?? 'Không có mã', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Thử lại')),
                ],
              )
            else ...[
              Container(
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF00AEEF)),
                ),
                child: FitText(
                  '${_code!.substring(0, 3)} ${_code!.substring(3)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold, letterSpacing: 8, color: Color(0xFF0369A1)),
                ),
              ),
              const SizedBox(height: 20),
              if (_qrPayload != null)
                Center(
                  child: Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(12),
                    child: QrImageView(data: _qrPayload!, version: QrVersions.auto, size: 200, backgroundColor: Colors.white),
                  ),
                ),
              const SizedBox(height: 16),
              if (locked)
                Text(
                  'Thợ đã nhập sai nhiều lần — mã tạm khóa thêm ${_remaining(_lockedUntil!)}.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.orange.shade800),
                ),
              if (_expiresAt != null)
                Text(
                  'Nếu bạn không khiếu nại, đơn sẽ tự xác nhận hoàn tất sau ${_remaining(_expiresAt!)}.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                ),
            ],
            const SizedBox(height: 28),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFD35400), padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: _openDispute,
              icon: const Icon(Icons.report_problem_outlined),
              label: const Text('Thiết bị chưa ổn? Báo sự cố / mở tranh chấp', textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
