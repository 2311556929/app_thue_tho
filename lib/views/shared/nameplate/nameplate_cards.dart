// lib/views/shared/nameplate/nameplate_cards.dart
// ============================================================
// Thẻ hiển thị thông số tem ở các màn có sẵn:
// - NameplateAttachCard: ô "Quét tem thông số (không bắt buộc)" ở form đăng việc / thêm thiết bị,
//   chuyển thành thẻ tóm tắt sau khi có kết quả.
// - NameplateDetailsCard: các dòng thông số + ảnh tem (Tủ đồ, theo dõi đơn).
// - JobNameplatesCard: thẻ "Thông số thiết bị" của một đơn (GET jobs/:id/nameplates).
// ============================================================
import 'package:flutter/material.dart';

import '../../../controllers/nameplate_scan_controller.dart';
import '../../../models/job_status.dart';
import '../../../services/nameplate_scan_service.dart';
import 'nameplate_capture_screen.dart';
import 'nameplate_compare_card.dart';

const Color _kBlue = Color(0xFF0088FF);
const Color _kText = Color(0xFF1F2937);
const Color _kMuted = Color(0xFF6B7280);

/// Ô quét tem không bắt buộc + thẻ tóm tắt khi đã có thông số.
class NameplateAttachCard extends StatelessWidget {
  const NameplateAttachCard({
    super.key,
    required this.outcome,
    required this.onScan,
    this.onRemove,
    this.sourceLabel,
    this.subtitle = 'Giúp thợ biết đúng model, mang đúng linh kiện.',
  });

  final NameplateScanOutcome? outcome;
  final VoidCallback onScan;
  final VoidCallback? onRemove;

  /// VD "Từ Tủ đồ" khi thông số lấy từ thiết bị đã lưu.
  final String? sourceLabel;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final o = outcome;
    if (o == null) {
      return InkWell(
        key: const Key('nameplate-attach-scan'),
        onTap: onScan,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F7FF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kBlue.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: _kBlue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.document_scanner_outlined, color: _kBlue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Quét tem thông số (không bắt buộc)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: _kText)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 12.5, color: _kMuted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: _kBlue),
            ],
          ),
        ),
      );
    }

    final f = o.fields;
    final title = f.summary.isNotEmpty ? f.summary : (f.deviceType ?? 'Đã ghi thông số thiết bị');
    return Container(
      key: const Key('nameplate-attach-summary'),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.check_circle, color: Color(0xFF16A34A), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: _kText)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        ?sourceLabel,
                        if (f.serialNumber != null) 'Serial ${f.serialNumber}',
                        if (o.manual) 'Bạn tự nhập',
                      ].join(' · ').ifEmpty('Thông số đọc từ tem'),
                      style: const TextStyle(fontSize: 12.5, color: _kMuted),
                    ),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                key: const Key('nameplate-attach-remove'),
                tooltip: 'Bỏ thông số',
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
                icon: const Icon(Icons.close, size: 20, color: _kMuted),
              ),
            ],
          ),
          if (o.manual)
            const Padding(
              padding: EdgeInsets.only(left: 30, top: 4, right: 8),
              child: Text('Thông số sẽ được ghi kèm phần mô tả gửi thợ.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF15803D))),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 22),
            child: TextButton.icon(
              key: const Key('nameplate-attach-rescan'),
              onPressed: onScan,
              icon: const Icon(Icons.camera_alt_outlined, size: 16),
              label: const Text('Quét lại tem'),
            ),
          ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

/// Các dòng thông số + ảnh tem (nếu có). Dùng ở Tủ đồ và theo dõi đơn.
class NameplateDetailsCard extends StatelessWidget {
  const NameplateDetailsCard({super.key, required this.fields, this.imageUrl, this.footer});

  final NameplateFields fields;
  final String? imageUrl;
  final Widget? footer;

  void _openImage(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: InteractiveViewer(
          child: Image.network(
            imageUrl!,
            errorBuilder: (_, _, _) => const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Không tải được ảnh tem.'),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = fields.detailRows;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (imageUrl != null) ...[
          GestureDetector(
            key: const Key('nameplate-image'),
            onTap: () => _openImage(context),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 76,
                height: 76,
                // Nền xám trong lúc tải để ô ảnh không trông như bị trống.
                color: Colors.grey.shade200,
                child: Image.network(
                  imageUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: Colors.grey.shade200,
                    child: const Icon(Icons.image_not_supported_outlined, color: Colors.grey),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (rows.isEmpty)
                const Text('Chưa có thông số nào.', style: TextStyle(fontSize: 13, color: _kMuted)),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 96,
                        child: Text(r.$1, style: const TextStyle(fontSize: 13, color: _kMuted)),
                      ),
                      Expanded(
                        child: Text(r.$2,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _kText)),
                      ),
                    ],
                  ),
                ),
              ?footer,
            ],
          ),
        ),
      ],
    );
  }
}

