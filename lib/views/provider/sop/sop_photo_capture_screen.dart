// lib/views/provider/sop/sop_photo_capture_screen.dart
// ============================================================
// TRỤ CỘT 1.1 — SOP Framework: chụp ảnh cho 4 điểm chạm (đồng phục, bạt lót sàn, dọn dẹp trước,
// dọn dẹp sau). Điểm chạm thứ 5 (nghiệm thu) là mã OTP của khách.
//
// LỚP 2 chống gian lận — ảnh CHỈ CHỤP TẠI CHỖ:
//   - Chỉ mở camera (không chọn từ thư viện).
//   - Lấy GPS ngay lúc chụp + thời điểm chụp; server kiểm ảnh chụp trong 10 phút gần nhất, ở đúng
//     địa chỉ khách, không dùng vị trí giả, không trùng ảnh đã nộp, rồi đóng watermark lên ảnh.
// ============================================================
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../../../services/job_service.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class SopPhotoCaptureScreen extends StatefulWidget {
  final String jobId;
  final String sopType; // 'uniform' | 'tarp_before' | 'cleanup_before' | 'cleanup_after'
  final String title;
  final String instruction;

  const SopPhotoCaptureScreen({
    super.key,
    required this.jobId,
    required this.sopType,
    required this.title,
    required this.instruction,
  });

  @override
  State<SopPhotoCaptureScreen> createState() => _SopPhotoCaptureScreenState();
}

class _SopPhotoCaptureScreenState extends State<SopPhotoCaptureScreen> {
  final JobService _jobService = JobService();
  File? _photo;
  Position? _position;
  int? _capturedAt;
  bool _busy = false;
  String? _status;

  static const _errorMessages = {
    'CAPTURE_TOO_OLD': 'Ảnh đã chụp quá 10 phút. Vui lòng chụp lại.',
    'CAPTURE_IN_FUTURE': 'Giờ trên điện thoại không đúng. Hãy bật "Giờ tự động" rồi chụp lại.',
    'GEOFENCE_TOO_FAR': 'Bạn đang ở xa địa chỉ khách. Ảnh SOP phải chụp tại nhà khách.',
    'MOCK_LOCATION': 'Phát hiện vị trí giả lập. Hãy tắt ứng dụng giả vị trí rồi chụp lại.',
    'GPS_ACCURACY_LOW': 'GPS chưa đủ chính xác. Hãy ra gần cửa sổ / nơi thoáng rồi chụp lại.',
    'SOP_PHOTO_REUSED': 'Ảnh này trùng với ảnh đã nộp trước đó. Hãy chụp ảnh mới.',
    'IMAGE_BLANK': 'Ảnh quá tối hoặc trống. Hãy chụp rõ đối tượng.',
    'SOP_PHOTO_NOT_AT_SITE': 'Chỉ nộp ảnh SOP khi đang làm việc tại nhà khách (sau khi check-in).',
  };

  Future<Position> _currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) throw 'Vui lòng bật GPS/Định vị trên điện thoại';
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) throw 'Chưa cấp quyền truy cập vị trí';
    if (permission == LocationPermission.deniedForever) {
      throw 'Quyền vị trí đã bị tắt vĩnh viễn. Hãy bật lại trong Cài đặt của điện thoại.';
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 20)),
    );
  }

  Future<void> _takePhoto() async {
    setState(() => _status = null);
    final image = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 80, maxWidth: 1600);
    if (image == null) return;
    final capturedAt = DateTime.now().millisecondsSinceEpoch;
    setState(() {
      _photo = File(image.path);
      _capturedAt = capturedAt;
      _position = null;
      _busy = true;
      _status = 'Đang lấy vị trí GPS…';
    });
    try {
      final pos = await _currentPosition();
      if (!mounted) return;
      setState(() {
        _position = pos;
        _status = 'Vị trí: sai số ±${pos.accuracy.round()} m';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = e is String ? e : 'Không lấy được vị trí GPS, vui lòng thử lại');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    final photo = _photo;
    final pos = _position;
    final capturedAt = _capturedAt;
    if (photo == null || pos == null || capturedAt == null) return;
    setState(() => _busy = true);
    final bytes = await photo.readAsBytes();
    final result = await _jobService.submitSopPhoto(
      widget.jobId,
      type: widget.sopType,
      imageBase64: base64Encode(bytes),
      capturedAt: capturedAt,
      latitude: pos.latitude,
      longitude: pos.longitude,
      accuracy: pos.accuracy,
      isMocked: pos.isMocked,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    if (result['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ Đã lưu ảnh (có đóng dấu thời gian và vị trí)'), backgroundColor: Colors.green),
      );
      Navigator.pop(context, true);
      return;
    }
    var message = _errorMessages[result['code']] ?? (result['message'] ?? 'Không gửi được ảnh').toString();
    if (result['code'] == 'GEOFENCE_TOO_FAR' && result['distanceM'] != null) {
      message = '$message (cách khoảng ${result['distanceM']} m)';
    }
    setState(() {
      _status = message;
      // Ảnh cũ / trùng / sai vị trí: buộc chụp lại thay vì gửi lại đúng ảnh đó.
      _photo = null;
      _position = null;
      _capturedAt = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _photo != null && _position != null && !_busy;
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 16)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hướng dẫn dài trên máy thấp: giới hạn chiều cao + tự cuộn, nhường chỗ cho khung ảnh.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.25),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    '${widget.instruction}\n\nẢnh phải chụp NGAY tại nhà khách bằng camera. Hệ thống tự đóng dấu thời gian và vị trí lên ảnh.',
                    style: TextStyle(color: Colors.blue.shade900, fontSize: 13, height: 1.4),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: _photo == null
                  ? Center(
                     child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.camera_alt_outlined, size: 56, color: Colors.grey.shade400),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: _busy ? null : _takePhoto,
                            icon: const Icon(Icons.camera_alt, size: 18),
                            label: const Text('Chụp ảnh'),
                            style: ElevatedButton.styleFrom(backgroundColor: _kPrimary, foregroundColor: Colors.white),
                          ),
                        ],
                      ),
                     ),
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.file(_photo!, width: double.infinity, fit: BoxFit.cover),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: _busy ? null : _takePhoto,
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Chụp lại'),
                        ),
                      ],
                    ),
            ),
            if (_status != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _status!,
                  style: TextStyle(color: _position == null && !_busy ? Colors.red.shade700 : Colors.grey.shade700, fontSize: 13),
                ),
              ),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: ready ? _submit : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                ),
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                    : const Text('XÁC NHẬN', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
