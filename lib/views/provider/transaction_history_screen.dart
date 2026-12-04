// lib/views/provider/transaction_history_screen.dart
//
// NÂNG CẤP: bản cũ tự query 2 nguồn riêng biệt (jobs completed +
// withdrawalRequests) và GỘP THỦ CÔNG ở client — không có cọc, không có
// hoa hồng, không có hoàn cọc/mất cọc (những loại giao dịch mới của hệ
// thống đặt lịch). Giờ dùng thẳng sổ cái hợp nhất từ backend
// (WalletService/api/wallet/transactions) — CÙNG một nguồn dữ liệu với
// màn Ví tiền khách hàng, đầy đủ mọi loại giao dịch và luôn khớp với
// số dư hiển thị.
import 'package:flutter/material.dart';
import '../../services/wallet_service.dart';
import '../../utils/formatters.dart';

class TransactionHistoryScreen extends StatefulWidget {
  const TransactionHistoryScreen({super.key});

  @override
  State<TransactionHistoryScreen> createState() => _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen> {
  final WalletService _walletService = WalletService();
  bool _isLoading = true;
  List<WalletTransaction> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final items = await _walletService.getTransactions(limit: 100);
    if (!mounted) return;
    setState(() {
      _items = items;
      _isLoading = false;
    });
  }

  ({IconData icon, Color color, String label}) _meta(String type) {
    switch (type) {
      case 'earning':
        return (icon: Icons.payments_outlined, color: Colors.green, label: 'Tiền công đơn hàng');
      case 'deposit_hold':
        return (icon: Icons.lock_outline, color: Colors.orange, label: 'Giữ cọc lịch hẹn');
      case 'deposit_refund':
        return (icon: Icons.replay_circle_filled_outlined, color: Colors.blue, label: 'Hoàn cọc');
      case 'deposit_forfeit_out':
        return (icon: Icons.cancel_outlined, color: Colors.red, label: 'Mất cọc (bùm kèo)');
      case 'deposit_forfeit_in':
        return (icon: Icons.volunteer_activism_outlined, color: Colors.green, label: 'Nhận đền bù cọc');
      case 'withdrawal':
        return (icon: Icons.arrow_upward_rounded, color: Colors.deepOrange, label: 'Yêu cầu rút tiền');
      case 'topup':
        return (icon: Icons.add_circle_outline, color: Colors.green, label: 'Nạp tiền');
      default:
        return (icon: Icons.receipt_long_outlined, color: Colors.grey, label: 'Giao dịch');
    }
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Lịch sử giao dịch'),
        backgroundColor: const Color(0xFF00AEEF),
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Text('Chưa có giao dịch nào', style: TextStyle(color: Colors.grey[600])),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final meta = _meta(item.type);
                      final isIncome = item.isCredit;
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey[200]!),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: meta.color.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(meta.icon, color: meta.color),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(meta.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.description,
                                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (item.createdAt != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      _formatDate(item.createdAt!),
                                      style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Text(
                              '${isIncome ? '+' : '-'}${formatVnd(item.amount)}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isIncome ? Colors.green : Colors.orange[800],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
