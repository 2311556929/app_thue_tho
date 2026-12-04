// lib/views/customer/diagnostics/estimate_approval_card.dart
// ============================================================
// BƯỚC 5 (khách hàng) của luồng "Chẩn đoán 3 lớp" — khép kín vòng lặp:
// thợ đã xuất Báo giá số (Bước 5, phía thợ) -> khách xem chi tiết và
// DUYỆT (Kịch bản A) hoặc TỪ CHỐI (Kịch bản B) ngay tại đây.
//
// Được nhúng vào OrderTrackingScreen (StreamBuilder lắng nghe Firestore
// jobs/{jobId} trực tiếp) — nên không cần tự poll/socket riêng: chỉ cần
// gọi API quyết định, Firestore stream ở màn cha sẽ tự cập nhật lại UI
// (thẻ này biến mất khi estimateStatus rời khỏi 'pending_customer').
// ============================================================
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';

import '../../../services/job_service.dart';
import '../../../utils/formatters.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class EstimateApprovalCard extends StatefulWidget {
  final String jobId;
  final Map<String, dynamic> jobData;

  const EstimateApprovalCard({super.key, required this.jobId, required this.jobData});

  @override
  State<EstimateApprovalCard> createState() => _EstimateApprovalCardState();
}

class _EstimateApprovalCardState extends State<EstimateApprovalCard> {
  final JobService _jobService = JobService();
  bool _isDeciding = false;
  // Hình thức thanh toán khi đồng ý sửa: WALLET = tiền được giữ an toàn (escrow) và chỉ chuyển cho thợ
  // sau khi bạn nghiệm thu; CASH = trả tiền mặt cho thợ khi xong việc.
  late String _paymentMethod = (widget.jobData['paymentMethod'] ?? 'WALLET').toString();
  // Lớp 3 chống đôn giá: báo giá vượt xa khoảng giá dự kiến → phải tích xác nhận mới duyệt được
  // (backend trả PRICE_WARNING_ACK_REQUIRED nếu thiếu).
  bool _ackPriceWarning = false;

  Map<String, dynamic> get _estimate => Map<String, dynamic>.from(widget.jobData['estimate'] ?? {});
  List<Map<String, dynamic>> get _lineItems => (_estimate['lineItems'] as List<dynamic>? ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
  double get _totalPrice => (_estimate['totalPrice'] ?? 0).toDouble();
  int get _warrantyMonths => (_estimate['warrantyMonths'] ?? 0) as int;
  double get _inspectionFee => (widget.jobData['inspectionFee'] ?? 0).toDouble();
  Map<String, dynamic> get _priceCheck => Map<String, dynamic>.from(_estimate['priceCheck'] ?? {});
  bool get _needsAck => _priceCheck['level'] == 'PRICE_SPIKE_WARNING' || _priceCheck['level'] == 'PRICE_SPIKE_EXTREME';
  bool get _isExtreme => _priceCheck['level'] == 'PRICE_SPIKE_EXTREME';

  Future<void> _decide(bool approve) async {
    if (_isDeciding) return;

    if (!approve) {
      final confirmed = await _confirmReject();
      if (confirmed != true) return;
    }

    setState(() => _isDeciding = true);
    final result = await _jobService.decideEstimate(
      widget.jobId,
      approve: approve,
      paymentMethod: _paymentMethod,
      acknowledgePriceWarning: approve && _needsAck && _ackPriceWarning,
    );
    if (!mounted) return;
    setState(() => _isDeciding = false);

    if (result['success'] != true) {
      final insufficient = result['code'] == 'INSUFFICIENT_BALANCE';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(insufficient
              ? '${result['message']} Bạn có thể nạp thêm tiền vào ví hoặc chọn trả tiền mặt.'
              : (result['message'] ?? 'Không thể gửi quyết định, vui lòng thử lại')),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(approve ? '✅ Đã đồng ý — thợ sẽ tiến hành sửa chữa' : 'Đã từ chối — bạn chỉ mất phí kiểm tra tận nơi'),
        backgroundColor: approve ? Colors.green : Colors.orange,
      ),
    );
    // Không cần tự cập nhật state cục bộ: StreamBuilder ở màn cha
    // (OrderTrackingScreen) sẽ tự nhận bản ghi mới từ Firestore và ẩn
    // thẻ này đi (vì estimateStatus không còn là 'pending_customer').
  }

