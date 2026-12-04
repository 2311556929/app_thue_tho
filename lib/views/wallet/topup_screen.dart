// lib/views/wallet/topup_screen.dart
// ============================================================
// NẠP TIỀN VÀO VÍ QUA VNPAY / MOMO (Phase 6B) — dùng chung cho khách và thợ.
//   1. Chọn số tiền + cổng → backend tạo đơn (payment_orders) và trả link thanh toán đã ký.
//   2. Mở trang thanh toán (MoMo: mở app MoMo nếu có, không thì trang web) ở ngoài ứng dụng.
//   3. Khách quay lại app → hỏi lại trạng thái đơn (khi app trở lại foreground + mỗi 3 giây). Tiền chỉ được
//      cộng khi CỔNG gọi IPN về máy chủ (có chữ ký) — app không tự cộng.
// Cổng chưa cấu hình trên máy chủ: chỉ còn nạp MÔ PHỎNG (nếu backend bật ALLOW_SIMULATED_TOPUP ở môi trường thử).
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/api_service.dart';
import '../../services/wallet_service.dart';
import '../../utils/formatters.dart';

const Color _kPrimary = Color(0xFF00AEEF);

class TopupScreen extends StatefulWidget {
  const TopupScreen({super.key});

  @override
  State<TopupScreen> createState() => _TopupScreenState();
}

class _TopupScreenState extends State<TopupScreen> with WidgetsBindingObserver {
  final WalletService _wallet = WalletService();
  final TextEditingController _amountCtrl = TextEditingController();
  static const List<int> _quick = [100000, 200000, 500000, 1000000];
  static const Map<String, String> _errors = {
    'INVALID_TOPUP_AMOUNT': 'Số tiền không hợp lệ.',
    'PAYMENT_PROVIDER_DISABLED': 'Cổng thanh toán này đang tạm ngừng.',
    'TOO_MANY_PENDING_TOPUPS': 'Bạn có quá nhiều giao dịch chưa hoàn tất. Hãy chờ vài phút rồi thử lại.',
    'PAYMENT_GATEWAY_ERROR': 'Cổng thanh toán đang lỗi, vui lòng thử lại sau.',
  };

  List<String>? _providers;
  int _min = 10000;
  int _max = 50000000;
  String? _provider;
  String? _loadError;
  String? _inputError;
  bool _busy = false;

