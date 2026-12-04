// lib/views/customer/diagnostics/symptom_selection_screen.dart
// ============================================================
// BƯỚC 1 (Lớp 1 - Khách hàng) của luồng "Chẩn đoán 3 lớp":
// Chọn thiết bị + Checklist biểu hiện (icon trực quan) + Ảnh minh
// chứng — giúp khách không am hiểu kỹ thuật vẫn mô tả chính xác vấn
// đề chỉ trong 30-45 giây (theo tài liệu đặc tả UX Flow).
//
// Sau khi khách chọn xong, bấm "Xem chẩn đoán" -> gọi rule engine
// (Bước 2, xem DiagnosisResultScreen) rồi mới tới bước đặt thợ (Bước 3,
// xem PostJobScreen).
// ============================================================
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../models/diagnostic_models.dart';
import '../../../services/diagnostic_service.dart';
import '../../../utils/image_upload_helper.dart';
import '../../../utils/video_upload_helper.dart';
import 'diagnosis_result_screen.dart';

const Color _kPrimary = Color(0xFF00AEEF);
const Color _kBackground = Color(0xFFF9FAFB);

// Danh sách thiết bị — khớp với danh mục dịch vụ ở home_screen.dart
// (_allServices). Các thiết bị CHƯA có checklist triệu chứng cấu hình
// riêng ở backend (diagnosticService.js) vẫn hoạt động bình thường —
// server tự trả về 1 triệu chứng chung "Sự cố khác" làm phương án dự
// phòng (xem getSymptomsForDevice).
const List<String> kDiagnosticDeviceTypes = [
  'Sửa điện',
  'Sửa nước',
  'Sửa điều hòa',
  'Vệ sinh máy lạnh',
  'Sửa tủ lạnh',
  'Sửa máy giặt',
  'Sửa TV',
  'Lò vi sóng',
  'Bình nóng lạnh',
  'Máy lọc nước',
  'Bếp từ',
  'Máy bơm nước',
  'Sửa quạt',
  'Máy hút mùi',
  'Cửa cuốn',
  'Thông tắc cống',
  'Chống thấm',
  'Khoan tường',
  'Vệ sinh nhà',
  'Lắp đặt',
  'Thợ khác',
];

class SymptomSelectionScreen extends StatefulWidget {
  final String? initialDeviceType;
  final bool isScheduling;
  // Trụ cột 3.1 (phần 2): nếu khách đặt sửa TỪ 1 thiết bị đã lưu trong
  // Tủ đồ Gia đình, gắn assetId để gộp lịch sử + tự động cập nhật ngày
  // bảo trì tiếp theo khi đơn hoàn thành (xem homeAssetService.js).
  final String? assetId;

  const SymptomSelectionScreen({super.key, this.initialDeviceType, this.isScheduling = false, this.assetId});

  @override
  State<SymptomSelectionScreen> createState() => _SymptomSelectionScreenState();
}

class _SymptomSelectionScreenState extends State<SymptomSelectionScreen> {
  final DiagnosticService _diagnosticService = DiagnosticService();
  final TextEditingController _brandController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  String? _deviceType;
  List<DiagnosticSymptom> _symptoms = [];
  final Set<String> _selectedCodes = {};
  bool _isLoadingSymptoms = false;
  bool _isSubmitting = false;
  String? _loadError;

  File? _photo;
  File? _video;

  @override
  void initState() {
    super.initState();
    _deviceType = (widget.initialDeviceType != null && kDiagnosticDeviceTypes.contains(widget.initialDeviceType))
        ? widget.initialDeviceType
        : null;
    if (_deviceType != null) _loadSymptoms(_deviceType!);
  }

  @override
  void dispose() {
    _brandController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadSymptoms(String deviceType) async {
    setState(() {
      _isLoadingSymptoms = true;
      _loadError = null;
      _selectedCodes.clear();
      _symptoms = [];
    });
    try {
      final result = await _diagnosticService.getSymptoms(deviceType);
      if (!mounted) return;
      setState(() {
        _symptoms = result.symptoms;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = 'Không tải được checklist triệu chứng: $e');
    } finally {
      if (mounted) setState(() => _isLoadingSymptoms = false);
    }
  }

  Future<void> _pickPhoto() async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Chụp ảnh vị trí lỗi / mã lỗi hiển thị', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _sourceButton(Icons.camera_alt, 'Chụp ảnh mới', () {
                      Navigator.pop(context);
                      _takePhoto(ImageSource.camera);
                    }),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _sourceButton(Icons.photo_library, 'Chọn từ thư viện', () {
                      Navigator.pop(context);
                      _takePhoto(ImageSource.gallery);
                    }),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourceButton(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 92,
        decoration: BoxDecoration(
          color: _kPrimary.withOpacity(0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _kPrimary.withOpacity(0.2)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: _kPrimary, size: 30),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(color: _kPrimary, fontWeight: FontWeight.w600, fontSize: 13), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Future<void> _takePhoto(ImageSource source) async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: source, imageQuality: 70, maxWidth: 1280);
    if (image != null) setState(() { _photo = File(image.path); _video = null; });
  }

