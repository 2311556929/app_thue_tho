// lib/views/provider/diagnostics/estimate_screen.dart
// ============================================================
// BƯỚC 5 (Lớp 3 - Thợ) của luồng "Chẩn đoán 3 lớp": xuất "Báo giá
// số" (Digital Estimate). Giá LẤY TỪ danh mục vật tư/công chuẩn của
// hệ thống (GET /api/diagnostics/parts) — thợ chỉ được TÍCH CHỌN,
// không được tự nhập giá tay, đúng tinh thần "minh bạch giá, chống
// hét giá" của tài liệu đặc tả. Sau khi gửi, khách sẽ nhận thông báo
// để duyệt/từ chối (Kịch bản A/B).
// ============================================================
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';

import '../../../models/diagnostic_models.dart';
import '../../../services/diagnostic_service.dart';
import '../../../services/job_service.dart';
import '../../../services/nameplate_scan_service.dart';
import '../../../utils/formatters.dart';
import '../../../utils/video_upload_helper.dart';
import '../../shared/nameplate/nameplate_cards.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class EstimateScreen extends StatefulWidget {
  final String jobId;
  final Map<String, dynamic> jobData;

  const EstimateScreen({super.key, required this.jobId, required this.jobData});

  @override
  State<EstimateScreen> createState() => _EstimateScreenState();
}

class _EstimateScreenState extends State<EstimateScreen> {
  final DiagnosticService _diagnosticService = DiagnosticService();
  final JobService _jobService = JobService();

  List<PartCatalogItem> _parts = [];
  final Set<String> _selectedCodes = {};
  int _warrantyMonths = 3;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _loadError;
  bool _submitted = false;

  String get _deviceType => (widget.jobData['deviceType'] as String?) ?? (widget.jobData['serviceType'] as String? ?? '');

  // ── Trụ cột 1.1 (SOP điểm chạm #4): nếu tổng báo giá VƯỢT khoảng giá
  // dự kiến ban đầu (Bước 2 chẩn đoán), bắt buộc thợ quay clip bằng
  // chứng giải thích lý do phát sinh, trước khi được gửi báo giá cho
  // khách — khớp CHÍNH XÁC quy tắc requiresIncidentClip() phía backend
  // (sopService.js) để không bị chặn khi hoàn thành đơn về sau.
  double? get _priceMax {
    final diagnosis = widget.jobData['diagnosis'];
    if (diagnosis is Map && diagnosis['priceMax'] != null) {
      return (diagnosis['priceMax'] as num).toDouble();
    }
    return null;
  }

  bool get _incidentClipRequired => _priceMax != null && _total > _priceMax!;

  File? _incidentClip;
  bool _isUploadingClip = false;

  /// [Phase 7] Tem của đơn qua API (doc đơn chỉ còn `nameplateSummary`, không serial / năm sản xuất).
  JobNameplates? _plates;

  @override
  void initState() {
    super.initState();
    _loadParts();
    _loadNameplates();
  }

  /// Không chặn báo giá: lỗi thì thẻ dùng tóm tắt trên doc đơn.
  Future<void> _loadNameplates() async {
    try {
      final plates = await NameplateScanService().jobNameplates(widget.jobId);
      if (mounted) setState(() => _plates = plates);
    } catch (e) {
      debugPrint('Không tải được tem của đơn: $e');
    }
  }

  Future<void> _loadParts() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final parts = await _diagnosticService.getParts(_deviceType);
      if (!mounted) return;
      setState(() => _parts = parts);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = 'Không tải được danh mục vật tư/công: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  double get _total => _parts.where((p) => _selectedCodes.contains(p.code)).fold(0.0, (sum, p) => sum + p.price);

