// lib/views/provider/kyc/kyc_screen.dart
// ============================================================
// MÀN NỘP HỒ SƠ XÁC MINH DANH TÍNH (KYC) CỦA THỢ — Phase 6B.
//   - Chụp bằng camera (không chọn từ thư viện): mặt trước CCCD, mặt sau CCCD, ảnh chân dung cầm CCCD
//     (camera trước), tối đa 3 ảnh chứng chỉ nghề (không bắt buộc). Mỗi ảnh được tải lên ngay sau khi
//     chụp để báo lỗi sớm (mờ, tối, quá nhỏ…).
//   - Nhập họ tên, số CCCD, ngày sinh đúng như trên thẻ. App kiểm trước số CCCD khớp năm sinh; server
//     kiểm lại và chỉ lưu 4 số cuối + mã băm của số CCCD.
//   - Trạng thái: chưa nộp → chờ duyệt → đã duyệt (nhận đơn được) / bị từ chối (xem lý do, nộp lại).
// ============================================================
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../services/api_service.dart';
import '../../../services/kyc_service.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class _DocSlot {
  final String type;
  final String title;
  final String hint;
  final bool frontCamera;
  File? file;
  String? documentId;
  String? error;
  bool uploading = false;

  _DocSlot(this.type, this.title, this.hint, {this.frontCamera = false});

  void reset() {
    file = null;
    documentId = null;
    error = null;
    uploading = false;
  }
}

class KycScreen extends StatefulWidget {
  const KycScreen({super.key});

  @override
  State<KycScreen> createState() => _KycScreenState();
}

class _KycScreenState extends State<KycScreen> {
  final KycService _kyc = KycService();
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  DateTime? _dob;

  KycStatus? _status;
  String? _loadError;
  bool _submitting = false;

