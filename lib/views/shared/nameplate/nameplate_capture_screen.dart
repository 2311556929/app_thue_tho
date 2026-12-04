// lib/views/shared/nameplate/nameplate_capture_screen.dart
// ============================================================
// Màn hướng dẫn chụp tem thông số (dùng chung khách + thợ).
// - Hình minh họa khung tem (CustomPaint) + 3 mẹo: chụp thẳng, đủ sáng, không lóa.
// - Khách: "Chụp tem" / "Chọn ảnh có sẵn". Thợ: chỉ "Chụp tem", lấy GPS ngay sau khi chụp.
// - Đang gửi: "Đang đọc tem… thường mất 5–15 giây", khóa nút + chặn quay lại.
// - Đọc xong → NameplateResultSheet. Xác nhận xong → pop(NameplateScanOutcome).
//
// Cách gọi:
//   final outcome = await Navigator.push<NameplateScanOutcome>(context,
//       MaterialPageRoute(builder: (_) => NameplateCaptureScreen(purpose: NameplatePurpose.customerJob)));
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../controllers/nameplate_scan_controller.dart';
import '../../../services/nameplate_scan_service.dart';
import 'nameplate_result_sheet.dart';

class NameplateCaptureScreen extends StatelessWidget {
  const NameplateCaptureScreen({
    super.key,
    required this.purpose,
    this.jobId,
    this.service,
    this.device,
  });

  final NameplatePurpose purpose;
  final String? jobId;

  /// Để test truyền bản giả; mặc định dùng backend thật và camera/GPS thật.
  final NameplateScanService? service;
  final NameplateCaptureDevice? device;

  /// Mở màn quét; trả về kết quả đã xác nhận, null nếu người dùng thoát.
  static Future<NameplateScanOutcome?> open(
    BuildContext context, {
    required NameplatePurpose purpose,
    String? jobId,
    NameplateScanService? service,
    NameplateCaptureDevice? device,
  }) {
    return Navigator.push<NameplateScanOutcome>(
      context,
      MaterialPageRoute(
        builder: (_) => NameplateCaptureScreen(purpose: purpose, jobId: jobId, service: service, device: device),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => NameplateScanController(
        purpose: purpose,
        jobId: jobId,
        service: service,
        device: device,
      ),
      child: const _NameplateCaptureView(),
    );
  }
}

class _NameplateCaptureView extends StatefulWidget {
  const _NameplateCaptureView();