  Future<void> _pickIncidentClip() async {
    final picker = ImagePicker();
    final XFile? video = await picker.pickVideo(source: ImageSource.camera, maxDuration: const Duration(seconds: 15));
    if (video == null) return;
    final file = File(video.path);
    final sizeBytes = await file.length();
    if (sizeBytes > VideoUploadHelper.maxBytes) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Video quá lớn (${(sizeBytes / 1024 / 1024).toStringAsFixed(1)}MB). Vui lòng quay clip ngắn hơn.')),
      );
      return;
    }
    setState(() => _incidentClip = file);
  }

  Future<void> _submit() async {
    if (_selectedCodes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn ít nhất 1 hạng mục công/vật tư')),
      );
      return;
    }
    if (_incidentClipRequired && _incidentClip == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Báo giá vượt khoảng giá dự kiến ban đầu — vui lòng quay clip bằng chứng giải thích lý do phát sinh')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    // Ghi nhận clip bằng chứng TRƯỚC (nếu có) — kể cả khi bước gửi báo
    // giá bên dưới lỗi/mất mạng giữa chừng, clip vẫn đã được lưu vào
    // đơn, không phải quay/upload lại từ đầu.
    if (_incidentClip != null) {
      setState(() => _isUploadingClip = true);
      try {
        final uploadResult = await VideoUploadHelper.upload(file: _incidentClip!, folder: 'incident_clips', subId: widget.jobId);
        final clipResult = await _jobService.submitSopIncidentClip(widget.jobId, clipUrl: uploadResult.url);
        if (clipResult['success'] != true) {
          throw clipResult['message'] ?? 'Không thể lưu clip bằng chứng';
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _isUploadingClip = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi tải clip bằng chứng: $e')));
        return;
      }
      if (mounted) setState(() => _isUploadingClip = false);
    }

    final result = await _jobService.submitEstimate(
      widget.jobId,
      partCodes: _selectedCodes.toList(),
      warrantyMonths: _warrantyMonths,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (result['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'] ?? 'Không thể gửi báo giá')));
      return;
    }

    setState(() => _submitted = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text('Xuất báo giá số', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 17)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
      ),
      body: _submitted ? _buildSubmittedState() : _buildForm(),
    );
  }

  Widget _buildSubmittedState() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.hourglass_top_rounded, color: _kPrimary, size: 64),
          const SizedBox(height: 20),
          const Text('Đã gửi báo giá tới khách hàng', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17), textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Text(
            'Tổng: ${formatVnd(_total)} — đang chờ khách duyệt.\nBạn sẽ nhận được thông báo ngay khi khách phản hồi.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5, height: 1.5),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: _kPrimary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))),
              child: const FitText('Về màn hình đơn hàng', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  /// [Phase 7] Thẻ thông số thu gọn: ưu tiên tem thợ chụp tại chỗ, không có thì tem khách.
  Widget? _nameplateCard() {
    final technician = _plates?.technician?.fields ?? NameplateFields.fromJson(widget.jobData['providerNameplate']);
    final customer = _plates?.customer?.fields ??
        [widget.jobData['nameplate'], widget.jobData['nameplateSummary']]
            .map(NameplateFields.fromJson)
            .firstWhere((f) => !f.isEmpty, orElse: () => const NameplateFields());
    final fields = technician.isEmpty ? customer : technician;
    if (fields.isEmpty) return null;
    final source = technician.isEmpty ? 'Tem khách chụp' : 'Tem bạn chụp tại chỗ';
    return Container(
      key: const Key('estimate-nameplate'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: const Icon(Icons.memory_outlined, color: _kPrimary),
          title: Text(
            fields.summary.isNotEmpty ? fields.summary : (fields.deviceType ?? 'Thông số thiết bị'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          subtitle: Text('$source · chọn linh kiện đúng model', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          children: [NameplateDetailsCard(fields: fields)],
        ),
      ),
    );
  }

  Widget _buildForm() {
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _kPrimary));
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_loadError!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _loadParts, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_nameplateCard() case final card?) ...[card, const SizedBox(height: 12)],
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFF0F9FF), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.blue.shade200)),
                child: Text(
                  'Giá được lấy từ bảng niêm yết của hệ thống — chọn đúng hạng mục thực tế đã/sẽ thực hiện. Khách sẽ thấy chính xác các mục này.',
                  style: TextStyle(color: Colors.blue.shade900, fontSize: 12.5, height: 1.4),
                ),
              ),
              const SizedBox(height: 16),
              if (_parts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Thiết bị "$_deviceType" chưa có danh mục vật tư/công cấu hình. '
                    'Vui lòng liên hệ quản trị viên để thêm, hoặc thương lượng trực tiếp với khách ngoài hệ thống.',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.5),
                  ),
                ),
              ..._parts.map(_buildPartTile),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16)]),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Thời gian bảo hành', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [1, 3, 6, 12].map((m) {
                        final selected = _warrantyMonths == m;
                        return ChoiceChip(
                          label: Text('$m tháng'),
                          selected: selected,
                          selectedColor: _kPrimary.withOpacity(0.15),
                          labelStyle: TextStyle(color: selected ? _kPrimary : Colors.grey.shade700, fontWeight: selected ? FontWeight.w700 : FontWeight.w400),
                          onSelected: (_) => setState(() => _warrantyMonths = m),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              if (_incidentClipRequired) ...[
                const SizedBox(height: 16),
                _buildIncidentClipSection(),
              ],
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, -2))]),
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Tổng cộng', style: TextStyle(fontSize: 14, color: Colors.grey)),
                    const SizedBox(width: 12),
                    Flexible(child: FitText(formatVnd(_total), alignment: Alignment.centerRight, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _kPrimary))),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: (_isSubmitting || (_incidentClipRequired && _incidentClip == null)) ? null : _submit,
                    style: ElevatedButton.styleFrom(backgroundColor: _kPrimary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))),
                    child: _isSubmitting
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                        : const FitText('GỬI BÁO GIÁ CHO KHÁCH', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIncidentClipSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.orange.shade300, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange.shade800, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Báo giá vượt khoảng dự kiến ban đầu (${formatVnd(_priceMax!)})',
                  style: TextStyle(color: Colors.orange.shade900, fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Vui lòng quay clip ngắn (≤15s) giải thích lý do phát sinh thêm chi phí — bắt buộc theo quy trình SOP để khách hàng yên tâm và làm bằng chứng nếu có tranh chấp.',
            style: TextStyle(color: Colors.orange.shade800, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 12),
          if (_incidentClip == null)
            OutlinedButton.icon(
              onPressed: _isUploadingClip ? null : _pickIncidentClip,
              icon: const Icon(Icons.videocam_outlined, size: 18),
              label: const Text('Quay clip bằng chứng'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.orange.shade800, side: BorderSide(color: Colors.orange.shade400)),
            )
          else
            Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green.shade600, size: 18),
                const SizedBox(width: 6),
                const Expanded(child: Text('Đã quay clip bằng chứng', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5))),
                TextButton(onPressed: _isUploadingClip ? null : _pickIncidentClip, child: const Text('Quay lại')),
              ],
            ),
          if (_isUploadingClip) ...[
            const SizedBox(height: 8),
            Row(
              children: const [
                SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 8),
                Expanded(child: Text('Đang tải clip lên...', style: TextStyle(fontSize: 12))),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPartTile(PartCatalogItem part) {
    final selected = _selectedCodes.contains(part.code);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? _kPrimary : Colors.grey.shade200, width: selected ? 1.4 : 1),
      ),
      child: CheckboxListTile(
        value: selected,
        onChanged: (v) => setState(() {
          if (v == true) {
            _selectedCodes.add(part.code);
          } else {
            _selectedCodes.remove(part.code);
          }
        }),
        activeColor: _kPrimary,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(part.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
        subtitle: Text(part.isLabor ? 'Tiền công' : 'Vật tư thay thế', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
        secondary: Text(formatVnd(part.price), style: const TextStyle(fontWeight: FontWeight.bold, color: _kPrimary, fontSize: 13.5)),
      ),
    );
  }
}