  final List<_DocSlot> _required = [
    _DocSlot('id_front', 'Mặt trước CCCD', 'Đặt thẻ trên nền phẳng, chụp rõ đủ 4 góc, không lóa'),
    _DocSlot('id_back', 'Mặt sau CCCD', 'Chụp rõ mã QR và ngày cấp'),
    _DocSlot('selfie', 'Ảnh chân dung cầm CCCD', 'Cầm thẻ cạnh mặt, nhìn thẳng camera, không đeo kính râm/khẩu trang',
        frontCamera: true),
  ];
  final List<_DocSlot> _certificates = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _idCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final status = await _kyc.getStatus();
      if (!mounted) return;
      setState(() => _status = status);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
    }
  }

  Future<void> _capture(_DocSlot slot) async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: slot.frontCamera ? CameraDevice.front : CameraDevice.rear,
      imageQuality: 85,
      maxWidth: 2000,
    );
    if (image == null) return;
    final capturedAt = DateTime.now().millisecondsSinceEpoch;
    setState(() {
      slot.file = File(image.path);
      slot.documentId = null;
      slot.error = null;
      slot.uploading = true;
    });
    final result = await _kyc.uploadDocument(type: slot.type, file: slot.file!, capturedAt: capturedAt);
    if (!mounted) return;
    setState(() {
      slot.uploading = false;
      if (result.ok) {
        slot.documentId = result.documentId;
      } else {
        slot.error = result.message;
      }
    });
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 25, 1, 1),
      firstDate: DateTime(now.year - 80),
      lastDate: DateTime(now.year - 18, now.month, now.day),
      helpText: 'Ngày sinh (như trên CCCD)',
    );
    if (picked != null) setState(() => _dob = picked);
  }

  String? _validateName(String? v) {
    final name = (v ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.length < 4 || !name.contains(' ')) return 'Nhập đầy đủ họ và tên như trên CCCD';
    if (RegExp(r'\d').hasMatch(name)) return 'Họ tên không chứa chữ số';
    return null;
  }

  String? _validateId(String? v) {
    final id = (v ?? '').replaceAll(RegExp(r'[\s.\-]'), '');
    if (!RegExp(r'^\d{12}$').hasMatch(id) && !RegExp(r'^\d{9}$').hasMatch(id)) {
      return 'Số CCCD gồm 12 chữ số (CMND cũ: 9 chữ số)';
    }
    final year = KycService.birthYearFromCccd(id);
    if (year != null && _dob != null && year != _dob!.year) {
      return 'Số CCCD mã hóa năm sinh $year, khác ngày sinh đã chọn';
    }
    return null;
  }

  bool get _docsReady =>
      _required.every((s) => s.documentId != null) &&
      !_required.any((s) => s.uploading) &&
      !_certificates.any((s) => s.uploading);

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_dob == null) {
      _snack('Vui lòng chọn ngày sinh');
      return;
    }
    if (!_docsReady) {
      _snack('Vui lòng chụp đủ 3 ảnh bắt buộc');
      return;
    }
    setState(() => _submitting = true);
    final error = await _kyc.submit(
      fullName: _nameCtrl.text.trim(),
      idNumber: _idCtrl.text,
      dateOfBirth: DateFormat('yyyy-MM-dd').format(_dob!),
      idFront: _required[0].documentId!,
      idBack: _required[1].documentId!,
      selfie: _required[2].documentId!,
      certificates: _certificates.where((c) => c.documentId != null).map((c) => c.documentId!).toList(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error == null) {
      _snack('Đã nộp hồ sơ. Admin sẽ duyệt sớm.', success: true);
      await _load();
      return;
    }
    // Ảnh không còn hợp lệ / trùng mặt trước → xóa đúng ô đó để chụp lại.
    final nested = error.details['details'];
    final field = (nested is Map ? nested['field'] : null)?.toString();
    if (field != null) {
      setState(() {
        for (final slot in _required) {
          if (slot.type == field) {
            slot.reset();
            slot.error = KycService.messageFor(error);
          }
        }
        final m = RegExp(r'^certificates\[(\d+)\]$').firstMatch(field);
        if (m != null) {
          final submitted = _certificates.where((c) => c.documentId != null).toList();
          final i = int.parse(m.group(1)!);
          if (i < submitted.length) {
            submitted[i].reset();
            submitted[i].error = KycService.messageFor(error);
          }
        }
      });
    }
    _snack(KycService.messageFor(error));
  }

  void _snack(String msg, {bool success = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: success ? Colors.green : Colors.red.shade700,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text('Xác minh danh tính', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        backgroundColor: _kPrimary,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_loadError!, textAlign: TextAlign.center, style: TextStyle(color: Colors.red.shade700)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
          ]),
        ),
      );
    }
    final status = _status;
    if (status == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _statusCard(status),
          if (status.canSubmit) ...[
            const SizedBox(height: 16),
            _form(status),
          ],
        ],
      ),
    );
  }

  Widget _statusCard(KycStatus s) {
    late final Color color;
    late final IconData icon;
    late final String title;
    late final String body;
    switch (s.status) {
      case 'APPROVED':
        color = Colors.green;
        icon = Icons.verified;
        title = 'Đã xác minh';
        body = 'Hồ sơ của bạn đã được duyệt. Bạn có thể nhận đơn.';
        break;
      case 'PENDING':
        color = Colors.orange;
        icon = Icons.hourglass_top;
        title = 'Đang chờ duyệt';
        body = 'Hồ sơ của ${s.fullName ?? 'bạn'} (CCCD …${s.idNumberLast4 ?? ''}) đã được gửi'
            '${s.submittedAt != null ? ' lúc ${DateFormat('HH:mm dd/MM/yyyy').format(DateTime.fromMillisecondsSinceEpoch(s.submittedAt!))}' : ''}. '
            'Bạn sẽ nhận thông báo khi có kết quả.';
        break;
      case 'REJECTED':
        color = Colors.red;
        icon = Icons.error_outline;
        title = 'Hồ sơ chưa được duyệt';
        body = 'Lý do: ${s.rejectReason ?? 'không rõ'}.\nVui lòng chụp lại và nộp hồ sơ mới bên dưới.';
        break;
      default:
        color = _kPrimary;
        icon = Icons.badge_outlined;
        title = 'Chưa xác minh';
        body = 'Để nhận đơn, bạn cần nộp ảnh CCCD và ảnh chân dung. Ảnh chỉ bạn và bộ phận duyệt hồ sơ xem được.';
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 16)),
            const SizedBox(height: 4),
            Text(body, style: const TextStyle(fontSize: 13, height: 1.4)),
          ]),
        ),
      ]),
    );
  }

  Widget _form(KycStatus s) {
    return Form(
      key: _formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('1. Thông tin trên CCCD', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        TextFormField(
          controller: _nameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Họ và tên', border: OutlineInputBorder()),
          validator: _validateName,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _idCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Số CCCD (12 số)', border: OutlineInputBorder()),
          validator: _validateId,
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: _pickDob,
          child: InputDecorator(
            decoration: const InputDecoration(labelText: 'Ngày sinh', border: OutlineInputBorder()),
            child: Text(_dob == null ? 'Chọn ngày sinh' : DateFormat('dd/MM/yyyy').format(_dob!),
                style: TextStyle(color: _dob == null ? Colors.grey : Colors.black87)),
          ),
        ),
        const SizedBox(height: 20),
        const Text('2. Ảnh giấy tờ (chụp bằng camera)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        ..._required.map(_slotTile),
        const SizedBox(height: 12),
        Text('Chứng chỉ nghề (không bắt buộc, tối đa ${s.maxCertificates})',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        ..._certificates.map(_slotTile),
        if (_certificates.length < s.maxCertificates)
          OutlinedButton.icon(
            onPressed: _submitting
                ? null
                : () {
                    final slot = _DocSlot('certificate', 'Chứng chỉ ${_certificates.length + 1}', 'Chụp rõ tên và nội dung chứng chỉ');
                    setState(() => _certificates.add(slot));
                    _capture(slot);
                  },
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Thêm chứng chỉ'),
          ),
        const SizedBox(height: 24),
        SizedBox(
          height: 52,
          child: ElevatedButton(
            onPressed: _submitting || !_docsReady ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: _kPrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
            ),
            child: _submitting
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                : const Text('NỘP HỒ SƠ', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Hệ thống không lưu số CCCD đầy đủ — chỉ 4 số cuối để đối chiếu. Ảnh giấy tờ chỉ bạn và bộ phận duyệt hồ sơ xem được.',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
      ]),
    );
  }

  Widget _slotTile(_DocSlot slot) {
    Widget trailing;
    if (slot.uploading) {
      trailing = const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5));
    } else if (slot.documentId != null) {
      trailing = const Icon(Icons.check_circle, color: Colors.green);
    } else {
      trailing = const Icon(Icons.camera_alt_outlined, color: _kPrimary);
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: slot.error != null ? Colors.red.shade300 : Colors.grey.shade300),
      ),
      child: ListTile(
        onTap: slot.uploading || _submitting ? null : () => _capture(slot),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: slot.file != null
              ? Image.file(slot.file!, width: 56, height: 56, fit: BoxFit.cover)
              : Container(width: 56, height: 56, color: Colors.grey.shade200, child: const Icon(Icons.image_outlined, color: Colors.grey)),
        ),
        title: Text(slot.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          slot.error ?? (slot.documentId != null ? 'Đã tải lên — chạm để chụp lại' : slot.hint),
          style: TextStyle(fontSize: 12, color: slot.error != null ? Colors.red.shade700 : Colors.grey.shade700),
        ),
        trailing: trailing,
      ),
    );
  }
}