  // Đơn đang chờ cổng xác nhận
  String? _orderId;
  String _orderStatus = '';
  int? _expiresAt;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadProviders();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _orderId != null && _orderStatus == 'PENDING') {
      _checkOrder();
    }
  }

  Future<void> _loadProviders() async {
    setState(() => _loadError = null);
    try {
      final data = await _wallet.getTopupProviders();
      if (!mounted) return;
      final list = (data['providers'] as List? ?? const []).map((e) => e.toString()).toList();
      setState(() {
        _providers = list;
        _provider = list.isNotEmpty ? list.first : null;
        _min = (data['minAmount'] as num?)?.toInt() ?? _min;
        _max = (data['maxAmount'] as num?)?.toInt() ?? _max;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
    }
  }

  int? _parseAmount() {
    final raw = _amountCtrl.text.replaceAll(RegExp(r'[.,\s]'), '');
    final amount = int.tryParse(raw);
    if (amount == null || amount < _min || amount > _max) {
      setState(() => _inputError = 'Nhập số tiền từ ${formatVnd(_min)} đến ${formatVnd(_max)}');
      return null;
    }
    setState(() => _inputError = null);
    return amount;
  }

  Future<void> _payWithGateway() async {
    final amount = _parseAmount();
    final provider = _provider;
    if (amount == null || provider == null) return;
    setState(() => _busy = true);
    try {
      final order = await _wallet.createGatewayTopup(provider: provider, amount: amount);
      final payUrl = order['payUrl']?.toString() ?? '';
      final deeplink = order['deeplink']?.toString();
      var opened = false;
      if (deeplink != null && deeplink.isNotEmpty) {
        final uri = Uri.parse(deeplink);
        if (await canLaunchUrl(uri)) opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      if (!opened && payUrl.isNotEmpty) {
        opened = await launchUrl(Uri.parse(payUrl), mode: LaunchMode.externalApplication);
      }
      if (!mounted) return;
      if (!opened) {
        _snack('Không mở được trang thanh toán');
        setState(() => _busy = false);
        return;
      }
      setState(() {
        _orderId = order['orderId']?.toString();
        _orderStatus = 'PENDING';
        _expiresAt = (order['expiresAt'] as num?)?.toInt();
        _busy = false;
      });
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 3), (_) => _checkOrder());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(_errors[e.code] ?? e.message);
    }
  }

  Future<void> _checkOrder() async {
    final id = _orderId;
    if (id == null) return;
    try {
      final order = await _wallet.getTopupOrder(id);
      if (!mounted) return;
      final status = order['status']?.toString() ?? 'PENDING';
      setState(() => _orderStatus = status);
      final expired = _expiresAt != null && DateTime.now().millisecondsSinceEpoch > _expiresAt! + 5 * 60000;
      if (status != 'PENDING' || expired) _poll?.cancel();
      if (status == 'PAID') {
        _snack('Đã cộng ${formatVnd((order['amount'] as num?) ?? 0)} vào ví', success: true);
      }
    } on ApiException catch (e) {
      debugPrint('Lỗi kiểm tra đơn nạp: ${e.message}');
    }
  }

  Future<void> _simulatedTopup() async {
    final amount = _parseAmount();
    if (amount == null) return;
    setState(() => _busy = true);
    final result = await _wallet.topup(amount.toDouble());
    if (!mounted) return;
    setState(() => _busy = false);
    if (result['success'] == true) {
      _snack('Đã nạp ${formatVnd(amount)} (mô phỏng)', success: true);
      Navigator.pop(context, true);
    } else {
      _snack(result['message']?.toString() ?? 'Nạp tiền thất bại');
    }
  }

  void _snack(String msg, {bool success = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: success ? Colors.green : Colors.red.shade700,
    ));
  }

  @override
  Widget build(BuildContext context) {
    // Màn ví luôn tải lại số dư khi quay về từ màn này (kể cả bấm nút back).
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text('Nạp tiền vào ví', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        backgroundColor: _kPrimary,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loadError != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_loadError!, style: TextStyle(color: Colors.red.shade700)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _loadProviders, child: const Text('Thử lại')),
        ]),
      );
    }
    if (_providers == null) return const Center(child: CircularProgressIndicator());
    if (_orderId != null) return _waiting();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _amountCtrl,
          keyboardType: TextInputType.number,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: 'Số tiền muốn nạp',
            suffixText: 'đ',
            helperText: 'Từ ${formatVnd(_min)} đến ${formatVnd(_max)}',
            errorText: _inputError,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: _quick.map((a) => ActionChip(
                label: Text(formatVnd(a)),
                onPressed: _busy ? null : () => _amountCtrl.text = a.toString(),
              )).toList(),
        ),
        const SizedBox(height: 20),
        if (_providers!.isNotEmpty) ...[
          const Text('Thanh toán qua', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ..._providers!.map((p) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: _provider == p ? _kPrimary : Colors.grey.shade300, width: _provider == p ? 2 : 1),
                ),
                child: ListTile(
                  onTap: _busy ? null : () => setState(() => _provider = p),
                  leading: Icon(p == 'MOMO' ? Icons.account_balance_wallet : Icons.credit_card,
                      color: p == 'MOMO' ? const Color(0xFFA50064) : const Color(0xFF005BAA)),
                  title: Text(p == 'MOMO' ? 'Ví MoMo' : 'VNPAY (thẻ ATM / Internet Banking / QR)'),
                  trailing: _provider == p ? const Icon(Icons.check_circle, color: _kPrimary) : null,
                ),
              )),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _busy ? null : _payWithGateway,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
              ),
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : const Text('TIẾP TỤC THANH TOÁN', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 8),
          Text('Bạn sẽ được chuyển sang trang thanh toán. Tiền vào ví ngay khi cổng xác nhận giao dịch.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600), textAlign: TextAlign.center),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(10)),
            child: const Text(
              'Máy chủ chưa cấu hình cổng thanh toán (VNPAY/MoMo). Ở môi trường thử nghiệm có thể nạp MÔ PHỎNG — '
              'không có tiền thật phía sau.',
              style: TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _busy ? null : _simulatedTopup,
            child: const Text('Nạp mô phỏng (môi trường thử)'),
          ),
        ],
      ],
    );
  }

  Widget _waiting() {
    final paid = _orderStatus == 'PAID';
    final failed = _orderStatus == 'FAILED';
    final color = paid ? Colors.green : failed ? Colors.red : Colors.orange;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(paid ? Icons.check_circle : failed ? Icons.cancel : Icons.hourglass_top, size: 64, color: color),
        const SizedBox(height: 16),
        Text(
          paid ? 'Nạp tiền thành công' : failed ? 'Giao dịch không thành công' : 'Đang chờ xác nhận thanh toán…',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          paid
              ? 'Số dư đã được cập nhật.'
              : failed
                  ? 'Ví của bạn không bị thay đổi. Bạn có thể thử lại.'
                  : 'Hoàn tất thanh toán trên trang của cổng rồi quay lại đây. Trang này tự cập nhật.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text('Mã giao dịch: $_orderId', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        const SizedBox(height: 24),
        if (paid)
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Về ví'))
        else if (failed)
          ElevatedButton(
            onPressed: () => setState(() {
              _orderId = null;
              _orderStatus = '';
            }),
            child: const Text('Thử lại'),
          )
        else
          OutlinedButton(onPressed: _checkOrder, child: const Text('Kiểm tra lại')),
      ]),
    );
  }
}
