// lib/views/customer/cart_screen.dart
// ============================================================
// GIỎ HÀNG / THANH TOÁN — Cửa hàng vật tư & dụng cụ.
//
// Bố cục: Thông tin nhận hàng → Sản phẩm → Ghi chú → Thanh toán → Tóm tắt,
// thanh "Tổng cộng / Đặt hàng" cố định phía dưới (chiều cao vừa nội dung).
//
// Đơn ghi vào collection `product_orders` (rules: khách tạo đơn của chính mình,
// chỉ Admin cập nhật). Chưa có API trừ ví cho đơn vật tư nên chỉ có COD và
// chuyển khoản (nhân viên liên hệ xác nhận) — không hiển thị lựa chọn "ví" giả.
// ============================================================
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/product_model.dart';
import '../../providers/cart_provider.dart';
import '../../services/contact_service.dart';

const Color _kPrimary = Color(0xFF00AEEF);
const Color _kBg = Color(0xFFF6F8FA);
const Color _kText = Color(0xFF1A1A2E);
const Color _kPrice = Color(0xFFEF4444);

/// Ngưỡng miễn phí vận chuyển — khớp banner "Miễn phí vận chuyển cho đơn từ 200.000đ" ở ShoppingScreen.
const double _kFreeShipThreshold = 200000;