  @override
  State<_NameplateCaptureView> createState() => _NameplateCaptureViewState();
}

class _NameplateCaptureViewState extends State<_NameplateCaptureView> {
  static const _primary = Color(0xFF0088FF);
  late final NameplateScanController _controller = context.read<NameplateScanController>();
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (_controller.status == NameplateScanStatus.result && !_sheetOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openSheet());
    }
  }

  Future<void> _openSheet() async {
    if (!mounted || _sheetOpen || _controller.status != NameplateScanStatus.result) return;
    _sheetOpen = true;
    final action = await NameplateResultSheet.show(context, _controller);
    _sheetOpen = false;
    if (!mounted) return;
    switch (action) {
      case NameplateSheetAction.confirmed:
        Navigator.pop(context, _controller.outcome);
      case NameplateSheetAction.manual:
        _controller.startManual();
      case NameplateSheetAction.rescan:
      case null:
        _controller.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<NameplateScanController>();
    final technician = c.isTechnician;

    return PopScope(
      canPop: !c.busy,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        appBar: AppBar(
          title: Text(technician ? 'Xác minh thiết bị' : 'Quét tem thông số'),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1F2937),
          elevation: 0.5,
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Text(
                technician
                    ? 'Chụp tem dán trên máy để xác nhận đúng thiết bị của khách.'
                    : 'Chụp tem dán trên máy để thợ mang đúng linh kiện.',
                style: const TextStyle(fontSize: 15, color: Color(0xFF374151)),
              ),
              const SizedBox(height: 16),
              const AspectRatio(aspectRatio: 1.6, child: CustomPaint(painter: _NameplateIllustration())),
              const SizedBox(height: 16),
              const _Tip(icon: Icons.crop_free, title: 'Chụp thẳng', text: 'Đưa máy song song với tem, tem chiếm gần hết khung.'),
              const _Tip(icon: Icons.wb_sunny_outlined, title: 'Đủ sáng', text: 'Bật đèn phòng hoặc ra gần cửa sổ.'),
              const _Tip(icon: Icons.flash_off, title: 'Không lóa', text: 'Tắt đèn flash nếu tem bị bóng sáng.'),
              if (technician)
                const _Tip(
                  icon: Icons.location_on_outlined,
                  title: 'Ở nhà khách',
                  text: 'App lấy vị trí GPS ngay sau khi chụp để xác nhận bạn đang ở đúng địa chỉ.',
                ),
              const SizedBox(height: 12),
              _buildStatus(c),
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  key: const Key('nameplate-capture-camera'),
                  onPressed: c.busy ? null : () => c.capture(NameplateSource.camera),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Chụp tem', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _primary.withValues(alpha: 0.5),
                    disabledForegroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              if (c.allowGallery) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    key: const Key('nameplate-capture-gallery'),
                    onPressed: c.busy ? null : () => c.capture(NameplateSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Chọn ảnh có sẵn'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primary,
                      side: const BorderSide(color: _primary),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatus(NameplateScanController c) {
    switch (c.status) {
      case NameplateScanStatus.locating:
        return const _StatusCard(
          key: Key('nameplate-status-locating'),
          loading: true,
          text: 'Đang lấy vị trí GPS…',
        );
      case NameplateScanStatus.uploading:
        return const _StatusCard(
          key: Key('nameplate-status-uploading'),
          loading: true,
          text: 'Đang đọc tem… thường mất 5–15 giây',
        );
      case NameplateScanStatus.error:
        final e = c.error!;
        return Container(
          key: const Key('nameplate-status-error'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3E0),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFFB45309)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(e.message, style: const TextStyle(fontSize: 14, color: Color(0xFF7C4A03))),
                  ),
                ],
              ),
              if (c.canRetryUpload || (e.allowManual && c.allowManualEntry)) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (c.canRetryUpload)
                      OutlinedButton.icon(
                        onPressed: c.retryUpload,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Gửi lại ảnh này'),
                      ),
                    if (e.allowManual && c.allowManualEntry)
                      OutlinedButton.icon(
                        key: const Key('nameplate-manual'),
                        onPressed: c.startManual,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Nhập tay'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({super.key, required this.text, this.loading = false});
  final String text;
  final bool loading;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFE3F2FF),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            if (loading)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF0088FF)),
              ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
          ],
        ),
      );
}

class _Tip extends StatelessWidget {
  const _Tip({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF0088FF).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: const Color(0xFF0088FF)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  Text(text, style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                ],
              ),
            ),
          ],
        ),
      );
}

/// Minh họa: mặt bên máy + tem dán (các dòng Model/Serial/W/V) + 4 góc khung ngắm.
class _NameplateIllustration extends CustomPainter {
  const _NameplateIllustration();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Thân máy.
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.08, h * 0.06, w * 0.84, h * 0.88), const Radius.circular(18));
    canvas.drawRRect(body, Paint()..color = const Color(0xFFE5E7EB));
    canvas.drawRRect(
      body,
      Paint()
        ..color = const Color(0xFFD1D5DB)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Tem.
    final label = Rect.fromLTWH(w * 0.24, h * 0.2, w * 0.52, h * 0.6);
    canvas.drawRRect(RRect.fromRectAndRadius(label, const Radius.circular(6)), Paint()..color = Colors.white);
    canvas.drawRRect(
      RRect.fromRectAndRadius(label, const Radius.circular(6)),
      Paint()
        ..color = const Color(0xFF9CA3AF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final textStyle = TextStyle(
      color: const Color(0xFF374151),
      fontSize: (h * 0.07).clamp(8.0, 14.0),
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
    );
    const lines = ['MODEL: FTKB35XV', 'SERIAL: E0123456', '220-240V  1050W', 'MADE 2022'];
    for (var i = 0; i < lines.length; i++) {
      final tp = TextPainter(
        text: TextSpan(text: lines[i], style: textStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: label.width - 16);
      tp.paint(canvas, Offset(label.left + 10, label.top + 10 + i * (label.height - 20) / lines.length));
    }

    // Khung ngắm 4 góc.
    final frame = label.inflate(w * 0.05);
    final corner = Paint()
      ..color = const Color(0xFF0088FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final len = w * 0.07;
    for (final (Offset p, double dx, double dy) in [
      (frame.topLeft, 1.0, 1.0),
      (frame.topRight, -1.0, 1.0),
      (frame.bottomLeft, 1.0, -1.0),
      (frame.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawLine(p, p + Offset(len * dx, 0), corner);
      canvas.drawLine(p, p + Offset(0, len * dy), corner);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
