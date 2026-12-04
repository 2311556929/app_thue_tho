// lib/views/customer/assets/asset_detail_screen.dart
// ============================================================
// TRỤ CỘT 3.1 (phần 2) — Chi tiết 1 thiết bị trong Tủ đồ: thông tin
// chung + toàn bộ lịch sử sửa chữa/bảo trì (gộp từ các Job có assetId
// trùng khớp, xem GET /api/assets/:id/history).
// ============================================================
import 'package:flutter/material.dart';
import '../../../models/job_status.dart';

import '../../../services/home_asset_service.dart';
import '../../../services/nameplate_scan_service.dart';
import '../../shared/nameplate/nameplate_capture_screen.dart';
import '../../shared/nameplate/nameplate_cards.dart';
import '../../../utils/formatters.dart';
import '../diagnostics/symptom_selection_screen.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class AssetDetailScreen extends StatefulWidget {
  final String assetId;
  final HomeAssetService? service;
  const AssetDetailScreen({super.key, required this.assetId, this.service});

  @override
  State<AssetDetailScreen> createState() => _AssetDetailScreenState();
}

class _AssetDetailScreenState extends State<AssetDetailScreen> {
  late final HomeAssetService _service = widget.service ?? HomeAssetService();
  Map<String, dynamic>? _asset;
  // [Phase 7] GET assets/:id: thông số tem + link ảnh tem (null = chưa tải được, không chặn màn).
  Map<String, dynamic>? _detail;
  bool _savingNameplate = false;
  List<Map<String, dynamic>> _jobs = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final detailFuture = _service.getAsset(widget.assetId).then<Map<String, dynamic>?>((d) => d).catchError((_) => null);
      final result = await _service.getAssetHistory(widget.assetId);
      final detail = await detailFuture;
      if (!mounted) return;
      setState(() {
        _asset = result.asset;
        _jobs = result.jobs;
        _detail = detail;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Không tải được thông tin thiết bị: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Xoá thiết bị này?'),
        content: const Text('Lịch sử sửa chữa cũ vẫn được giữ trong đơn hàng, chỉ thẻ thiết bị này bị xoá khỏi Tủ đồ.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xoá', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final result = await _service.deleteAsset(widget.assetId);
    if (!mounted) return;
    if (result['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'] ?? 'Không thể xoá')));
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: Text(_asset?['name'] ?? 'Chi tiết thiết bị', style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 16)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
        actions: [
          if (_asset != null)
            IconButton(icon: const Icon(Icons.delete_outline, color: Colors.white), onPressed: _confirmDelete),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _kPrimary))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: Colors.red))))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildInfoCard(),
                      const SizedBox(height: 16),
                      _buildNameplateSection(),
                      const SizedBox(height: 20),
                      Text('Lịch sử sửa chữa / bảo trì', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.grey.shade800)),
                      const SizedBox(height: 12),
                      if (_jobs.isEmpty) _buildEmptyHistory() else ..._jobs.map(_buildJobTile),
                    ],
                  ),
                ),
    );
  }

  Widget _buildInfoCard() {
    if (_asset == null) return const SizedBox.shrink();
    DateTime? nextDue;
    if (_asset!['nextMaintenanceDueAt'] is String) nextDue = DateTime.tryParse(_asset!['nextMaintenanceDueAt']);
    DateTime? lastDone;
    if (_asset!['lastMaintenanceAt'] is String) lastDone = DateTime.tryParse(_asset!['lastMaintenanceAt']);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 18, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: _kPrimary.withOpacity(0.1), borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.home_repair_service, color: _kPrimary, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_asset!['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                    Text(
                      [_asset!['deviceType'], _asset!['brand']].where((s) => s != null && s.toString().isNotEmpty).join(' — '),
                      style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 28),
          _infoRow('Chu kỳ bảo trì', '${_asset!['maintenanceIntervalMonths'] ?? '–'} tháng/lần'),
          _infoRow('Lần bảo trì gần nhất', lastDone != null ? _fmtDate(lastDone) : 'Chưa có'),
          _infoRow('Bảo trì tiếp theo', nextDue != null ? _fmtDate(nextDue) : '–'),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SymptomSelectionScreen(
                      initialDeviceType: _asset!['deviceType'] as String?,
                      assetId: widget.assetId,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.build_outlined, size: 18),
              label: const Text('Đặt bảo trì / sửa ngay'),
              style: ElevatedButton.styleFrom(backgroundColor: _kPrimary, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _rescanNameplate() async {
    final outcome = await NameplateCaptureScreen.open(context, purpose: NameplatePurpose.customerAsset);
    if (outcome == null || !mounted) return;
    setState(() => _savingNameplate = true);
    final result = await _service.updateNameplate(widget.assetId, fields: outcome.fields, scanId: outcome.scanId);
    if (!mounted) return;
    setState(() => _savingNameplate = false);
    if (result['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['message'] ?? 'Chưa lưu được thông số, vui lòng thử lại')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã cập nhật thông số thiết bị')));
    _load();
  }

  Widget _buildNameplateSection() {
    final detail = _detail;
    final fields = NameplateFields.fromAsset(detail ?? _asset ?? const {});
    final hasSpecs = fields.detailRows.isNotEmpty;
    return Container(
      key: const Key('asset-nameplate-section'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 18, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.memory_outlined, size: 18, color: _kPrimary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Thông số tem', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              if (_savingNameplate)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: _kPrimary))
              else
                TextButton.icon(
                  key: const Key('asset-nameplate-scan'),
                  onPressed: _rescanNameplate,
                  icon: const Icon(Icons.document_scanner_outlined, size: 18),
                  label: Text(hasSpecs ? 'Quét lại tem' : 'Quét tem'),
                  style: TextButton.styleFrom(foregroundColor: _kPrimary),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (hasSpecs)
            NameplateDetailsCard(fields: fields, imageUrl: detail?['nameplateImageUrl'] as String?)
          else
            Text(
              'Chưa có thông số. Chụp tem dán trên máy để lưu model, serial — thợ sẽ mang đúng linh kiện khi bạn đặt sửa.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.4),
            ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(value,
                textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyHistory() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Center(
        child: Text('Chưa có lịch sử sửa chữa cho thiết bị này.', style: TextStyle(color: Colors.grey.shade500)),
      ),
    );
  }

  Widget _buildJobTile(Map<String, dynamic> job) {
    final status = JobStatus.normalize(job['status']);
    final statusMap = {
      JobStatus.closed: ('Hoàn thành', Colors.green),
      JobStatus.cancelled: ('Đã hủy', Colors.red),
      JobStatus.pending: ('Đang tìm thợ', Colors.grey),
      JobStatus.disputed: ('Đang tranh chấp', const Color(0xFFD35400)),
      'completed': ('Hoàn thành', Colors.green),
      'cancelled': ('Đã hủy', Colors.red),
      'in_progress': ('Đang sửa', Colors.orange),
      'pending': ('Đang tìm thợ', Colors.grey),
    };
    final entry = statusMap[status] ?? (JobStatus.label(status), Colors.orange);

    DateTime? createdAt;
    if (job['createdAt'] is String) createdAt = DateTime.tryParse(job['createdAt']);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10)]),
      child: Row(
        children: [
          Container(width: 4, height: 40, decoration: BoxDecoration(color: entry.$2, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(job['serviceType'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                if (createdAt != null) Text(_fmtDate(createdAt), style: TextStyle(color: Colors.grey.shade500, fontSize: 11.5)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(entry.$1, style: TextStyle(color: entry.$2, fontWeight: FontWeight.bold, fontSize: 11.5)),
              if (job['estimatedPrice'] != null)
                Text(formatVnd((job['estimatedPrice'] as num).toDouble()), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }

  String _fmtDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
