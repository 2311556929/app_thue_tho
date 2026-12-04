// lib/views/shared/nameplate/nameplate_result_sheet.dart
// ============================================================
// Bottom sheet kết quả quét tem: ảnh thu nhỏ, các trường SỬA ĐƯỢC (ô số chỉ nhận số,
// loại thiết bị là dropdown), huy hiệu độ tin cậy, viền vàng trường kém tin cậy,
// cảnh báo, nhãn "Kết quả đã lưu trước đó". Thợ quét lệch tem khách: thẻ so sánh +
// bắt buộc chọn lý do. Chế độ "Nhập tay": cùng form, để trống.
// Đọc NameplateScanController từ Provider.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../controllers/nameplate_scan_controller.dart';
import '../../../models/nameplate_models.dart';
import 'nameplate_compare_card.dart';

enum NameplateSheetAction { confirmed, rescan, manual }

class NameplateResultSheet extends StatefulWidget {
  const NameplateResultSheet({super.key, required this.onAction});

  /// Màn gọi đóng sheet / chuyển bước theo hành động.
  final ValueChanged<NameplateSheetAction> onAction;

  /// Mở dạng bottom sheet; trả về hành động người dùng chọn (null = vuốt đóng).
  static Future<NameplateSheetAction?> show(BuildContext context, NameplateScanController controller) {
    return showModalBottomSheet<NameplateSheetAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => ChangeNotifierProvider.value(
        value: controller,
        child: NameplateResultSheet(onAction: (a) => Navigator.pop(ctx, a)),
      ),
    );
  }

  @override
  State<NameplateResultSheet> createState() => _NameplateResultSheetState();
}

class _NameplateResultSheetState extends State<NameplateResultSheet> {
  static const _primary = Color(0xFF0088FF);
  static const _amber = Color(0xFFF59E0B);

  late final TextEditingController _brand;
  late final TextEditingController _model;
  late final TextEditingController _serial;
  late final TextEditingController _power;
  late final TextEditingController _voltage;
  late final TextEditingController _year;
  late final TextEditingController _note;
  String? _deviceType;
  MismatchReason? _reason;

  @override
  void initState() {
    super.initState();
    final f = context.read<NameplateScanController>().result?.fields ?? const NameplateFields();
    _brand = TextEditingController(text: f.brand ?? '');
    _model = TextEditingController(text: f.model ?? '');
    _serial = TextEditingController(text: f.serialNumber ?? '');
    _power = TextEditingController(text: f.powerW?.toString() ?? '');
    _voltage = TextEditingController(text: f.voltageV?.toString() ?? '');
    _year = TextEditingController(text: f.manufactureYear?.toString() ?? '');
    _note = TextEditingController();
    _deviceType = nameplateDeviceTypes.contains(f.deviceType) ? f.deviceType : null;
  }