String formatShopPrice(num price) {
  final s = price.round().toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    final posFromEnd = s.length - i;
    buf.write(s[i]);
    if (posFromEnd > 1 && posFromEnd % 3 == 1) buf.write('.');
  }
  return '${buf}đ';
}

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  String _paymentMethod = 'cod';
  bool _isPlacingOrder = false;
  bool _loadingProfile = true;

  static const _paymentOptions = [
    (value: 'cod', icon: Icons.local_shipping_rounded, title: 'Thanh toán khi nhận hàng (COD)', sub: 'Trả tiền mặt cho nhân viên giao hàng'),
    (value: 'bank', icon: Icons.account_balance_rounded, title: 'Chuyển khoản ngân hàng', sub: 'Nhân viên gửi thông tin chuyển khoản khi xác nhận đơn'),
  ];

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _noteCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  /// Điền sẵn tên/địa chỉ (users/{uid}) và số điện thoại (user_private). Mỗi nguồn đọc riêng:
  /// một nguồn lỗi (vd rules chưa cho đọc) không chặn nguồn kia, khách vẫn tự nhập được.
  Future<void> _loadProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final data = (await FirebaseFirestore.instance.collection('users').doc(user.uid).get()).data();
        if (data != null) {
          _nameCtrl.text = (data['name'] ?? user.displayName ?? '').toString();
          _addressCtrl.text = (data['address'] ?? '').toString();
        }
      } catch (e) {
        debugPrint('Giỏ hàng: không đọc được hồ sơ: $e');
      }
      try {
        _phoneCtrl.text = await ContactService().getMyPhone();
      } catch (e) {
        debugPrint('Giỏ hàng: không đọc được số điện thoại: $e');
      }
    }
    if (mounted) setState(() => _loadingProfile = false);
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? Colors.red.shade700 : _kText,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(msg),
      ));
  }

  Future<void> _placeOrder(CartProvider cart) async {
    if (cart.isEmpty || _isPlacingOrder) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      _snack('Vui lòng điền đủ thông tin nhận hàng', error: true);
      // Ô bị lỗi nằm ở khu "Thông tin nhận hàng" đầu trang → cuộn lên cho khách thấy.
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
      }
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _snack('Bạn cần đăng nhập để đặt hàng', error: true);
      return;
    }

    final confirmed = await _confirmOrder(cart);
    if (confirmed != true || !mounted) return;

    setState(() => _isPlacingOrder = true);
    try {
      final items = cart.cartLines
          .map((line) => {
                'productId': line.key.id,
                'name': line.key.name,
                'price': line.key.price,
                'quantity': line.value,
                'unit': line.key.unit,
              })
          .toList();
      final ref = await FirebaseFirestore.instance.collection('product_orders').add({
        'customerId': user.uid,
        'customerName': _nameCtrl.text.trim(),
        'customerPhone': ContactService.normalizePhone(_phoneCtrl.text) ?? _phoneCtrl.text.trim(),
        'items': items,
        'itemCount': cart.itemCount,
        'total': cart.total,
        'address': _addressCtrl.text.trim(),
        'note': _noteCtrl.text.trim(),
        'paymentMethod': _paymentMethod,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      cart.clear();
      if (!mounted) return;
      await _showSuccess(ref.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) _snack('Đặt hàng thất bại, vui lòng thử lại. ($e)', error: true);
    } finally {
      if (mounted) setState(() => _isPlacingOrder = false);
    }
  }

  Future<bool?> _confirmOrder(CartProvider cart) {
    final payment = _paymentOptions.firstWhere((o) => o.value == _paymentMethod);
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Xác nhận đặt hàng', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _confirmRow('Số sản phẩm', '${cart.itemCount}'),
            _confirmRow('Tổng tiền hàng', formatShopPrice(cart.total)),
            _confirmRow('Thanh toán', payment.title),
            const SizedBox(height: 8),
            Text('Giao đến: ${_addressCtrl.text.trim()}',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.35)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Xem lại')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _kPrimary),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đặt hàng'),
          ),
        ],
      ),
    );
  }

  Widget _confirmRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 110, child: Text(label, style: TextStyle(fontSize: 13, color: Colors.grey.shade600))),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
          ],
        ),
      );

  Future<void> _showSuccess(String orderId) {
    final code = orderId.substring(0, orderId.length < 8 ? orderId.length : 8).toUpperCase();
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: const Color(0xFF10B981).withValues(alpha: 0.12), shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, color: Color(0xFF10B981), size: 38),
            ),
            const SizedBox(height: 14),
            const Text('Đặt hàng thành công', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('Mã đơn #$code', style: const TextStyle(fontWeight: FontWeight.w700, color: _kPrimary)),
            const SizedBox(height: 10),
            Text(
              'Chúng tôi sẽ gọi số ${_phoneCtrl.text.trim()} để xác nhận và giao hàng sớm nhất.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.4),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _kPrimary, padding: const EdgeInsets.symmetric(vertical: 12)),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Tiếp tục mua sắm'),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── BUILD ─────────────────────────────
  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final lines = cart.cartLines;

    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        title: Text(lines.isEmpty ? 'Giỏ hàng' : 'Giỏ hàng (${cart.itemCount})'),
        centerTitle: false,
        backgroundColor: _kPrimary,
        foregroundColor: Colors.white,
        actions: [
          if (lines.isNotEmpty)
            TextButton(
              onPressed: _isPlacingOrder ? null : () => _confirmClear(cart),
              child: const Text('Xóa hết', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
      body: lines.isEmpty
          ? _buildEmptyCart()
          : Form(
              key: _formKey,
              child: ListView(
                controller: _scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  _section(
                    icon: Icons.location_on_rounded,
                    title: 'Thông tin nhận hàng',
                    child: _loadingProfile
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
                          )
                        : _buildReceiverFields(),
                  ),
                  const SizedBox(height: 12),
                  _section(
                    icon: Icons.inventory_2_rounded,
                    title: 'Sản phẩm',
                    trailing: Text('${cart.itemCount} món', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    child: Column(
                      children: [
                        for (int i = 0; i < lines.length; i++) ...[
                          _buildCartItem(cart, lines[i].key, lines[i].value),
                          if (i != lines.length - 1) Divider(height: 24, color: Colors.grey.shade200),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _section(
                    icon: Icons.sticky_note_2_rounded,
                    title: 'Ghi chú cho cửa hàng',
                    child: TextFormField(
                      controller: _noteCtrl,
                      maxLines: 2,
                      maxLength: 200,
                      textInputAction: TextInputAction.done,
                      decoration: _inputDecoration('Ví dụ: giao giờ hành chính, gọi trước khi giao…'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _section(
                    icon: Icons.payments_rounded,
                    title: 'Phương thức thanh toán',
                    child: Column(children: [for (final o in _paymentOptions) _buildPaymentOption(o)]),
                  ),
                  const SizedBox(height: 12),
                  _section(
                    icon: Icons.receipt_long_rounded,
                    title: 'Tóm tắt đơn hàng',
                    child: _buildSummary(cart),
                  ),
                ],
              ),
            ),
      bottomNavigationBar: lines.isEmpty ? null : _buildCheckoutBar(cart),
    );
  }

  Widget _buildReceiverFields() {
    return Column(
      children: [
        TextFormField(
          controller: _nameCtrl,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: _inputDecoration('Họ và tên người nhận', icon: Icons.person_outline_rounded),
          validator: (v) => (v ?? '').trim().length < 2 ? 'Vui lòng nhập tên người nhận' : null,
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))],
          decoration: _inputDecoration('Số điện thoại', icon: Icons.phone_outlined),
          validator: (v) => ContactService.validatePhone(v),
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _addressCtrl,
          maxLines: 2,
          minLines: 1,
          textInputAction: TextInputAction.done,
          decoration: _inputDecoration('Địa chỉ: số nhà, đường, phường/xã, quận/huyện', icon: Icons.home_outlined),
          validator: (v) => (v ?? '').trim().length < 8 ? 'Vui lòng nhập địa chỉ nhận hàng đầy đủ' : null,
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String hint, {IconData? icon}) {
    OutlineInputBorder border(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c));
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
      prefixIcon: icon == null ? null : Icon(icon, color: _kPrimary, size: 20),
      isDense: true,
      filled: true,
      fillColor: const Color(0xFFFAFBFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: border(Colors.grey.shade300),
      enabledBorder: border(Colors.grey.shade300),
      focusedBorder: border(_kPrimary),
      errorBorder: border(Colors.red.shade300),
      focusedErrorBorder: border(Colors.red.shade400),
    );
  }

  Widget _section({required IconData icon, required String title, Widget? trailing, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: _kPrimary),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _kText))),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildCartItem(CartProvider cart, Product p, int qty) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 64,
            height: 64,
            color: p.color.withValues(alpha: 0.10),
            child: (p.imageUrl != null && p.imageUrl!.isNotEmpty)
                ? Image.network(p.imageUrl!, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Icon(p.icon, color: p.color, size: 28))
                : Icon(p.icon, color: p.color, size: 28),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.3)),
                  ),
                  InkWell(
                    onTap: () => cart.remove(p.id),
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6, bottom: 4),
                      child: Icon(Icons.close_rounded, size: 18, color: Colors.grey.shade500),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text('${formatShopPrice(p.price)} / ${p.unit}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              const SizedBox(height: 8),
              Row(
                children: [
                  _QtyStepper(
                    qty: qty,
                    onMinus: () => cart.decrement(p.id),
                    onPlus: () => cart.increment(p.id),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FitText(formatShopPrice(p.price * qty),
                        alignment: Alignment.centerRight,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _kPrice)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentOption(({String value, IconData icon, String title, String sub}) o) {
    final selected = _paymentMethod == o.value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => setState(() => _paymentMethod = o.value),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? _kPrimary.withValues(alpha: 0.06) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? _kPrimary : Colors.grey.shade300, width: selected ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Icon(o.icon, size: 22, color: selected ? _kPrimary : Colors.grey.shade500),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(o.title, style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w700 : FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(o.sub, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600, height: 1.3)),
                  ],
                ),
              ),
              Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  size: 20, color: selected ? _kPrimary : Colors.grey.shade400),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummary(CartProvider cart) {
    final freeShip = cart.total >= _kFreeShipThreshold;
    return Column(
      children: [
        _summaryRow('Tiền hàng (${cart.itemCount} món)', formatShopPrice(cart.total)),
        _summaryRow(
          'Phí vận chuyển',
          freeShip ? 'Miễn phí' : 'Báo khi xác nhận đơn',
          valueColor: freeShip ? const Color(0xFF10B981) : Colors.grey.shade700,
        ),
        if (!freeShip)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(Icons.local_offer_outlined, size: 14, color: Colors.orange.shade700),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Mua thêm ${formatShopPrice(_kFreeShipThreshold - cart.total)} để được miễn phí vận chuyển',
                    style: TextStyle(fontSize: 11.5, color: Colors.orange.shade800),
                  ),
                ),
              ],
            ),
          ),
        Divider(height: 22, color: Colors.grey.shade200),
        _summaryRow('Tổng thanh toán', formatShopPrice(cart.total), bold: true, valueColor: _kPrice),
      ],
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false, Color? valueColor}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(fontSize: bold ? 14 : 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                      color: bold ? _kText : Colors.grey.shade700)),
            ),
            Text(value,
                style: TextStyle(fontSize: bold ? 16 : 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    color: valueColor ?? _kText)),
          ],
        ),
      );

  /// Thanh đặt hàng cố định. Column phải `mainAxisSize: min`: trong bottomNavigationBar, Column mặc định (max)
  /// giãn hết chiều cao màn hình và che toàn bộ nội dung (lỗi cũ).
  Widget _buildCheckoutBar(CartProvider cart) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tổng thanh toán', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(formatShopPrice(cart.total),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _kPrice)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _isPlacingOrder || _loadingProfile ? null : () => _placeOrder(cart),
                  style: FilledButton.styleFrom(
                    backgroundColor: _kPrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: _isPlacingOrder
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.shopping_bag_rounded, size: 20),
                  label: Text(_isPlacingOrder ? 'Đang đặt…' : 'Đặt hàng',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClear(CartProvider cart) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('Xóa toàn bộ giỏ hàng?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xóa', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok == true) cart.clear();
  }

  Widget _buildEmptyCart() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(color: _kPrimary.withValues(alpha: 0.08), shape: BoxShape.circle),
              child: const Icon(Icons.shopping_cart_outlined, size: 54, color: _kPrimary),
            ),
            const SizedBox(height: 18),
            const Text('Giỏ hàng đang trống', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _kText)),
            const SizedBox(height: 6),
            Text('Hãy chọn thêm vài món đồ nghề nhé!', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(
                backgroundColor: _kPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Tiếp tục mua sắm'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QtyStepper extends StatelessWidget {
  final int qty;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  const _QtyStepper({required this.qty, required this.onMinus, required this.onPlus});

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, VoidCallback onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(width: 30, height: 30, child: Icon(icon, size: 16, color: _kPrimary)),
        );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(qty <= 1 ? Icons.delete_outline_rounded : Icons.remove_rounded, onMinus),
          Container(
            constraints: const BoxConstraints(minWidth: 30),
            alignment: Alignment.center,
            child: Text('$qty', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          ),
          btn(Icons.add_rounded, onPlus),
        ],
      ),
    );
  }
}
