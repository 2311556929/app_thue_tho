// lib/views/provider/diagnostics/checklist_screen.dart
// ============================================================
// BƯỚC 4 (Lớp 3 - Thợ) của luồng "Chẩn đoán 3 lớp": Checklist kiểm
// tra tiêu chuẩn tại nhà khách — bắt buộc hoàn thành TRƯỚC KHI được
// phép xuất Báo giá số (Bước 5). Đây là bước "đối chiếu chẩn đoán sơ
// bộ với thực tế" mà tài liệu đặc tả yêu cầu, giúp minh bạch hoá quy
// trình sửa chữa (không còn "thợ tự phán, tự hét giá").
// ============================================================
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../services/job_service.dart';
import '../../../utils/image_upload_helper.dart';
import 'estimate_screen.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class _ChecklistItemInput {
  final String code;
  final String label;
  final String hint;
  final TextEditingController controller = TextEditingController();
  File? photo;
  String? photoUrl;
  bool uploading = false;

  _ChecklistItemInput({required this.code, required this.label, required this.hint});
}

class ChecklistScreen extends StatefulWidget {
  final String jobId;
  final Map<String, dynamic> jobData;

  const ChecklistScreen({super.key, required this.jobId, required this.jobData});

  @override
  State<ChecklistScreen> createState() => _ChecklistScreenState();
}

class _ChecklistScreenState extends State<ChecklistScreen> {
  final JobService _jobService = JobService();
  final TextEditingController _notesController = TextEditingController();
  bool _isSubmitting = false;

  // Checklist tiêu chuẩn — áp dụng chung cho mọi loại thiết bị. Mỗi mục
  // cần thợ ghi lại THÔNG SỐ/KẾT QUẢ ĐO THỰC TẾ (không phải cảm tính)
  // kèm ảnh minh chứng, để khách xem lại được sau này nếu có tranh chấp.
  late final List<_ChecklistItemInput> _items = [
    _ChecklistItemInput(
      code: 'measured_readings',
      label: 'Thông số đo thực tế (dòng điện / áp suất gas / điện áp...)',
      hint: 'VD: Áp suất gas đo được 40psi (chuẩn 60-70psi)',
    ),
    _ChecklistItemInput(
      code: 'suspected_fault',
      label: 'Linh kiện / bộ phận xác định hỏng thực tế',
      hint: 'VD: Board điều khiển bị chập, tụ điện phồng',
    ),
    _ChecklistItemInput(
      code: 'external_condition',
      label: 'Tình trạng bên ngoài (dây điện, ốc vít, vệ sinh...)',
      hint: 'VD: Dây nguồn cũ, lưới lọc bám bụi dày',
    ),
  ];

  @override
  void dispose() {
    _notesController.dispose();
    for (final item in _items) {
      item.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhotoFor(_ChecklistItemInput item) async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.camera, imageQuality: 70, maxWidth: 1280);
    if (image == null) return;
    setState(() {
      item.photo = File(image.path);
      item.uploading = true;
    });
    try {
      final user = context.read<AuthController>().currentUser;
      if (user != null) {
        final result = await ImageUploadHelper.upload(file: item.photo!, folder: 'checklist_photos', subId: user.id);
        item.photoUrl = result.url;
      }
    } catch (e) {
      debugPrint('Lỗi upload ảnh checklist: $e');
    } finally {
      if (mounted) setState(() => item.uploading = false);
    }
  }

  bool get _allFilled => _items.every((i) => i.controller.text.trim().isNotEmpty);

  Future<void> _submit() async {
    if (!_allFilled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng điền đầy đủ tất cả mục kiểm tra')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final payload = _items
        .map((i) => {
              'code': i.code,
              'label': i.label,
              'value': i.controller.text.trim(),
              if (i.photoUrl != null) 'photoUrl': i.photoUrl,
            })
        .toList();

    final result = await _jobService.submitChecklist(widget.jobId, items: payload, notes: _notesController.text.trim());
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (result['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'] ?? 'Không thể gửi checklist')));
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('✅ Đã lưu checklist kiểm tra'), backgroundColor: Colors.green),
    );

    // Sau khi hoàn thành checklist, mời thợ xuất Báo giá số luôn (Bước 5).
    if (!mounted) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EstimateScreen(jobId: widget.jobId, jobData: widget.jobData)),
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text('Checklist kiểm tra tiêu chuẩn', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 16)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFF0F9FF), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.blue.shade200)),
              child: Text(
                'Hoàn thành checklist này TRƯỚC KHI xuất báo giá — đây là căn cứ để khách đối chiếu với chẩn đoán sơ bộ ban đầu.',
                style: TextStyle(color: Colors.blue.shade900, fontSize: 12.5, height: 1.4),
              ),
            ),
            const SizedBox(height: 16),
            ..._items.map(_buildItemCard),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16)]),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Ghi chú thêm (không bắt buộc)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _notesController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Ghi chú khác nếu cần...',
                      filled: true,
                      fillColor: Colors.grey.shade50,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                style: ElevatedButton.styleFrom(backgroundColor: _kPrimary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
                child: _isSubmitting
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                    : const FitText('LƯU CHECKLIST & TIẾP TỤC BÁO GIÁ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemCard(_ChecklistItemInput item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16)]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: Color(0xFF1F2937))),
          const SizedBox(height: 8),
          TextField(
            controller: item.controller,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: item.hint,
              hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 12.5),
              filled: true,
              fillColor: Colors.grey.shade50,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => _pickPhotoFor(item),
                icon: const Icon(Icons.camera_alt_outlined, size: 16, color: _kPrimary),
                label: Text(item.photo == null ? 'Chụp ảnh minh chứng' : 'Chụp lại', style: const TextStyle(color: _kPrimary, fontSize: 12.5)),
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
              ),
              if (item.uploading) ...[
                const SizedBox(width: 8),
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
              if (item.photo != null && !item.uploading) ...[
                const SizedBox(width: 8),
                const Icon(Icons.check_circle, color: Colors.green, size: 16),
              ],
            ],
          ),
          if (item.photo != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(item.photo!, height: 100, width: double.infinity, fit: BoxFit.cover),
            ),
          ],
        ],
      ),
    );
  }
}