  // TRỤ CỘT 2.1: quay video ngắn mô tả sự cố — giới hạn CỨNG 15 giây
  // ngay từ lúc quay (maxDuration) để dung lượng luôn nằm trong ngưỡng
  // cho phép của backend (xem MAX_VIDEO_BYTES ở routes/media.js), thay
  // vì phải nén video phía client (cần thêm thư viện native phức tạp).
  Future<void> _pickVideo() async {
    final picker = ImagePicker();
    final XFile? video = await picker.pickVideo(
      source: ImageSource.camera,
      maxDuration: const Duration(seconds: 15),
    );
    if (video == null) return;
    final file = File(video.path);
    final sizeBytes = await file.length();
    if (sizeBytes > VideoUploadHelper.maxBytes) {
      _showSnack('Video quá lớn (${(sizeBytes / 1024 / 1024).toStringAsFixed(1)}MB). Vui lòng quay clip ngắn hơn.');
      return;
    }
    setState(() { _video = file; _photo = null; });
  }

  Future<void> _continueToDiagnosis() async {
    if (_deviceType == null) {
      _showSnack('Vui lòng chọn thiết bị cần sửa');
      return;
    }
    if (_selectedCodes.isEmpty) {
      _showSnack('Vui lòng chọn ít nhất 1 biểu hiện của thiết bị');
      return;
    }
    if (_photo == null && _video == null) {
      _showSnack('Vui lòng chụp ảnh hoặc quay video ngắn để thợ dễ xác định hơn');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final diagnosis = await _diagnosticService.analyze(
        deviceType: _deviceType!,
        symptomCodes: _selectedCodes.toList(),
      );

      // Upload ảnh/video ngay ở bước này để Bước 3 (đặt thợ) không phải
      // chờ lại, và để khách thấy trước diễn giải chẩn đoán mà không
      // mất minh chứng nếu họ back lại chỉnh sửa triệu chứng.
      final List<String> mediaUrls = [];
      final user = context.read<AuthController>().currentUser;
      if (_photo != null && user != null) {
        try {
          final result = await ImageUploadHelper.upload(file: _photo!, folder: 'job_images', subId: user.id);
          mediaUrls.add(result.url);
        } catch (e) {
          debugPrint('Lỗi upload ảnh minh chứng: $e');
        }
      }
      if (_video != null && user != null) {
        try {
          final result = await VideoUploadHelper.upload(file: _video!, folder: 'diagnosis_videos', subId: user.id);
          mediaUrls.add(result.url);
        } catch (e) {
          debugPrint('Lỗi upload video minh chứng: $e');
          if (mounted) _showSnack('Không thể tải video lên: $e');
        }
      }

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DiagnosisResultScreen(
            deviceType: _deviceType!,
            deviceBrand: _brandController.text.trim().isEmpty ? null : _brandController.text.trim(),
            selectedSymptoms: _symptoms.where((s) => _selectedCodes.contains(s.code)).toList(),
            extraNotes: _notesController.text.trim(),
            mediaUrls: mediaUrls,
            diagnosis: diagnosis,
            isScheduling: widget.isScheduling,
            assetId: widget.assetId,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _showSnack('Không thể phân tích chẩn đoán: $e');
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBackground,
      appBar: AppBar(
        title: const Text('Mô tả sự cố', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 18)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios, color: Colors.white, size: 20), onPressed: () => Navigator.pop(context)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _StepBadge(step: 1, total: 3, label: 'Chọn thiết bị & mô tả biểu hiện'),
            const SizedBox(height: 16),

            _sectionCard(
              title: 'Bạn cần sửa thiết bị gì? *',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    value: _deviceType,
                    decoration: _inputDecoration('Chọn loại thiết bị'),
                    items: kDiagnosticDeviceTypes.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                    onChanged: (value) {
                      setState(() => _deviceType = value);
                      if (value != null) _loadSymptoms(value);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _brandController,
                    decoration: _inputDecoration('Nhãn hiệu / công suất (không bắt buộc)', icon: Icons.label_outline),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (_deviceType != null)
              _sectionCard(
                title: 'Thiết bị đang gặp biểu hiện gì? *',
                subtitle: 'Chọn 1 hoặc nhiều biểu hiện gần đúng nhất',
                child: _buildSymptomChecklist(),
              ),
            if (_deviceType != null) const SizedBox(height: 16),

            _sectionCard(
              title: 'Ảnh hoặc Video minh chứng *',
              subtitle: 'Chọn 1 trong 2: chụp ảnh vị trí lỗi/mã lỗi, hoặc quay video ngắn (tối đa 15 giây)',
              child: _buildMediaPicker(),
            ),
            const SizedBox(height: 16),

            _sectionCard(
              title: 'Ghi chú thêm (không bắt buộc)',
              child: TextField(
                controller: _notesController,
                maxLines: 3,
                decoration: _inputDecoration('Mô tả thêm nếu cần...'),
              ),
            ),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _continueToDiagnosis,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  elevation: 4,
                ),
                child: _isSubmitting
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                    : const Text('XEM CHẨN ĐOÁN SƠ BỘ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Miễn phí — chưa cần đặt thợ ở bước này',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSymptomChecklist() {
    if (_isLoadingSymptoms) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(color: _kPrimary)),
      );
    }
    if (_loadError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(_loadError!, style: const TextStyle(color: Colors.red)),
      );
    }
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: _symptoms.map((s) {
        final selected = _selectedCodes.contains(s.code);
        return GestureDetector(
          onTap: () => setState(() {
            if (selected) {
              _selectedCodes.remove(s.code);
            } else {
              _selectedCodes.add(s.code);
            }
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: selected ? _kPrimary.withOpacity(0.1) : Colors.grey.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? _kPrimary : Colors.grey.shade300, width: selected ? 1.6 : 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(s.icon, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    s.label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? _kPrimary : Colors.grey.shade800,
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.check_circle, color: _kPrimary, size: 16),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMediaPicker() {
    // Đã có ảnh hoặc video -> hiện preview + nút xoá (thay thế cho cả 2 lựa chọn ban đầu)
    if (_photo != null) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.file(_photo!, height: 160, width: double.infinity, fit: BoxFit.cover),
          ),
          _mediaClearButton(() => setState(() => _photo = null)),
        ],
      );
    }
    if (_video != null) {
      return Stack(
        children: [
          Container(
            height: 160,
            width: double.infinity,
            decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(16)),
            child: const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.videocam, color: Colors.white, size: 36),
                  SizedBox(height: 8),
                  Text('Đã quay video minh chứng', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
          _mediaClearButton(() => setState(() => _video = null)),
        ],
      );
    }

    // Chưa chọn gì -> 2 nút chọn 1 trong 2
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: _pickPhoto,
            child: Container(
              height: 130,
              decoration: BoxDecoration(
                color: const Color(0xFFF0F9FF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _kPrimary.withOpacity(0.3), width: 1.5),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_a_photo_outlined, color: _kPrimary, size: 30),
                  const SizedBox(height: 8),
                  const Text('Chụp ảnh', style: TextStyle(color: _kPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: _pickVideo,
            child: Container(
              height: 130,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF0F6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.pink.withOpacity(0.3), width: 1.5),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.videocam_outlined, color: Colors.pink.shade400, size: 30),
                  const SizedBox(height: 8),
                  Text('Quay video (≤15s)', style: TextStyle(color: Colors.pink.shade400, fontWeight: FontWeight.w600, fontSize: 13)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _mediaClearButton(VoidCallback onTap) {
    return Positioned(
      top: 8,
      right: 8,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
          child: const Icon(Icons.close, color: Colors.white, size: 18),
        ),
      ),
    );
  }

  Widget _sectionCard({required String title, String? subtitle, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 20, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Color(0xFF1F2937))),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String hint, {IconData? icon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
      prefixIcon: icon != null ? Icon(icon, color: Colors.grey.shade600, size: 20) : null,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade200)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade200)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _kPrimary, width: 1.5)),
    );
  }
}

class _StepBadge extends StatelessWidget {
  final int step;
  final int total;
  final String label;
  const _StepBadge({required this.step, required this.total, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: _kPrimary, shape: BoxShape.circle),
          child: Text('$step', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Bước $step/$total — $label',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF1F2937)),
          ),
        ),
      ],
    );
  }
}
