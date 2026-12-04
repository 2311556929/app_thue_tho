// lib/views/customer/customer_wallet_screen.dart
// ============================================================
// VÍ TIỀN KHÁCH HÀNG — MỚI (yêu cầu: "thêm mục ví tiền bên khách
// hàng luôn, thêm vào profile khách hàng").
//
// Khác với ví thợ (nhận tiền công, rút về ngân hàng), ví khách hàng
// dùng để:
//   - Nạp tiền qua VNPAY / MoMo (Phase 6B; nạp mô phỏng chỉ còn ở môi trường thử — trước đây không tích hợp
//     cổng thanh toán thật).
//   - Giữ cọc 10% khi đặt lịch hẹn sửa chữa (xem post_job_screen.dart
//     luồng "Đặt lịch").
//   - Xem lại toàn bộ lịch sử: nạp tiền, giữ cọc, hoàn cọc, mất cọc...
//
// Toàn bộ số dư & lịch sử đọc từ BACKEND (/api/wallet/*), không đọc/ghi
// trực tiếp Firestore từ client — đảm bảo tính nhất quán với hệ thống
// cọc/hoa hồng đã chuyển hoàn toàn sang backend xử lý.
// ============================================================
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import '../../services/wallet_service.dart';
import '../../utils/formatters.dart';
import '../blockchain_explorer_screen.dart';
import '../wallet/topup_screen.dart';

class CustomerWalletScreen extends StatefulWidget {
  const CustomerWalletScreen({super.key});

  @override
  State<CustomerWalletScreen> createState() => _CustomerWalletScreenState();
}

class _CustomerWalletScreenState extends State<CustomerWalletScreen> {
  final WalletService _walletService = WalletService();

  double _balance = 0;
  List<WalletTransaction> _transactions = [];
  bool _isLoading = true;

  static const primaryColor = Color(0xFF00AEEF);

  @override
  void initState() {
    super.initState();
    _loadWallet();
  }

  Future<void> _loadWallet() async {
    setState(() => _isLoading = true);
    final results = await Future.wait([
      _walletService.getBalance(),
      _walletService.getTransactions(limit: 100),
    ]);
    if (!mounted) return;
    setState(() {
      _balance = results[0] as double;
      _transactions = results[1] as List<WalletTransaction>;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Ví tiền của tôi'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadWallet,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBalanceCard(),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildActionButton(
                            'Nạp tiền',
                            Icons.add_circle_outline,
                            Colors.green,
                            _showTopupDialog,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildActionButton(
                            'Chính sách cọc',
                            Icons.shield_outlined,
                            Colors.orange,
                            _showDepositPolicyDialog,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildActionButton(
                            'Blockchain',
                            Icons.link_rounded,
                            Colors.black87,
                            () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const BlockchainExplorerScreen()),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Lịch sử giao dịch',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    if (_transactions.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            'Chưa có giao dịch nào',
                            style: TextStyle(color: Colors.grey[500]),
                          ),
                        ),
                      )
                    else
                      ..._transactions.map(_buildTransactionTile),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildBalanceCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [primaryColor, Color(0xFF0057B8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.account_balance_wallet_rounded, color: Colors.white70, size: 18),
              SizedBox(width: 8),
              Flexible(child: Text('Số dư khả dụng', style: TextStyle(color: Colors.white70, fontSize: 14))),
            ],
          ),
          const SizedBox(height: 8),
          FitText(
            formatVnd(_balance),
            alignment: Alignment.centerLeft,
            style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.info_outline, color: Colors.white, size: 14),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Dùng để đặt cọc khi đặt lịch hẹn',
                    style: TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(String label, IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey[200]!),
        ),
        child: Column(
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FitText(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionTile(WalletTransaction tx) {
    final meta = _transactionMeta(tx.type);
    final sign = tx.isCredit ? '+' : '-';
    final color = tx.isCredit ? Colors.green : Colors.red;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: meta.color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(meta.icon, color: meta.color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meta.label,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  tx.description,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (tx.createdAt != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    _formatDate(tx.createdAt!),
                    style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                  ),
                ],
              ],
            ),
          ),
          Text(
            '$sign${formatVnd(tx.amount)}',
            style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 13.5),
          ),
        ],
      ),
    );
  }

  ({IconData icon, Color color, String label}) _transactionMeta(String type) {
    switch (type) {
      case 'topup':
        return (icon: Icons.add_circle_outline, color: Colors.green, label: 'Nạp tiền');
      case 'earning':
        return (icon: Icons.payments_outlined, color: Colors.green, label: 'Nhận tiền công');
      case 'deposit_hold':
        return (icon: Icons.lock_outline, color: Colors.orange, label: 'Giữ cọc đặt lịch');
      case 'deposit_refund':
        return (icon: Icons.replay_circle_filled_outlined, color: Colors.blue, label: 'Hoàn cọc');
      case 'deposit_forfeit_out':
        return (icon: Icons.cancel_outlined, color: Colors.red, label: 'Mất cọc (đã hủy hẹn)');
      case 'deposit_forfeit_in':
        return (icon: Icons.volunteer_activism_outlined, color: Colors.green, label: 'Nhận đền bù cọc');
      case 'withdrawal':
        return (icon: Icons.arrow_upward_rounded, color: Colors.red, label: 'Rút tiền');
      default:
        return (icon: Icons.receipt_long_outlined, color: Colors.grey, label: 'Giao dịch');
    }
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  // [6B] Nạp tiền qua VNPAY / MoMo (màn riêng, dùng chung với ví thợ). Quay về thì tải lại số dư.
  Future<void> _showTopupDialog() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const TopupScreen()));
    if (mounted) await _loadWallet();
  }

  void _showDepositPolicyDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('🛡️ Chính sách đặt cọc lịch hẹn'),
        content: const Text(
          '• Khi đặt LỊCH HẸN (khác với đặt đơn thường), giá dịch vụ cao hơn 10%.\n\n'
          '• Bạn cần đặt cọc 10% giá trị đơn ngay khi tạo lịch hẹn. Thợ nhận lịch cũng phải cọc 10% tương tự — đảm bảo công bằng cho cả hai bên.\n\n'
          '• Nếu lịch hẹn hoàn thành thành công, cả 2 khoản cọc được hoàn lại đầy đủ vào ví.\n\n'
          '• Nếu một bên hủy sau khi đã có thợ nhận (đã "chốt kèo"), bên đó sẽ mất cọc — số tiền được chuyển cho bên còn lại.\n\n'
          '• Nếu bạn hủy TRƯỚC KHI có thợ nhận đơn, cọc được hoàn lại đầy đủ.',
          style: TextStyle(fontSize: 13.5, height: 1.5),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }
}
