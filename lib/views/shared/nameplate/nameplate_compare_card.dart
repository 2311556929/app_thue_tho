// lib/views/shared/nameplate/nameplate_compare_card.dart
// ============================================================
// Bảng 2 cột Tem khách / Tem thợ (hãng, model, serial, loại máy) + dòng kết luận.
// Dùng chung cho màn tiến độ của thợ và màn theo dõi đơn của khách.
// Lệch hiển thị màu cam + câu trung tính ("CSKH sẽ kiểm tra"), không đổ lỗi.
// ============================================================
import 'package:flutter/material.dart';

import '../../../models/nameplate_models.dart';

enum NameplateViewer { customer, technician }

class NameplateCompareCard extends StatelessWidget {
  const NameplateCompareCard({
    super.key,
    required this.viewer,
    this.customer,
    this.technician,
    this.comparison,
    this.awaitingReason = true,
  });

  final NameplateViewer viewer;
  final NameplateFields? customer;
  final NameplateFields? technician;
  final NameplateComparison? comparison;

  /// true: thợ đang xác nhận (sheet kết quả) → nhắc chọn lý do. false: đã xác nhận xong.
  final bool awaitingReason;

  static const _ok = Color(0xFF2E7D32);
  static const _warn = Color(0xFFEF6C00);
  static const _muted = Color(0xFF6B7280);

  ({String text, Color color, IconData icon}) _conclusion() {
    final hasCustomer = customer != null && !customer!.isEmpty;
    final hasTechnician = technician != null && !technician!.isEmpty;
    final overall = comparison?.overall ?? MatchStatus.unknown;

    if (viewer == NameplateViewer.technician) {
      if (!hasCustomer) {
        return (
          text: 'Khách chưa chụp tem — đã lưu thông số của bạn.',
          color: _muted,
          icon: Icons.info_outline,
        );
      }
      if (!awaitingReason && (overall == MatchStatus.partial || overall == MatchStatus.mismatch)) {
        return (
          text: 'Thông số khác tem khách đã chụp — đã ghi nhận lý do, CSKH sẽ kiểm tra nếu cần.',
          color: _warn,
          icon: Icons.info_outline,
        );
      }
      return switch (overall) {
        MatchStatus.match => (
            text: 'Thông số khớp với tem khách đã chụp.',
            color: _ok,
            icon: Icons.verified,
          ),
        MatchStatus.partial => (
            text: 'Một vài thông số khác tem khách đã chụp. Vui lòng chọn lý do bên dưới.',
            color: _warn,
            icon: Icons.error_outline,
          ),
        MatchStatus.mismatch => (
            text: 'Thông số khác tem khách đã chụp. Vui lòng chọn lý do bên dưới.',
            color: _warn,
            icon: Icons.error_outline,
          ),
        MatchStatus.unknown => (
            text: 'Chưa đủ dữ liệu để so với tem khách.',
            color: _muted,
            icon: Icons.help_outline,
          ),
      };
    }

    if (!hasTechnician) {
      return (text: 'Thợ chưa xác minh thiết bị tại nhà.', color: _muted, icon: Icons.schedule);
    }
    return switch (overall) {
      MatchStatus.match => (text: '✅ Thợ đã xác nhận đúng thiết bị.', color: _ok, icon: Icons.verified),
      MatchStatus.partial || MatchStatus.mismatch => (
          text: 'Thợ ghi nhận thông số khác — CSKH sẽ kiểm tra nếu cần.',
          color: _warn,
          icon: Icons.info_outline,
        ),
      MatchStatus.unknown => (text: 'Thợ đã ghi nhận thông số thiết bị.', color: _muted, icon: Icons.info_outline),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = _conclusion();
    final rows = <({String label, String field, String? a, String? b})>[
      (label: 'Hãng', field: 'brand', a: customer?.brand, b: technician?.brand),
      (label: 'Model', field: 'model', a: customer?.model, b: technician?.model),
      (label: 'Serial', field: 'serial', a: customer?.serialNumber, b: technician?.serialNumber),
      (label: 'Loại máy', field: 'deviceType', a: customer?.deviceType, b: technician?.deviceType),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(width: _labelColumnWidth(context)),
              const Expanded(child: _HeaderText('Tem khách')),
              const SizedBox(width: 8),
              const Expanded(child: _HeaderText('Tem thợ')),
              const SizedBox(width: 26),
            ],
          ),
          const Divider(height: 16),
          for (final r in rows) _CompareRow(
            label: r.label,
            customerValue: r.a,
            technicianValue: r.b,
            status: comparison?.forField(r.field) ?? MatchStatus.unknown,
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(c.icon, size: 18, color: c.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.text,
                    style: TextStyle(color: c.color, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderText extends StatelessWidget {
  const _HeaderText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)),
      );
}

class _CompareRow extends StatelessWidget {
  const _CompareRow({
    required this.label,
    required this.customerValue,
    required this.technicianValue,
    required this.status,
  });

  final String label;
  final String? customerValue;
  final String? technicianValue;
  final MatchStatus status;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String semantics) = switch (status) {
      MatchStatus.match => (Icons.check_circle, NameplateCompareCard._ok, 'Khớp'),
      MatchStatus.partial || MatchStatus.mismatch => (Icons.error, NameplateCompareCard._warn, 'Khác'),
      MatchStatus.unknown => (Icons.remove_circle_outline, Colors.grey.shade400, 'Chưa so được'),
    };
    const valueStyle = TextStyle(fontSize: 13, color: Color(0xFF1F2937));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _labelColumnWidth(context),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
            ),
          ),
          Expanded(child: _CompareValue(customerValue, style: valueStyle)),
          const SizedBox(width: 8),
          Expanded(child: _CompareValue(technicianValue, style: valueStyle)),
          const SizedBox(width: 8),
          Icon(icon, size: 18, color: color, semanticLabel: semantics),
        ],
      ),
    );
  }
}

/// Cột nhãn giãn theo cỡ chữ hệ thống (130% không làm "Loại máy" dính vào giá trị), tối đa 120px.
double _labelColumnWidth(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(72).clamp(72.0, 120.0);

/// Mã liền (model, serial) không bị ngắt giữa chừng: thu nhỏ cho vừa một dòng. Chữ có khoảng trắng vẫn xuống dòng.
class _CompareValue extends StatelessWidget {
  const _CompareValue(this.value, {required this.style});

  final String? value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final text = value ?? '—';
    if (text.contains(' ')) return Text(text, style: style, softWrap: true);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(text, style: style, maxLines: 1),
    );
  }
}
