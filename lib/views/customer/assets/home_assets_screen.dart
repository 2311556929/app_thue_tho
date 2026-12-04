// lib/views/customer/assets/home_assets_screen.dart
// ============================================================
// TRỤ CỘT 3.1 (phần 2) — "Tủ đồ Thiết bị Gia đình" (Home Asset Manager)
// Danh sách thiết bị khách đang quản lý — mỗi thẻ gộp lịch sử sửa chữa,
// hạn bảo trì tiếp theo, và lối tắt "Đặt bảo trì ngay" đi thẳng vào
// luồng chẩn đoán đã có (Bước 1) với thiết bị được điền sẵn.
// ============================================================
import 'package:flutter/material.dart';

import '../../../controllers/nameplate_scan_controller.dart';
import '../../../services/home_asset_service.dart';
import '../../../services/nameplate_scan_service.dart';
import '../../shared/nameplate/nameplate_capture_screen.dart';
import '../../shared/nameplate/nameplate_cards.dart';
import '../diagnostics/symptom_selection_screen.dart';
import 'asset_detail_screen.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class HomeAssetsScreen extends StatefulWidget {
  const HomeAssetsScreen({super.key});

  @override
  State<HomeAssetsScreen> createState() => _HomeAssetsScreenState();
}

class _HomeAssetsScreenState extends State<HomeAssetsScreen> {
  final HomeAssetService _service = HomeAssetService();
  List<Map<String, dynamic>> _assets = [];
  int _limit = 3;
  String? _planName;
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
      final result = await _service.listAssets();
      if (!mounted) return;
      setState(() {
        _assets = result.assets;
        _limit = result.limit;
        _planName = result.planName;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Không tải được Tủ đồ: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openAddDialog() async {
    final nameController = TextEditingController();
    final brandController = TextEditingController();
    String deviceType = kDiagnosticDeviceTypes.first;
    NameplateScanOutcome? scanned;
    bool saving = false;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20, right: 20, top: 20,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Thêm thiết bị vào Tủ đồ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              const SizedBox(height: 16),
              // Quét tem để điền nhanh hãng / model / serial / công suất (không bắt buộc).
              NameplateAttachCard(
                outcome: scanned,
                subtitle: 'Điền nhanh hãng, model, serial — thợ mang đúng linh kiện khi bảo trì.',
                onScan: () async {
                  final outcome = await NameplateCaptureScreen.open(sheetContext, purpose: NameplatePurpose.customerAsset);
                  if (outcome == null || !sheetContext.mounted) return;
                  final f = outcome.fields;
                  setSheetState(() {
                    scanned = outcome;
                    if (f.brand != null) brandController.text = f.brand!;
                    if (f.deviceType != null && kDiagnosticDeviceTypes.contains(f.deviceType)) deviceType = f.deviceType!;
                    if (nameController.text.trim().isEmpty) {
                      nameController.text = [f.brand, f.model].whereType<String>().join(' ');
                    }
                  });
                },
                onRemove: () => setSheetState(() => scanned = null),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Tên gọi (VD: Máy lạnh phòng khách) *', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(deviceType),
                initialValue: deviceType,
                decoration: const InputDecoration(labelText: 'Loại thiết bị *', border: OutlineInputBorder()),
                items: kDiagnosticDeviceTypes.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                onChanged: (v) => setSheetState(() => deviceType = v ?? deviceType),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: brandController,
                decoration: const InputDecoration(labelText: 'Nhãn hiệu (không bắt buộc)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: saving ? null : () async {
                    if (nameController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(sheetContext).showSnackBar(const SnackBar(content: Text('Vui lòng nhập tên gọi cho thiết bị')));
                      return;
                    }
                    setSheetState(() => saving = true);
                    final result = await _service.createAsset(
                      name: nameController.text.trim(),
                      deviceType: deviceType,
                      brand: brandController.text.trim(),
                      nameplate: scanned?.fields,
                      nameplateScanId: scanned?.scanId,
                    );
                    if (!sheetContext.mounted) return;
                    setSheetState(() => saving = false);
                    if (result['success'] != true) {
                      ScaffoldMessenger.of(sheetContext).showSnackBar(
                        SnackBar(content: Text(result['message'] ?? 'Không thể thêm thiết bị'), backgroundColor: Colors.red),
                      );
                      return;
                    }
                    Navigator.pop(sheetContext, true);
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: _kPrimary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))),
                  child: const Text('THÊM THIẾT BỊ', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ Đã thêm thiết bị'), backgroundColor: Colors.green));
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final atLimit = _assets.length >= _limit;
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text('Tủ đồ Thiết bị Gia đình', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 16)),
        centerTitle: true,
        backgroundColor: _kPrimary,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: atLimit ? () => _showLimitReachedDialog() : _openAddDialog,
        backgroundColor: _kPrimary,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Thêm thiết bị', style: TextStyle(color: Colors.white)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _kPrimary))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(color: const Color(0xFFF0F9FF), borderRadius: BorderRadius.circular(12)),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline, size: 16, color: _kPrimary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Đang quản lý ${_assets.length}/$_limit thiết bị${_planName != null ? ' (gói $_planName)' : ' (hạn mức miễn phí)'}',
                                style: const TextStyle(fontSize: 12.5, color: _kPrimary, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_assets.isEmpty) _buildEmptyState(),
                      ..._assets.map(_buildAssetCard),
                    ],
                  ),
                ),
    );
  }

  void _showLimitReachedDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Đã đạt hạn mức thiết bị'),
        content: Text('Bạn đã quản lý tối đa $_limit thiết bị. Nâng cấp gói thuê bao để quản lý thêm nhiều thiết bị hơn.', style: const TextStyle(height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Đóng')),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: [
          Icon(Icons.home_repair_service_outlined, size: 56, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'Chưa có thiết bị nào trong Tủ đồ.\nThêm thiết bị để theo dõi lịch sử sửa chữa và nhận nhắc bảo trì tự động.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade500, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildAssetCard(Map<String, dynamic> asset) {
    DateTime? nextDue;
    if (asset['nextMaintenanceDueAt'] is String) nextDue = DateTime.tryParse(asset['nextMaintenanceDueAt']);
    final daysUntilDue = nextDue?.difference(DateTime.now()).inDays;
    final isDueSoon = daysUntilDue != null && daysUntilDue <= 14;
    final isOverdue = daysUntilDue != null && daysUntilDue < 0;

    return GestureDetector(
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => AssetDetailScreen(assetId: asset['_id'] as String)));
        _load();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: isOverdue ? Border.all(color: Colors.red.shade200) : null,
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 4))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: _kPrimary.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.home_repair_service, color: _kPrimary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(asset['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1F2937))),
                      Text(
                        [asset['deviceType'], asset['brand']].where((s) => s != null && s.toString().isNotEmpty).join(' — '),
                        style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.grey),
              ],
            ),
            const SizedBox(height: 12),
            if (nextDue != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isOverdue ? const Color(0xFFFEF2F2) : (isDueSoon ? const Color(0xFFFFF7ED) : const Color(0xFFF9FAFB)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      isOverdue ? Icons.warning_amber_rounded : Icons.event_available_outlined,
                      size: 14,
                      color: isOverdue ? Colors.red.shade700 : (isDueSoon ? Colors.orange.shade700 : Colors.grey.shade600),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        isOverdue
                            ? 'Đã quá hạn bảo trì ${-daysUntilDue} ngày'
                            : (isDueSoon ? 'Sắp đến hạn bảo trì (còn $daysUntilDue ngày)' : 'Bảo trì tiếp theo: ${_formatDate(nextDue)}'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: (isOverdue || isDueSoon) ? FontWeight.bold : FontWeight.normal,
                          color: isOverdue ? Colors.red.shade700 : (isDueSoon ? Colors.orange.shade700 : Colors.grey.shade600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SymptomSelectionScreen(
                        initialDeviceType: asset['deviceType'] as String?,
                        assetId: asset['_id'] as String?,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.build_outlined, size: 16),
                label: const Text('Đặt bảo trì / sửa ngay'),
                style: OutlinedButton.styleFrom(foregroundColor: _kPrimary, side: const BorderSide(color: _kPrimary)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