  Future<bool?> _confirmReject() {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Từ chối báo giá?'),
        content: Text(
          'Bạn sẽ chỉ mất phí kiểm tra tận nơi ${formatVnd(_inspectionFee)}. '
          'Thợ sẽ thu dọn thiết bị và đơn này đóng lại, không thể hoàn tác.',
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Suy nghĩ thêm')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Từ chối', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kPrimary.withOpacity(0.35), width: 1.4),
        boxShadow: [BoxShadow(color: _kPrimary.withOpacity(0.12), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.receipt_long_rounded, color: _kPrimary, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Thợ đã gửi báo giá sửa chữa', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: Color(0xFF1F2937))),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('Vui lòng xem kỹ trước khi quyết định — không thể đổi ý sau khi bấm.', style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
          const SizedBox(height: 14),

          ..._lineItems.map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(item['isLabor'] == true ? Icons.handyman_outlined : Icons.build_circle_outlined, size: 16, color: Colors.grey.shade500),
                    const SizedBox(width: 8),
                    Expanded(child: Text(item['name']?.toString() ?? '', style: const TextStyle(fontSize: 13))),
                    Text(formatVnd(item['price']), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ),
              )),

          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Tổng cộng', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              const SizedBox(width: 12),
              Flexible(child: FitText(formatVnd(_totalPrice), alignment: Alignment.centerRight, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19, color: _kPrimary))),
            ],
          ),
          if (_needsAck) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _isExtreme ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _isExtreme ? Colors.red.shade200 : Colors.orange.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 18, color: _isExtreme ? Colors.red.shade700 : Colors.orange.shade800),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _isExtreme ? 'Báo giá cao bất thường' : 'Báo giá cao hơn dự kiến',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _isExtreme ? Colors.red.shade800 : Colors.orange.shade900),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tổng này gấp ${_priceCheck['ratio']} lần mức tối đa dự kiến ${formatVnd(_priceCheck['referenceMax'] ?? 0)} '
                    'cho các triệu chứng bạn đã chọn. Hãy hỏi thợ lý do từng hạng mục trước khi đồng ý. '
                    'Không đồng ý thì bạn chỉ mất phí kiểm tra.',
                    style: TextStyle(fontSize: 11.5, height: 1.4, color: Colors.grey.shade800),
                  ),
                  CheckboxListTile(
                    value: _ackPriceWarning,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Tôi đã xem từng hạng mục và vẫn đồng ý mức giá này', style: TextStyle(fontSize: 12.5)),
                    onChanged: _isDeciding ? null : (v) => setState(() => _ackPriceWarning = v ?? false),
                  ),
                ],
              ),
            ),
          ],
          if (_warrantyMonths > 0) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.verified_outlined, size: 15, color: Colors.green.shade600),
                const SizedBox(width: 6),
                Expanded(child: Text('Bảo hành $_warrantyMonths tháng', style: TextStyle(fontSize: 12.5, color: Colors.green.shade700, fontWeight: FontWeight.w600))),
              ],
            ),
          ],
          if (_inspectionFee > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(10)),
              child: Text(
                'Phí kiểm tra ${formatVnd(_inspectionFee)} đã trả trước sẽ được khấu trừ thẳng vào tổng này nếu bạn đồng ý sửa.',
                style: TextStyle(fontSize: 11.5, color: Colors.orange.shade800, height: 1.4),
              ),
            ),
          ],

          const SizedBox(height: 14),
          const Text('Thanh toán khi đồng ý sửa', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          RadioListTile<String>(
            value: 'WALLET',
            groupValue: _paymentMethod,
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Ví ứng dụng (khuyên dùng)'),
            subtitle: const Text('Tiền được giữ an toàn, chỉ chuyển cho thợ sau khi bạn đọc mã nghiệm thu'),
            onChanged: _isDeciding ? null : (v) => setState(() => _paymentMethod = v!),
          ),
          RadioListTile<String>(
            value: 'CASH',
            groupValue: _paymentMethod,
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Tiền mặt'),
            subtitle: const Text('Trả trực tiếp cho thợ khi xong việc'),
            onChanged: _isDeciding ? null : (v) => setState(() => _paymentMethod = v!),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isDeciding ? null : () => _decide(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade600,
                    side: BorderSide(color: Colors.red.shade300),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  child: const FitText('Từ chối', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _isDeciding || (_needsAck && !_ackPriceWarning) ? null : () => _decide(true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade600,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  child: _isDeciding
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                      : const FitText('Đồng ý sửa', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