/// Thẻ "Thông số thiết bị" của một đơn. Tải lại khi [refreshToken] đổi
/// (màn gọi truyền [jobNameplateRefreshToken] dựng từ doc đơn). Tem đầy đủ chỉ có qua API:
/// từ khi backend chuyển tem sang `job_nameplates` (chỉ server đọc), doc đơn chỉ còn tóm tắt.
class JobNameplatesCard extends StatefulWidget {
  const JobNameplatesCard({
    super.key,
    required this.jobId,
    required this.viewer,
    required this.status,
    this.refreshToken = '',
    this.service,
    this.onLoaded,
  });

  final String jobId;
  final NameplateViewer viewer;
  final String status;
  final String refreshToken;
  final NameplateScanService? service;

  /// Gọi mỗi lần tải xong (màn thợ dùng để đặt huy hiệu "Xác minh thiết bị" theo cùng dữ liệu).
  final ValueChanged<JobNameplates>? onLoaded;

  /// Khách còn được bổ sung tem trước khi thợ tới nhà.
  static bool customerCanScan(String status) =>
      const {JobStatus.pending, JobStatus.accepted, JobStatus.enRoute}.contains(JobStatus.normalize(status));

  @override
  State<JobNameplatesCard> createState() => _JobNameplatesCardState();
}

class _JobNameplatesCardState extends State<JobNameplatesCard> {
  late final NameplateScanService _service = widget.service ?? NameplateScanService();
  JobNameplates? _data;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant JobNameplatesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken || oldWidget.jobId != widget.jobId) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _data == null;
      _failed = false;
    });
    try {
      final d = await _service.jobNameplates(widget.jobId);
      if (!mounted) return;
      setState(() => _data = d);
      widget.onLoaded?.call(d);
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _scan() async {
    final outcome = await NameplateCaptureScreen.open(
      context,
      purpose: NameplatePurpose.customerJob,
      jobId: widget.jobId,
      service: widget.service,
    );
    if (outcome == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã lưu thông số thiết bị vào đơn')),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isCustomer = widget.viewer == NameplateViewer.customer;
    final canScan = isCustomer && JobNameplatesCard.customerCanScan(widget.status);
    final d = _data;

    if (_loading) return const SizedBox.shrink();
    if (_failed && d == null) {
      return _frame(
        child: Row(
          children: [
            const Expanded(
              child: Text('Chưa tải được thông số thiết bị.', style: TextStyle(fontSize: 13, color: _kMuted)),
            ),
            TextButton(onPressed: _load, child: const Text('Thử lại')),
          ],
        ),
      );
    }
    if (d == null) return const SizedBox.shrink();

    final customer = d.customer;
    final technician = d.technician;
    if (customer == null && technician == null) {
      if (!canScan) return const SizedBox.shrink();
      return _frame(
        child: NameplateAttachCard(
          outcome: null,
          onScan: _scan,
          subtitle: 'Chụp tem dán trên máy để thợ chuẩn bị đúng linh kiện trước khi đến.',
        ),
        showTitle: false,
      );
    }

    final Widget body;
    if (technician != null) {
      body = NameplateCompareCard(
        viewer: widget.viewer,
        awaitingReason: false,
        customer: customer?.fields,
        technician: technician.fields,
        comparison: d.comparison,
      );
    } else {
      body = NameplateDetailsCard(
        fields: customer!.fields,
        imageUrl: customer.imageUrl,
        footer: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            isCustomer ? 'Thợ sẽ xác minh lại tem khi đến nhà.' : 'Khách đã chụp tem. Hãy xác minh lại khi đến nhà.',
            style: const TextStyle(fontSize: 12, color: _kMuted),
          ),
        ),
      );
    }
    return _frame(child: body);
  }

  Widget _frame({required Widget child, bool showTitle = true}) {
    return Container(
      key: const Key('job-nameplates-card'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: showTitle ? const EdgeInsets.all(16) : EdgeInsets.zero,
      decoration: showTitle
          ? BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12)],
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showTitle) ...[
            const Row(
              children: [
                Icon(Icons.memory_outlined, size: 18, color: _kBlue),
                SizedBox(width: 8),
                Expanded(
                  child: Text('Thông số thiết bị', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: _kText)),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

/// Chip gọn "Daikin · FTKB35XVMV · 1050W" (thẻ đơn trên bản đồ nhận đơn). Không hiện serial.
class NameplateChip extends StatelessWidget {
  const NameplateChip({super.key, required this.fields});

  final NameplateFields fields;

  @override
  Widget build(BuildContext context) {
    final text = fields.summary.isNotEmpty ? fields.summary : (fields.deviceType ?? '');
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('nameplate-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kBlue.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.memory_outlined, size: 14, color: _kBlue),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF075985)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Chuỗi đổi khi backend ghi tem/so sánh lên doc đơn → [JobNameplatesCard] tải lại.
/// Đọc cả trường mới (`nameplateSummary`, `nameplateCheck`) lẫn trường cũ (đơn chưa chuyển dữ liệu).
String jobNameplateRefreshToken(Map<String, dynamic> job, String status) => [
      status,
      for (final k in const ['nameplateSummary', 'nameplateCheck', 'nameplate', 'providerNameplate', 'nameplateComparison'])
        '${job[k]}',
    ].join('|');
