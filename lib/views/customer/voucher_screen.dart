// lib/views/customer/voucher_screen.dart
//
// NÂNG CẤP: trước đây toàn bộ voucher là DỮ LIỆU GIẢ nằm cứng trong
// code, và "Lưu voucher" chỉ thay đổi state cục bộ trong RAM — thoát
// app / mở lại là mất hết, không có gì được lưu thật. Giờ:
//   - Voucher hệ thống đọc từ Firestore collection 'vouchers' (Admin
//     có thể quản lý sau này); nếu collection trống (chưa seed dữ
//     liệu), vẫn hiển thị vài voucher mẫu để demo không bị trống trơn.
//   - Khi khách "Lưu" voucher, ghi thật vào
//     users/{uid}/myVouchers/{code} — tồn tại vĩnh viễn, đúng khách đó
//     mở lại app vẫn thấy, không mất khi tắt app.
//   - Hiển thị rõ trạng thái "Hết hạn" cho voucher đã quá hạn sử dụng.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:flutter/services.dart';

class VoucherScreen extends StatefulWidget {
  const VoucherScreen({super.key});

  @override
  State<VoucherScreen> createState() => _VoucherScreenState();
}

class _VoucherScreenState extends State<VoucherScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Voucher mẫu — chỉ dùng khi Firestore collection 'vouchers' chưa có
  // dữ liệu (demo lần đầu / Admin chưa seed), để màn hình không trống trơn.
  static final List<Map<String, dynamic>> _fallbackSystemVouchers = [
    {
      'code': 'TAIKHOAN100',
      'title': 'Giảm 100k cho tài khoản mới',
      'description': 'Dành cho khách hàng mới đăng ký',
      'discount': '100.000đ',
      'expiry': '31/12/2026',
      'minOrder': '300.000đ',
      'type': 'discount',
    },
    {
      'code': 'WEEKEND20',
      'title': 'Giảm 20% cuối tuần',
      'description': 'Áp dụng T7, CN',
      'discount': '20%',
      'expiry': '31/12/2026',
      'minOrder': '150.000đ',
      'type': 'discount',
    },
    {
      'code': 'FREESHIP',
      'title': 'Miễn phí di chuyển',
      'description': 'Miễn phí phí di chuyển trong 5km',
      'discount': 'Free',
      'expiry': '30/11/2026',
      'minOrder': '0đ',
      'type': 'freeship',
    },
  ];

  List<Map<String, dynamic>> _systemVouchers = [];
  List<Map<String, dynamic>> _myVouchers = [];
  bool _isLoading = true;
  bool _isCollecting = false;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadVouchers();
  }

  Future<void> _loadVouchers() async {
    setState(() => _isLoading = true);
    try {
      final systemSnap = await FirebaseFirestore.instance
          .collection('vouchers')
          .where('isActive', isEqualTo: true)
          .get();

      final systemVouchers = systemSnap.docs.map((d) => {'code': d.id, ...d.data()}).toList();

      List<Map<String, dynamic>> myVouchers = [];
      if (_uid != null) {
        final mySnap = await FirebaseFirestore.instance
            .collection('users')
            .doc(_uid)
            .collection('myVouchers')
            .orderBy('collectedAt', descending: true)
            .get();
        myVouchers = mySnap.docs.map((d) => {'code': d.id, ...d.data()}).toList();
      }

      if (!mounted) return;
      setState(() {
        _systemVouchers = systemVouchers.isNotEmpty ? systemVouchers : _fallbackSystemVouchers;
        _myVouchers = myVouchers;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Lỗi tải voucher: $e');
      if (!mounted) return;
      setState(() {
        _systemVouchers = _fallbackSystemVouchers;
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _availableVouchers {
    final myCodes = _myVouchers.map((v) => v['code']).toSet();
    return _systemVouchers.where((v) => !myCodes.contains(v['code'])).toList();
  }

  void _copyVoucherCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã sao chép mã: $code'),
        duration: const Duration(seconds: 2),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _collectVoucher(Map<String, dynamic> voucher) async {
    final uid = _uid;
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng đăng nhập để lưu voucher')),
      );
      return;
    }
    if (_isCollecting) return;
    setState(() => _isCollecting = true);

    try {
      final code = voucher['code'] as String;
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('myVouchers')
          .doc(code)
          .set({
        'title': voucher['title'],
        'description': voucher['description'],
        'discount': voucher['discount'],
        'expiry': voucher['expiry'],
        'minOrder': voucher['minOrder'],
        'type': voucher['type'],
        'isUsed': false,
        'collectedAt': FieldValue.serverTimestamp(),
      });

      await _loadVouchers();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Đã lưu voucher: $code'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi lưu voucher: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCollecting = false);
    }
  }

  bool _isExpired(Map<String, dynamic> voucher) {
    final expiryStr = voucher['expiry'] as String?;
    if (expiryStr == null) return false;
    // Định dạng hiển thị 'dd/MM/yyyy'
    final parts = expiryStr.split('/');
    if (parts.length != 3) return false;
    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[2]);
    if (day == null || month == null || year == null) return false;
    final expiryDate = DateTime(year, month, day, 23, 59, 59);
    return DateTime.now().isAfter(expiryDate);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Voucher'),
        backgroundColor: const Color(0xFF00AEEF),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(text: 'Voucher của tôi'),
            Tab(text: 'Voucher có sẵn'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadVouchers,
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildMyVouchers(),
                  _buildAvailableVouchers(),
                ],
              ),
            ),
    );
  }

  Widget _buildMyVouchers() {
    if (_myVouchers.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 400,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.card_giftcard, size: 70, color: Colors.grey[300]),
                  const SizedBox(height: 16),
                  Text(
                    'Chưa có voucher nào',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Lưu voucher từ tab "Voucher có sẵn"',
                    style: TextStyle(color: Colors.grey[500]),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _myVouchers.length,
      itemBuilder: (context, index) {
        return _buildVoucherCard(_myVouchers[index], isMyVoucher: true);
      },
    );
  }

  Widget _buildAvailableVouchers() {
    if (_availableVouchers.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(
            height: 400,
            child: Center(child: Text('Không có voucher khả dụng')),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _availableVouchers.length,
      itemBuilder: (context, index) {
        return _buildVoucherCard(_availableVouchers[index], isMyVoucher: false);
      },
    );
  }

  Widget _buildVoucherCard(Map<String, dynamic> voucher, {required bool isMyVoucher}) {
    final isDiscount = voucher['type'] == 'discount';
    final isUsed = isMyVoucher && (voucher['isUsed'] == true);
    final isExpired = _isExpired(voucher);
    final isInactive = isUsed || isExpired;

    return Opacity(
      opacity: isInactive ? 0.55 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDiscount
                ? [const Color(0xFF00AEEF), const Color(0xFF0086c3)]
                : [Colors.orange, Colors.deepOrange],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: isDiscount
                  ? const Color(0xFF00AEEF).withOpacity(0.3)
                  : Colors.orange.withOpacity(0.3),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            children: [
              // Dashed border effect
              Positioned.fill(
                child: CustomPaint(
                  painter: DashedBorderPainter(),
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            isDiscount ? Icons.local_offer : Icons.local_shipping,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FitText(
                                voucher['discount'],
                                alignment: Alignment.centerLeft,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                voucher['title'],
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isUsed)
                          _buildStatusBadge('ĐÃ DÙNG')
                        else if (isExpired)
                          _buildStatusBadge('HẾT HẠN'),
                      ],
                    ),

                    const SizedBox(height: 16),

                    Text(
                      voucher['description'],
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 13,
                      ),
                    ),

                    const SizedBox(height: 12),

                    Row(
                      children: [
                        Icon(Icons.shopping_bag, color: Colors.white.withOpacity(0.7), size: 14),
                        const SizedBox(width: 4),
                        Expanded(
                        child:Text(
                          'Đơn tối thiểu: ${voucher['minOrder']}',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.9),
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.access_time, color: Colors.white.withOpacity(0.7), size: 14),
                        const SizedBox(width: 4),
                        Text(
                          'HSD: ${voucher['expiry']}',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.9),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              voucher['code'],
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          if (isMyVoucher)
                            InkWell(
                              onTap: isInactive ? null : () => _copyVoucherCode(voucher['code']),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isInactive ? Colors.grey : const Color(0xFF00AEEF),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.copy, color: Colors.white, size: 16),
                                    SizedBox(width: 4),
                                    Text(
                                      'Sao chép',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            InkWell(
                              onTap: (_isCollecting || isExpired) ? null : () => _collectVoucher(voucher),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isExpired ? Colors.grey : Colors.green,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.add, color: Colors.white, size: 16),
                                    SizedBox(width: 4),
                                    Text(
                                      'Lưu',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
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

  Widget _buildStatusBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.35),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
}

class DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.3)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    const dashWidth = 10;
    const dashSpace = 5;
    double startX = 0;

    while (startX < size.width) {
      canvas.drawLine(
        Offset(startX, 0),
        Offset(startX + dashWidth, 0),
        paint,
      );
      startX += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}
