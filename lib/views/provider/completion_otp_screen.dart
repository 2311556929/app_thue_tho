// lib/views/provider/completion_otp_screen.dart
// ============================================================
// THỢ — NHẬP MÃ NGHIỆM THU để đóng đơn và nhận tiền (Lớp 1: escrow + OTP/QR).
//
// Thợ nhập mã 6 số khách đọc, hoặc quét QR trên máy khách. Backend kiểm mã, kiểm cờ
// gian lận rồi mới giải ngân. Sai quá số lần cho phép → mã bị khóa tạm.
// Trả về `true` khi đơn đã đóng thành công.
// ============================================================
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../services/job_service.dart';
import '../../utils/formatters.dart';

class CompletionOtpScreen extends StatefulWidget {
  final String jobId;
  const CompletionOtpScreen({super.key, required this.jobId});

  @override
  State<CompletionOtpScreen> createState() => _CompletionOtpScreenState();
}

class _CompletionOtpScreenState extends State<CompletionOtpScreen> {
  final _codeController = TextEditingController();
  final _jobService = JobService();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _scanQr() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => _QrScanPage(expectedJobId: widget.jobId)),
    );
    if (code != null && mounted) {
      _codeController.text = code;
      await _submit();
    }
  }

  Future<void> _submit() async {
    final code = _codeController.text.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Mã nghiệm thu gồm đúng 6 chữ số');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final r = await _jobService.confirmOtp(widget.jobId, code);
    if (!mounted) return;
    setState(() => _sending = false);

    if (r.ok) {
      await _showPayout(r.data);
      if (mounted) Navigator.pop(context, true);
      return;
    }

    String message = r.message ?? 'Không xác nhận được mã, vui lòng thử lại';
    if (r.code == 'OTP_INVALID' && r.data['attemptsLeft'] != null) {
      message = 'Mã không đúng. Còn ${r.data['attemptsLeft']} lần thử.';
    }
    if (r.blockedByFraud) {
      message = '${r.message ?? 'Đơn đang được đối soát.'}\nTiền công sẽ được chi trả sau khi bộ phận hỗ trợ xác nhận.';
    }
    setState(() => _error = message);
    if (r.code == 'OTP_LOCKED' || r.blockedByFraud) _codeController.clear();
  }

  Future<void> _showPayout(Map<String, dynamic> data) {
    final payout = data['payout'] ?? 0;
    final commission = data['commission'] ?? 0;
    final cash = data['cashPortion'] ?? 0;
    // Thưởng (+) / phạt (−) tuân thủ SOP áp cùng lúc đóng đơn; netWalletCredit = số thực cộng vào ví.
    final sop = (data['sopAdjustment'] ?? 0) as num;
    final net = (data['netWalletCredit'] ?? payout) as num;
    final sopScore = data['sopScore'];
    final sopWaived = data['sopSanctionWaivedFrom'];
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('✅ Đơn đã hoàn tất'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((payout as num) > 0) Text('Tiền công (đã trừ hoa hồng): ${formatVnd(payout)}'),
            if (sop < 0) Text('Phạt tuân thủ SOP${sopScore != null ? ' (điểm $sopScore/100)' : ''}: −${formatVnd(-sop)}',
                style: TextStyle(color: Colors.red.shade700)),
            if (sop > 0) Text('Thưởng tuân thủ SOP${sopScore != null ? ' (điểm $sopScore/100)' : ''}: +${formatVnd(sop)}',
                style: TextStyle(color: Colors.green.shade700)),
            if (net != 0) Text('Thực nhận vào ví: ${formatVnd(net)}', style: const TextStyle(fontWeight: FontWeight.bold)),
            if (sopWaived == 'penalty') ...[
              const SizedBox(height: 6),
              Text(
                '⚠️ Đơn thiếu ảnh quy trình SOP${sopScore != null ? ' (điểm $sopScore/100)' : ''}. Lần này chỉ nhắc nhở, '
                'chưa trừ tiền — hãy chụp đủ ảnh đồng phục, bạt lót, trước/sau dọn dẹp ở các đơn sau.',
                style: TextStyle(color: Colors.orange.shade800, fontSize: 12),
              ),
            ],
            if ((cash as num) > 0) Text('Tiền mặt thu trực tiếp từ khách: ${formatVnd(cash)}'),
            Text('Hoa hồng sàn: ${formatVnd(commission)}'),
            const SizedBox(height: 8),
            Text('Ký quỹ còn dư (nếu có) đã được hoàn về ví.', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nhập mã nghiệm thu'),
        backgroundColor: const Color(0xFF00AEEF),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Mời khách kiểm tra thiết bị, sau đó đọc mã 6 số trên ứng dụng của khách (hoặc quét mã QR). '
            'Tiền công chỉ được giải ngân khi mã đúng.',
            style: TextStyle(height: 1.4),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _codeController,
            enabled: !_sending,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 34, letterSpacing: 10, fontWeight: FontWeight.bold),
            decoration: const InputDecoration(counterText: '', hintText: '••••••', border: OutlineInputBorder()),
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _sending ? null : _submit,
              child: _sending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const FitText('XÁC NHẬN NGHIỆM THU', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _sending ? null : _scanQr,
            icon: const Icon(Icons.qr_code_scanner),
            label: const FitText('QUÉT MÃ QR TRÊN MÁY KHÁCH'),
          ),
        ],
      ),
    );
  }
}

/// Quét QR nghiệm thu dạng "ATT-OTP:<jobId>:<6 số>". Trả về mã 6 số, hoặc null nếu hủy.
class _QrScanPage extends StatefulWidget {
  final String expectedJobId;
  const _QrScanPage({required this.expectedJobId});

  @override
  State<_QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<_QrScanPage> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  static final _pattern = RegExp(r'^ATT-OTP:([A-Za-z0-9_-]{6,64}):(\d{6})$');
  String? _hint;
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw == null) continue;
      final m = _pattern.firstMatch(raw);
      if (m == null) {
        setState(() => _hint = 'Đây không phải mã nghiệm thu của ứng dụng');
        continue;
      }
      if (m.group(1) != widget.expectedJobId) {
        setState(() => _hint = 'Mã QR thuộc một đơn khác');
        continue;
      }
      _done = true;
      Navigator.pop(context, m.group(2));
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quét mã nghiệm thu')),
      body: Stack(
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
              child: Text(
                _hint ?? 'Hướng camera vào mã QR trên ứng dụng của khách',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
