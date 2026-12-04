// lib/views/shared/job_action_sheets.dart
// ============================================================
// Hộp thoại dùng chung cho khách và thợ: HỦY ĐƠN và MỞ TRANH CHẤP.
// Gọi backend qua JobService; trả về ActionResult để màn hình cập nhật lại trạng thái.
//
//  - Hủy: chỉ được khi đơn chưa vào sửa chữa. Đang sửa/chờ nghiệm thu → backend trả
//    CANCEL_REQUIRES_DISPUTE, hộp thoại tự gợi ý chuyển sang mở tranh chấp.
//  - Tranh chấp: tiền đang giữ được ĐÓNG BĂNG, Admin xem bằng chứng và phân xử.
// ============================================================
import 'package:flutter/material.dart';

import '../../services/job_service.dart';

class _Reason {
  final String code;
  final String label;
  const _Reason(this.code, this.label);
}

const _customerDisputeReasons = [
  _Reason('POOR_QUALITY', 'Sửa chưa xong / thiết bị vẫn lỗi'),
  _Reason('PRICE_DISPUTE', 'Giá khác với báo giá đã duyệt'),
  _Reason('PROPERTY_DAMAGE', 'Thợ làm hư hỏng tài sản'),
  _Reason('OFF_PLATFORM_REQUEST', 'Thợ đòi giao dịch ngoài ứng dụng'),
  _Reason('OTHER', 'Lý do khác'),
];

const _technicianDisputeReasons = [
  _Reason('CUSTOMER_ABSENT', 'Khách vắng nhà / không liên lạc được'),
  _Reason('PRICE_DISPUTE', 'Khách không đồng ý chi phí đã thỏa thuận'),
  _Reason('UNSAFE_SITE', 'Hiện trường không an toàn để làm việc'),
  _Reason('OTHER', 'Lý do khác'),
];

/// Mở tranh chấp. Trả ActionResult (null nếu người dùng đóng hộp thoại).
Future<ActionResult?> showDisputeSheet(
  BuildContext context, {
  required String jobId,
  required bool asTechnician,
}) {
  return showModalBottomSheet<ActionResult>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _DisputeSheet(jobId: jobId, reasons: asTechnician ? _technicianDisputeReasons : _customerDisputeReasons),
  );
}

class _DisputeSheet extends StatefulWidget {
  final String jobId;
  final List<_Reason> reasons;
  const _DisputeSheet({required this.jobId, required this.reasons});

  @override
  State<_DisputeSheet> createState() => _DisputeSheetState();
}

class _DisputeSheetState extends State<_DisputeSheet> {
  final _description = TextEditingController();
  String? _reasonCode;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_reasonCode == null) {
      setState(() => _error = 'Vui lòng chọn lý do');
      return;
    }
    if (_reasonCode == 'OTHER' && _description.text.trim().length < 10) {
      setState(() => _error = 'Vui lòng mô tả vấn đề (ít nhất 10 ký tự)');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final result = await JobService().openDispute(widget.jobId, reasonCode: _reasonCode!, description: _description.text.trim());
    if (!mounted) return;
    if (result.ok) {
      Navigator.pop(context, result);
    } else {
      setState(() {
        _sending = false;
        _error = result.message ?? 'Không mở được tranh chấp, vui lòng thử lại';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Báo cáo sự cố / Mở tranh chấp', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(
              'Tiền của đơn sẽ được giữ an toàn (đóng băng) cho đến khi bộ phận hỗ trợ xem bằng chứng '
              '(ảnh, vị trí GPS, lịch sử báo giá) và đưa ra quyết định.',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            ...widget.reasons.map((r) => RadioListTile<String>(
                  value: r.code,
                  groupValue: _reasonCode,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.label),
                  onChanged: _sending ? null : (v) => setState(() => _reasonCode = v),
                )),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              maxLines: 3,
              maxLength: 1000,
              enabled: !_sending,
              decoration: const InputDecoration(
                labelText: 'Mô tả chi tiết',
                hintText: 'Điều gì đã xảy ra?',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD35400),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _sending ? null : _submit,
                child: _sending
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('GỬI YÊU CẦU XỬ LÝ', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hủy đơn kèm lý do. Nếu backend yêu cầu mở tranh chấp, hỏi người dùng và mở luôn.
/// Trả ActionResult của thao tác cuối cùng (null nếu người dùng bỏ qua).
Future<ActionResult?> showCancelJobDialog(
  BuildContext context, {
  required String jobId,
  required bool asTechnician,
  String? warning,
}) async {
  final reasonController = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
      title: const Text('Hủy đơn hàng?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (warning != null) ...[
            Text(warning, style: TextStyle(color: Colors.orange.shade800, fontSize: 13, height: 1.4)),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: reasonController,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'Lý do hủy', border: OutlineInputBorder()),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Không')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Hủy đơn', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
  final reason = reasonController.text.trim();
  reasonController.dispose();
  if (confirmed != true || !context.mounted) return null;

  final result = await JobService().cancelJobWithReason(jobId, reason: reason);
  if (!context.mounted) return result;

  if (!result.ok && result.code == 'CANCEL_REQUIRES_DISPUTE') {
    final openDispute = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('Không thể hủy trực tiếp'),
        content: Text(result.message ?? 'Đơn đang được thực hiện. Hãy mở tranh chấp để bộ phận hỗ trợ xử lý.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Mở tranh chấp')),
        ],
      ),
    );
    if (openDispute == true && context.mounted) {
      return showDisputeSheet(context, jobId: jobId, asTechnician: asTechnician);
    }
  }
  return result;
}

/// Hiển thị thông báo kết quả một thao tác (xanh khi thành công, đỏ khi lỗi).
void showActionResult(BuildContext context, ActionResult result, {String? success}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(SnackBar(
    content: Text(result.ok ? (success ?? 'Đã cập nhật') : (result.message ?? 'Không thực hiện được, vui lòng thử lại')),
    backgroundColor: result.ok ? Colors.green : Colors.red,
  ));
}