  @override
  void dispose() {
    for (final c in [_brand, _model, _serial, _power, _voltage, _year, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _text(TextEditingController c) {
    final s = c.text.trim();
    return s.isEmpty ? null : s;
  }

  NameplateFields _collect() => NameplateFields(
        deviceType: _deviceType,
        brand: _text(_brand),
        model: _text(_model),
        serialNumber: _text(_serial),
        powerW: int.tryParse(_power.text.trim()),
        voltageV: int.tryParse(_voltage.text.trim()),
        manufactureYear: int.tryParse(_year.text.trim()),
      );

  Future<void> _submit(NameplateScanController controller) async {
    FocusScope.of(context).unfocus();
    final ok = await controller.confirm(_collect(), reason: _reason, note: _note.text);
    if (ok && mounted) widget.onAction(NameplateSheetAction.confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NameplateScanController>();
    final result = controller.result;
    final manual = controller.manualMode;
    final confirming = controller.status == NameplateScanStatus.confirming;
    final comparison = result?.comparison;
    final needsReason = controller.isTechnician && (comparison?.requiresReason ?? false);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _buildHeader(controller, result, manual),
                if (!manual && result != null) ...[
                  if (result.warnings.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _buildWarnings(result.warnings),
                  ],
                  if (controller.isTechnician && comparison != null) ...[
                    const SizedBox(height: 12),
                    NameplateCompareCard(
                      viewer: NameplateViewer.technician,
                      customer: controller.customerFields,
                      technician: result.fields,
                      comparison: comparison,
                    ),
                  ] else if (controller.isTechnician) ...[
                    const SizedBox(height: 12),
                    const NameplateCompareCard(viewer: NameplateViewer.technician),
                  ],
                ],
                const SizedBox(height: 14),
                _buildDeviceTypeField(result),
                _field(_brand, 'Hãng', 'brand', result, hint: 'VD: Daikin'),
                _field(_model, 'Model', 'model', result, hint: 'VD: FTKB35XVMV'),
                _field(
                  _serial,
                  'Số serial',
                  'serialNumber',
                  result,
                  formatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\-/.]')),
                    LengthLimitingTextInputFormatter(40),
                  ],
                  capitalization: TextCapitalization.characters,
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _numberField(_power, 'Công suất (W)', 'powerW', result, 5)),
                    const SizedBox(width: 10),
                    Expanded(child: _numberField(_voltage, 'Điện áp (V)', 'voltageV', result, 3)),
                  ],
                ),
                _numberField(_year, 'Năm sản xuất', 'manufactureYear', result, 4),
                if (needsReason && !manual) ...[
                  const SizedBox(height: 4),
                  _buildReasonPicker(),
                ],
                if (controller.confirmError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    controller.confirmError!,
                    key: const Key('nameplate-confirm-error'),
                    style: TextStyle(color: Colors.red.shade700, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    key: const Key('nameplate-use'),
                    onPressed: confirming ? null : () => _submit(controller),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _primary.withValues(alpha: 0.6),
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: confirming
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                          )
                        : const Text('Dùng thông tin này',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: confirming ? null : () => widget.onAction(NameplateSheetAction.rescan),
                        icon: const Icon(Icons.camera_alt_outlined, size: 18),
                        label: const Text('Quét lại'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    if (controller.allowManualEntry && !manual) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: confirming ? null : () => widget.onAction(NameplateSheetAction.manual),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Nhập tay'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(44),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(NameplateScanController controller, NameplateResult? result, bool manual) {
    final image = controller.imageFile;
    final title = manual ? 'Nhập thông số thiết bị' : 'Thông số đọc được';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!manual)
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 72,
              height: 72,
              child: image != null
                  ? Image.file(image, fit: BoxFit.cover, errorBuilder: (_, _, _) => _imagePlaceholder())
                  : (result?.imageUrl != null
                      ? Image.network(result!.imageUrl!,
                          fit: BoxFit.cover, errorBuilder: (_, _, _) => _imagePlaceholder())
                      : _imagePlaceholder()),
            ),
          ),
        if (!manual) const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              if (manual)
                const Text('Điền các thông số có trên tem hoặc bạn biết. Không bắt buộc điền hết.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)))
              else if (result != null)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _ConfidenceBadge(confidence: result.confidence),
                    if (result.cached)
                      const _Chip(
                        text: 'Kết quả đã lưu trước đó',
                        color: Color(0xFF6B7280),
                        icon: Icons.history,
                      ),
                  ],
                ),
              if (!manual && result != null && result.lowConfidenceFields.isNotEmpty) ...[
                const SizedBox(height: 6),
                const Text('Các ô viền vàng cần bạn kiểm tra lại.',
                    style: TextStyle(fontSize: 12, color: Color(0xFFB45309))),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _imagePlaceholder() => Container(
        color: Colors.grey.shade200,
        child: const Icon(Icons.image_outlined, color: Colors.grey),
      );

  Widget _buildWarnings(List<String> warnings) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final w in warnings)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, size: 16, color: Color(0xFFB45309)),
                    const SizedBox(width: 6),
                    Expanded(child: Text(w, style: const TextStyle(fontSize: 13, color: Color(0xFF7C4A03)))),
                  ],
                ),
              ),
          ],
        ),
      );

  InputDecoration _decoration(String label, bool low, {String? hint}) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      helperText: low ? 'Kiểm tra lại' : null,
      helperStyle: const TextStyle(color: Color(0xFFB45309), fontWeight: FontWeight.w600),
      enabledBorder: low ? border(_amber, 2) : border(Colors.grey.shade300, 1),
      focusedBorder: low ? border(_amber, 2.5) : border(_primary, 2),
      border: border(Colors.grey.shade300, 1),
    );
  }

  bool _low(NameplateResult? r, String field) =>
      !context.read<NameplateScanController>().manualMode && (r?.isLowConfidence(field) ?? false);

  Widget _field(
    TextEditingController c,
    String label,
    String field,
    NameplateResult? r, {
    String? hint,
    List<TextInputFormatter>? formatters,
    TextCapitalization capitalization = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: Key('nameplate-field-$field'),
        controller: c,
        inputFormatters: formatters,
        textCapitalization: capitalization,
        decoration: _decoration(label, _low(r, field), hint: hint),
      ),
    );
  }

  Widget _numberField(TextEditingController c, String label, String field, NameplateResult? r, int maxLen) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: Key('nameplate-field-$field'),
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(maxLen)],
        decoration: _decoration(label, _low(r, field)),
      ),
    );
  }

  Widget _buildDeviceTypeField(NameplateResult? r) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        key: const Key('nameplate-field-deviceType'),
        initialValue: _deviceType,
        isExpanded: true,
        decoration: _decoration('Loại thiết bị', _low(r, 'deviceType')),
        items: [
          for (final t in nameplateDeviceTypes)
            DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() => _deviceType = v),
      ),
    );
  }

  Widget _buildReasonPicker() {
    return Container(
      key: const Key('nameplate-reasons'),
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(12),
      ),
      child: RadioGroup<MismatchReason>(
        groupValue: _reason,
        onChanged: (v) => setState(() => _reason = v),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text('Vì sao tem khác tem khách đã chụp?',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ),
            for (final r in MismatchReason.values)
              RadioListTile<MismatchReason>(
                key: Key('nameplate-reason-${r.name}'),
                value: r,
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(r.label, style: const TextStyle(fontSize: 14)),
              ),
            if (_reason == MismatchReason.other)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: TextField(
                  key: const Key('nameplate-reason-note'),
                  controller: _note,
                  maxLength: 300,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Ghi rõ lý do',
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ConfidenceBadge extends StatelessWidget {
  const _ConfidenceBadge({required this.confidence});
  final double confidence;

  @override
  Widget build(BuildContext context) {
    final pct = (confidence * 100).round().clamp(0, 100);
    final color = pct >= 80
        ? const Color(0xFF2E7D32)
        : pct >= 60
            ? const Color(0xFFB45309)
            : const Color(0xFFC62828);
    return _Chip(text: 'Độ tin cậy $pct%', color: color, icon: Icons.auto_awesome);
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.color, required this.icon});
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(text,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}
