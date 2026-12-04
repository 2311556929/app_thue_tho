import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import '../../services/wallet_service.dart';
import '../../models/job_status.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../utils/formatters.dart';
import '../../utils/technician_tier.dart';
import '../blockchain_explorer_screen.dart';
import 'transaction_history_screen.dart';
import '../wallet/topup_screen.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  double _balance = 0.0;
  double _totalEarnings = 0.0;
  // ĐÃ SỬA: thêm biến này để theo dõi số tiền đã rút THẬT, thay vì suy ra
  // bằng công thức (tổng thu nhập - số dư) vốn luôn sai vì "balance"
  // trước đây không bao giờ được cộng tiền.
  double _totalWithdrawn = 0.0;
  String? _bankName;
  String? _bankAccountNumber;
  String? _bankAccountHolder;
  bool _isLoading = true;
  int _completedJobsCount = 0;
  // Yêu cầu rút tiền do server quản lý (PENDING | PAID | REJECTED)
  List<Map<String, dynamic>> _withdrawals = [];

  @override
  void initState() {
    super.initState();
    _loadWalletData();
  }

  Future<void> _loadWalletData() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    setState(() => _isLoading = true);

    try {
      // Lấy balance từ user doc
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();

      // [6B] Tài khoản ngân hàng nằm ở user_private (chỉ thợ và Admin đọc được); trước đây nằm trong users
      // nên ai đăng nhập cũng đọc được số tài khoản của thợ. Tài khoản chưa chuyển dữ liệu: lấy tạm bản cũ.
      final privateDoc = await FirebaseFirestore.instance.collection('user_private').doc(userId).get();
      final privateData = privateDoc.data() ?? const <String, dynamic>{};
      if (userDoc.exists) {
        final userData = userDoc.data()!;
        _balance = (userData['balance'] ?? 0).toDouble();
        _bankName = (privateData['bankName'] ?? userData['bankName']) as String?;
        _bankAccountNumber = (privateData['bankAccountNumber'] ?? userData['bankAccountNumber']) as String?;
        _bankAccountHolder = (privateData['bankAccountHolder'] ?? userData['bankAccountHolder']) as String?;
      }

      // Tính tổng thu nhập từ jobs completed
      // ĐÃ SỬA: trước đây cộng thẳng "estimatedPrice" (giá GỐC của đơn,
      // trước khi trừ hoa hồng hệ thống) — từ khi backend áp dụng hoa
      // hồng kiểu Grab/Shopee (xem commissionService.js), số tiền thợ
      // THỰC NHẬN là "technicianEarning" (đã trừ hoa hồng), nhỏ hơn giá
      // gốc. Dùng "estimatedPrice" khiến "Tổng thu nhập" hiển thị SAI,
      // cao hơn số tiền thật đã cộng vào ví. Ưu tiên "technicianEarning";
      // các đơn hoàn thành TRƯỚC khi có hệ thống hoa hồng (chưa có field
      // này) vẫn dùng "estimatedPrice" để không mất dữ liệu lịch sử.
      final completedJobs = await FirebaseFirestore.instance
          .collection('jobs')
          .where('technicianId', isEqualTo: userId)
          .where('status', whereIn: JobStatus.closedValues)
          .get();

      double total = 0.0;
      for (var doc in completedJobs.docs) {
        final data = doc.data();
        final netEarning = data['technicianEarning'];
        total += netEarning != null
            ? (netEarning as num).toDouble()
            : (data['estimatedPrice'] ?? 0).toDouble();
      }

      // "Đã rút" = tổng các yêu cầu ĐÃ CHUYỂN KHOẢN (PAID) do server ghi nhận
      final withdrawals = await WalletService().getWithdrawals(limit: 50);
      final paid = withdrawals
          .where((w) => w['status'] == 'PAID')
          .fold<double>(0, (sum, w) => sum + ((w['amount'] ?? 0) as num).toDouble());

      setState(() {
        _totalEarnings = total;
        _completedJobsCount = completedJobs.docs.length;
        _withdrawals = withdrawals;
        _totalWithdrawn = paid;
      });
    } catch (e) {
      print('Error loading wallet: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Ví tiền'),
        backgroundColor: const Color(0xFF00AEEF),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TransactionHistoryScreen()),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: _loadWalletData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // Balance Card
              _buildBalanceCard(),

              const SizedBox(height: 16),

              // Stats Cards
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      'Tổng thu nhập',
                      formatVnd(_totalEarnings),
                      Icons.trending_up,
                      Colors.green,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      'Đã rút',
                      formatVnd(_totalWithdrawn),
                      Icons.account_balance_wallet,
                      Colors.orange,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              _buildTierCard(),

              const SizedBox(height: 24),
              // [6B] Nạp tiền qua VNPAY / MoMo — cần để đủ tiền cọc nhận đơn (hộp thoại "thiếu cọc" dẫn tới đây).
              _buildActionButton(
                'Nạp tiền',
                Icons.add_circle_outline,
                Colors.teal,
                () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const TopupScreen()));
                  if (mounted) await _loadWalletData();
                },
              ),

              const SizedBox(height: 12),

              _buildActionButton(
                'Rút tiền',
                Icons.money,
                Colors.green,
                _balance > 0 ? _showWithdrawDialog : null,
              ),

              const SizedBox(height: 12),

              _buildActionButton(
                'Liên kết ngân hàng',
                Icons.account_balance,
                const Color(0xFF00AEEF),
                _showBankLinkDialog,
              ),

              const SizedBox(height: 12),

              _buildActionButton(
                'Lịch sử giao dịch',
                Icons.receipt_long,
                Colors.grey[700]!,
                    () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TransactionHistoryScreen()),
                  );
                },
              ),

              const SizedBox(height: 12),

              _buildActionButton(
                'Blockchain ví tiền',
                Icons.link_rounded,
                Colors.black87,
                    () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const BlockchainExplorerScreen()),
                  );
                },
              ),

              const SizedBox(height: 24),

              // Info
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.blue[700]),
                        const SizedBox(width: 8),
                        const Text(
                          'Lưu ý',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '• Số dư được cập nhật sau khi hoàn thành đơn\n'
                          '• Rút tiền tối thiểu 100.000đ\n'
                          '• Thời gian xử lý: 1-3 ngày làm việc\n'
                          '• Liên kết ngân hàng để rút tiền nhanh hơn',
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                  ],
                ),
              ),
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
          colors: [Color(0xFF00AEEF), Color(0xFF0086c3)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00AEEF).withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Số dư khả dụng',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          FitText(
            formatVnd(_balance),
            alignment: Alignment.centerLeft,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 36,
              fontWeight: FontWeight.bold,
            ),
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
                Icon(Icons.verified_user, color: Colors.white, size: 16),
                SizedBox(width: 6),
                Text(
                  'Đã xác minh',
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ĐÃ THÊM: hiển thị hạng thợ (Đồng/Bạc/Vàng/Kim cương) và tiến độ tới
  // hạng kế tiếp — hạng càng cao thì hoa hồng hệ thống thu càng thấp
  // (xem backend commissionService.js). Giúp thợ hiểu vì sao "Thu nhập"
  // của mình đã bị trừ hoa hồng và có động lực hoàn thành nhiều đơn hơn.
  Widget _buildTierCard() {
    final tier = resolveTechnicianTier(_completedJobsCount);
    final nextTier = resolveNextTechnicianTier(_completedJobsCount);
    final progress = nextTier == null
        ? 1.0
        : (_completedJobsCount / nextTier.minJobs).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: tier.color.withOpacity(0.12), shape: BoxShape.circle),
                child: Icon(tier.icon, color: tier.color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Hạng thợ: ${tier.name}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    Text('$_completedJobsCount đơn đã hoàn thành', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: tier.color.withOpacity(0.12),
              valueColor: AlwaysStoppedAnimation<Color>(tier.color),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            nextTier == null
                ? 'Bạn đã đạt hạng cao nhất — hoa hồng ở mức ưu đãi nhất!'
                : 'Hoàn thành thêm ${nextTier.minJobs - _completedJobsCount} đơn để lên hạng ${nextTier.name}, giảm thêm % hoa hồng.',
            style: TextStyle(fontSize: 11.5, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 12),
          FitText(
            title,
            alignment: Alignment.centerLeft,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          FitText(
            value,
            alignment: Alignment.centerLeft,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(String label, IconData icon, Color color, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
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
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(Icons.chevron_right, color: Colors.grey[400]),
          ],
        ),
      ),
    );
  }

  void _showWithdrawDialog() {
    final amountController = TextEditingController();
    String? errorText;
    bool isSubmitting = false;
    final hasPending = _withdrawals.any((w) => w['status'] == 'PENDING');

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          // Rút tiền do SERVER xử lý (POST /api/wallet/withdrawals): server kiểm số dư, hạn mức,
          // trừ ví và ghi sổ cái trong một giao dịch; Admin chuyển khoản rồi xác nhận.
          // App KHÔNG còn tự trừ `balance` (Firestore Rules đã chặn).
          Future<void> handleConfirm() async {
            final raw = amountController.text.trim().replaceAll('.', '').replaceAll(',', '');
            final amount = int.tryParse(raw);
            if (amount == null || amount <= 0) {
              setDialogState(() => errorText = 'Vui lòng nhập số tiền hợp lệ');
              return;
            }
            if (amount > _balance) {
              setDialogState(() => errorText = 'Số tiền vượt quá số dư khả dụng');
              return;
            }
            setDialogState(() {
              errorText = null;
              isSubmitting = true;
            });

            final result = await WalletService().requestWithdrawal(
              amount: amount,
              bankName: _bankName ?? '',
              accountNumber: _bankAccountNumber ?? '',
              accountHolder: _bankAccountHolder ?? '',
            );
            if (result['success'] == true) {
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              await _loadWalletData();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Đã gửi yêu cầu rút tiền. Số tiền được tạm giữ và chuyển về tài khoản sau khi bộ phận tài chính duyệt.'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            } else {
              setDialogState(() {
                isSubmitting = false;
                errorText = result['message'] as String? ?? 'Không gửi được yêu cầu rút tiền';
              });
            }
          }

          return AlertDialog(
            scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
            title: const Text('Rút tiền'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Số dư: ${formatVnd(_balance)}'),
                if (hasPending) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Bạn đang có một yêu cầu rút tiền chờ duyệt. Vui lòng chờ xử lý xong trước khi gửi yêu cầu mới.',
                    style: TextStyle(fontSize: 12, color: Colors.orange[800]),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  enabled: !isSubmitting && !hasPending,
                  decoration: InputDecoration(
                    labelText: 'Số tiền muốn rút',
                    suffixText: 'đ',
                    border: const OutlineInputBorder(),
                    errorText: errorText,
                    errorMaxLines: 3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _bankAccountNumber == null
                      ? 'Bạn chưa liên kết ngân hàng. Vui lòng liên kết trước khi rút tiền.'
                      : 'Nhận về: $_bankName - $_bankAccountNumber ($_bankAccountHolder)',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.pop(dialogContext),
                child: const Text('Hủy'),
              ),
              ElevatedButton(
                onPressed: (isSubmitting || hasPending || _bankAccountNumber == null) ? null : handleConfirm,
                child: isSubmitting
                    ? const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Xác nhận'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showBankLinkDialog() {
    // ĐÃ SỬA: 3 TextField này trước đây không có "controller", nên dù
    // người dùng gõ gì, bấm "Lưu" cũng không lấy được dữ liệu và không
    // ghi gì vào Firestore — chỉ hiện thông báo giả "Đã lưu thông tin".
    final bankNameController = TextEditingController(text: _bankName);
    final accountNumberController = TextEditingController(text: _bankAccountNumber);
    final accountHolderController = TextEditingController(text: _bankAccountHolder);
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> handleSave() async {
            if (bankNameController.text.trim().isEmpty ||
                accountNumberController.text.trim().isEmpty ||
                accountHolderController.text.trim().isEmpty) {
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(content: Text('Vui lòng nhập đầy đủ thông tin')),
              );
              return;
            }
            final accountNumber = accountNumberController.text.replaceAll(RegExp(r'[\s.\-]'), '');
            if (!RegExp(r'^[0-9]{6,20}$').hasMatch(accountNumber)) {
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(content: Text('Số tài khoản chỉ gồm 6–20 chữ số')),
              );
              return;
            }

            final userId = FirebaseAuth.instance.currentUser?.uid;
            if (userId == null) return;

            setDialogState(() => isSaving = true);
            try {
              await FirebaseFirestore.instance.collection('user_private').doc(userId).set({
                'bankName': bankNameController.text.trim(),
                'bankAccountNumber': accountNumber,
                'bankAccountHolder': accountHolderController.text.trim(),
                'updatedAt': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true));
              // Gỡ bản cũ khỏi users (nếu tài khoản chưa chuyển dữ liệu).
              final userRef = FirebaseFirestore.instance.collection('users').doc(userId);
              final legacy = (await userRef.get()).data() ?? const <String, dynamic>{};
              final stale = ['bankName', 'bankAccountNumber', 'bankAccountHolder'].where(legacy.containsKey).toList();
              if (stale.isNotEmpty) {
                await userRef.update({for (final k in stale) k: FieldValue.delete()});
              }

              setState(() {
                _bankName = bankNameController.text.trim();
                _bankAccountNumber = accountNumber;
                _bankAccountHolder = accountHolderController.text.trim();
              });

              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Đã lưu thông tin ngân hàng'), backgroundColor: Colors.green),
                );
              }
            } catch (e) {
              setDialogState(() => isSaving = false);
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red),
              );
            }
          }

          return AlertDialog(
            scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
            title: const Text('Liên kết ngân hàng'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: bankNameController,
                  enabled: !isSaving,
                  decoration: const InputDecoration(
                    labelText: 'Tên ngân hàng',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: accountNumberController,
                  enabled: !isSaving,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Số tài khoản',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: accountHolderController,
                  enabled: !isSaving,
                  decoration: const InputDecoration(
                    labelText: 'Tên chủ tài khoản',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
                child: const Text('Hủy'),
              ),
              ElevatedButton(
                onPressed: isSaving ? null : handleSave,
                child: isSaving
                    ? const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Lưu'),
              ),
            ],
          );
        },
      ),
    );
  }
}
