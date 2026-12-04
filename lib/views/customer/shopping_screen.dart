// lib/views/customer/shopping_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:provider/provider.dart';
import '../../models/product_model.dart';
import '../../providers/cart_provider.dart';
import 'cart_screen.dart';

/// Màn hình "Cửa hàng vật tư & dụng cụ" — thiết kế theo phong cách
/// e-commerce hiện đại (tương tự Shopee/Lazada).
class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({super.key});

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  static const Color primaryColor = Color(0xFF00AEEF);
  static const Color bgColor = Color(0xFFF6F8FA);

  // ĐÃ SỬA: trước đây danh sách sản phẩm bị viết cứng (mock data) ngay
  // trong code Flutter -> Admin không có cách nào thêm/sửa/xoá sản phẩm
  // mà không build lại app. Nay đọc TRỰC TIẾP từ Firestore collection
  // 'products' (Admin quản lý qua trang "Quản lý sản phẩm" trên web
  // admin), giống hệt cách app đang đọc collection 'users' để lấy danh
  // sách thợ nổi bật -> Admin thêm/sửa/xoá là app cập nhật ngay lập
  // tức (realtime), không cần build lại app.
  //
  // `_allProducts` vẫn giữ giá trị mặc định = dữ liệu mẫu (mock) để màn
  // hình không bị trống trơn trong lúc đang tải, hoặc khi Admin CHƯA
  // thêm sản phẩm thật nào trên Firestore.
  List<Product> _allProducts = ProductMockData.products;
  final List<ProductCategory> _categories = ProductMockData.categories;

  // ĐÃ SỬA (nguyên nhân chính gây "màn hình trắng" khi bấm "Thêm vào
  // giỏ"): trước đây `_productsStream` là 1 GETTER, nghĩa là mỗi lần
  // build() chạy lại thì Firestore.snapshots() được gọi MỚI hoàn toàn
  // -> tạo ra 1 Stream instance khác. Mỗi lần bấm "Thêm vào giỏ",
  // CartProvider.notifyListeners() khiến ShoppingScreen build lại
  // (do context.watch<CartProvider>()) -> StreamBuilder nhận 1 stream
  // MỚI -> tự reset AsyncSnapshot về connectionState = waiting,
  // hasData = false -> toàn bộ danh sách sản phẩm/banner biến mất
  // trong chốc lát (hoặc lâu hơn nếu mạng chậm), tạo cảm giác "màn
  // hình trắng" ngay sau khi bấm thêm giỏ hàng.
  //
  // NAY: dùng `late final` để Stream chỉ được tạo DUY NHẤT 1 LẦN khi
  // State được khởi tạo, dùng lại cho mọi lần rebuild sau đó ->
  // StreamBuilder giữ nguyên dữ liệu đã tải, không còn bị "trắng"
  // hay nháy lại mỗi khi giỏ hàng thay đổi.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _productsStream =
      FirebaseFirestore.instance
          .collection('products')
          .where('isActive', isEqualTo: true)
          .snapshots();


  String _selectedCategory = 'Tất cả';
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  // Banner khuyến mãi
  final List<Map<String, dynamic>> _shopBanners = [
    {
      'title': '🔧 Sale sốc dụng cụ sửa chữa',
      'sub': 'Giảm đến 40% toàn bộ dụng cụ điện',
      'colors': [const Color(0xFFFF9500), const Color(0xFFFF5F00)],
    },
    {
      'title': '🚚 Miễn phí vận chuyển',
      'sub': 'Cho đơn hàng từ 200.000đ',
      'colors': [const Color(0xFF00AEEF), const Color(0xFF0057B8)],
    },
    {
      'title': '🛠️ Vật tư chính hãng',
      'sub': 'Cam kết chất lượng, bảo hành rõ ràng',
      'colors': [const Color(0xFF10B981), const Color(0xFF059669)],
    },
  ];
  int _currentBanner = 0;
  final PageController _bannerCtrl = PageController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _bannerCtrl.dispose();
    super.dispose();
  }

  List<Product> get _filteredProducts {
    return _allProducts.where((p) {
      final matchCategory =
          _selectedCategory == 'Tất cả' || p.category == _selectedCategory;
      final matchSearch = _searchQuery.isEmpty ||
          p.name.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchCategory && matchSearch;
    }).toList();
  }

  void _addToCart(Product product) {
    context.read<CartProvider>().add(product);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1A1A2E),
        duration: const Duration(milliseconds: 1200),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded,
                color: Color(0xFF10B981), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Đã thêm "${product.name}" vào giỏ',
                  style: const TextStyle(fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }

  String _formatPrice(double price) {
    final s = price.toStringAsFixed(0);
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final posFromEnd = s.length - i;
      buf.write(s[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) buf.write('.');
    }
    return '${buf}đ';
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(cart.itemCount),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _productsStream,
                builder: (context, snapshot) {
                  // Đang tải lần đầu và CHƯA có dữ liệu cũ nào để hiển thị
                  // -> hiện loading indicator, TUYỆT ĐỐI không để trả về
                  // màn hình trắng không rõ nguyên nhân.
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  // Có lỗi kết nối Firestore (vd mất mạng, sai rule) -> vẫn
                  // hiển thị được giao diện với dữ liệu mẫu/dữ liệu cũ thay
                  // vì để toàn bộ cây widget "nổ" và làm trắng xoá màn hình.
                  if (snapshot.hasError) {
                    debugPrint('⚠️ Lỗi tải sản phẩm: ${snapshot.error}');
                  } else if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
                    // Có dữ liệu thật từ Firestore (Admin đã thêm) -> dùng
                    // dữ liệu thật. Mỗi Product.fromFirestore được parse an
                    // toàn (null-safe) từng field riêng lẻ trong try/catch để
                    // 1 sản phẩm lỗi dữ liệu không làm sập cả danh sách.
                    final parsed = <Product>[];
                    for (final d in snapshot.data!.docs) {
                      try {
                        parsed.add(Product.fromFirestore(d.id, d.data()));
                      } catch (e) {
                        debugPrint('⚠️ Bỏ qua sản phẩm lỗi dữ liệu ${d.id}: $e');
                      }
                    }
                    if (parsed.isNotEmpty) _allProducts = parsed;
                  }

                  // Đồng bộ danh sách sản phẩm mới nhất sang CartProvider để
                  // CartScreen luôn tính đúng tổng tiền/tên/giá hiện tại.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      context.read<CartProvider>().updateCatalog(_allProducts);
                    }
                  });

                  return RefreshIndicator(
                    color: primaryColor,
                    onRefresh: _handleRefresh,
                    child: CustomScrollView(
                      // Luôn cho phép kéo để vuốt làm mới, kể cả khi nội
                      // dung ngắn hơn màn hình.
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 16),
                              _buildBanners(),
                              const SizedBox(height: 20),
                              _buildCategories(),
                              const SizedBox(height: 20),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                                child: Text(
                                  _selectedCategory == 'Tất cả'
                                      ? 'Tất cả sản phẩm (${_filteredProducts.length})'
                                      : '$_selectedCategory (${_filteredProducts.length})',
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF1A1A2E)),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ),
                        _buildProductGrid(),
                        const SliverToBoxAdapter(child: SizedBox(height: 24)),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: cart.itemCount > 0 ? _buildCartBar(cart) : null,
    );
  }

  /// Vuốt để làm mới (RefreshIndicator) — chủ động lấy lại dữ liệu sản
  /// phẩm mới nhất 1 lần từ Firestore (bên cạnh luồng realtime đang chạy
  /// nền), để khách chắc chắn thấy dữ liệu mới nhất ngay khi vuốt xuống.
  Future<void> _handleRefresh() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('products')
          .where('isActive', isEqualTo: true)
          .get();
      if (snapshot.docs.isNotEmpty) {
        final parsed = <Product>[];
        for (final d in snapshot.docs) {
          try {
            parsed.add(Product.fromFirestore(d.id, d.data()));
          } catch (_) {}
        }
        if (parsed.isNotEmpty && mounted) {
          setState(() => _allProducts = parsed);
        }
      }
    } catch (e) {
      debugPrint('⚠️ Lỗi làm mới danh sách sản phẩm: $e');
    }
  }

  // ── Top bar: search + cart ──────────────────────────────────
  Widget _buildTopBar(int cartItemCount) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [primaryColor, Color(0xFF0057B8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back_rounded,
                  color: Colors.white, size: 22),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded,
                      color: Colors.grey, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: const InputDecoration(
                        hintText: 'Tìm dụng cụ, vật tư...',
                        hintStyle: TextStyle(color: Colors.grey, fontSize: 13),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  if (_searchQuery.isNotEmpty)
                    GestureDetector(
                      onTap: () => setState(() {
                        _searchCtrl.clear();
                        _searchQuery = '';
                      }),
                      child: const Icon(Icons.clear_rounded,
                          color: Colors.grey, size: 18),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CartScreen()),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.shopping_cart_rounded,
                      color: Colors.white, size: 22),
                ),
                if (cartItemCount > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      constraints:
                          const BoxConstraints(minWidth: 18, minHeight: 18),
                      decoration: const BoxDecoration(
                          color: Color(0xFFEF4444), shape: BoxShape.circle),
                      child: Text(
                        '$cartItemCount',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Banner khuyến mãi cuộn ngang ────────────────────────────
  Widget _buildBanners() {
    return Column(
      children: [
        SizedBox(
          // Tăng chiều cao (110 -> 132) để đủ chỗ cho 2 dòng tiêu đề +
          // 1 dòng mô tả trong mọi trường hợp font-scale của máy người dùng.
          height: 132,
          child: PageView.builder(
            controller: _bannerCtrl,
            onPageChanged: (i) => setState(() => _currentBanner = i),
            itemCount: _shopBanners.length,
            itemBuilder: (_, i) {
              final b = _shopBanners[i];
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: b['colors'] as List<Color>,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: (b['colors'] as List<Color>)[0].withOpacity(0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            b['title'] as String,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            // Khóa cứng height (line-height) thay vì để hệ
                            // điều hành/độ phóng chữ tự quyết định, đây là
                            // nguyên nhân chính gây tràn 1px trên một số máy.
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                height: 1.25,
                                fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            b['sub'] as String,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11.5,
                                height: 1.2),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.local_offer_rounded,
                        color: Colors.white54, size: 38),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            _shopBanners.length,
            (i) => AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == _currentBanner ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == _currentBanner ? primaryColor : Colors.grey[300],
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Danh mục sản phẩm cuộn ngang ────────────────────────────
  Widget _buildCategories() {
    return SizedBox(
      height: 90,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _categories.length,
        itemBuilder: (_, i) {
          final c = _categories[i];
          final isSelected = c.name == _selectedCategory;
          return GestureDetector(
            onTap: () => setState(() => _selectedCategory = c.name),
            child: Container(
              width: 76,
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(
                color: isSelected ? c.color.withOpacity(0.12) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? c.color : Colors.transparent,
                  width: 1.5,
                ),
                boxShadow: isSelected
                    ? []
                    : [
                        BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 8,
                            offset: const Offset(0, 3)),
                      ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(c.icon, color: c.color, size: 24),
                  const SizedBox(height: 6),
                  Text(
                    c.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected ? c.color : const Color(0xFF1A1A2E),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Lưới sản phẩm (GridView 2 cột) ──────────────────────────
  Widget _buildProductGrid() {
    final products = _filteredProducts;
    if (products.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 60),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.search_off_rounded, color: Colors.grey[350], size: 48),
                const SizedBox(height: 10),
                Text('Không tìm thấy sản phẩm phù hợp',
                    style: TextStyle(color: Colors.grey[500], fontSize: 13)),
              ],
            ),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        // Dùng mainAxisExtent (chiều cao cố định theo pixel) thay vì
        // childAspectRatio: tỉ lệ theo bề rộng màn hình rất dễ làm nội
        // dung card (ảnh + tên + giá + sao + nút) bị tràn (overflow) trên
        // các máy màn hình hẹp. Chiều cao cố định 288px đã được tính đủ
        // cho card có giảm giá (dòng dài nhất: tên 2 dòng + giá + giá
        // gốch gạch ngang + sao + nút).
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: 288,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) => _buildProductCard(products[i]),
          childCount: products.length,
        ),
      ),
    );
  }

  /// Hiển thị ảnh sản phẩm.
  /// Ưu tiên: imageAsset (ảnh đóng gói trong app) > imageUrl (ảnh mạng)
  /// > icon minh họa (mặc định, luôn hoạt động kể cả khi chưa có ảnh thật).
  Widget _buildProductImage(Product p, {required double height}) {
    Widget fallbackIcon() => Container(
          width: double.infinity,
          height: height,
          color: p.color.withOpacity(0.10),
          child: Icon(p.icon, color: p.color, size: 48),
        );

    if (p.imageAsset != null && p.imageAsset!.isNotEmpty) {
      return Image.asset(
        p.imageAsset!,
        width: double.infinity,
        height: height,
        fit: BoxFit.cover,
        // Nếu quên khai báo trong pubspec.yaml hoặc sai đường dẫn ->
        // tự động hiện icon minh họa thay vì làm crash cả app.
        errorBuilder: (_, __, ___) => fallbackIcon(),
      );
    }

    if (p.imageUrl != null && p.imageUrl!.isNotEmpty) {
      return Image.network(
        p.imageUrl!,
        width: double.infinity,
        height: height,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            width: double.infinity,
            height: height,
            color: p.color.withOpacity(0.06),
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        },
        errorBuilder: (_, __, ___) => fallbackIcon(),
      );
    }

    return fallbackIcon();
  }

  // ĐÃ SỬA (Lỗi 1 - Bottom Overflowed): nguyên nhân thật sự không phải
  // do thiếu chỗ trong điều kiện thông thường (mainAxisExtent 288px đã
  // đủ), mà là khi thiết bị bật cỡ chữ lớn / chế độ hỗ trợ tiếp cận
  // (Accessibility text scale), toàn bộ Text bên trong phóng to theo hệ
  // số đó trong khi chiều cao ô lưới (GridView) vẫn cố định -> tràn 1
  // vài pixel. Cách sửa triệt để gồm 3 lớp phòng thủ:
  //   1) Giới hạn textScale tối đa (clamp) chỉ áp dụng cho card sản
  //      phẩm, để chữ không phóng to vô hạn theo cài đặt máy.
  //   2) Bọc phần nội dung (tên/giá/sao/nút) trong Expanded +
  //      SingleChildScrollView để nếu vẫn còn dư 1-2px, nó sẽ được
  //      "hấp thụ" êm thay vì ném ra cảnh báo sọc vàng đen.
  //   3) Dùng TextOverflow.ellipsis + maxLines cho mọi dòng chữ dài.
  Widget _buildProductCard(Product p) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: MediaQuery.of(context).textScaler.clamp(
              maxScaleFactor: 1.15,
            ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 10,
                offset: const Offset(0, 4)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hình ảnh sản phẩm (dùng icon minh họa thay ảnh thật)
            Stack(
              children: [
                _buildProductImage(p, height: 100),
                if (p.hasDiscount)
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: const BoxDecoration(
                        color: Color(0xFFEF4444),
                        borderRadius: BorderRadius.only(
                          bottomRight: Radius.circular(10),
                        ),
                      ),
                      child: Text(
                        '-${p.discountPercent}%',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1A1A2E),
                          height: 1.3),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            _formatPrice(p.price),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFEF4444)),
                          ),
                        ),
                      ],
                    ),
                    if (p.hasDiscount)
                      Text(
                        _formatPrice(p.oldPrice!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey[400],
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded,
                            color: Color(0xFFFFC107), size: 14),
                        const SizedBox(width: 2),
                        Text(p.rating.toStringAsFixed(1),
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Đã bán ${p.soldCount}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 10, color: Colors.grey[500]),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _addToCart(p),
                        icon: const Icon(Icons.add_shopping_cart_rounded,
                            size: 15),
                        label: const FitText('Thêm vào giỏ',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Thanh giỏ hàng cố định phía dưới ─────────────────────────
  Widget _buildCartBar(CartProvider cart) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, -4)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: primaryColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.shopping_cart_rounded,
                      color: primaryColor, size: 22),
                ),
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    constraints:
                        const BoxConstraints(minWidth: 18, minHeight: 18),
                    decoration: const BoxDecoration(
                        color: Color(0xFFEF4444), shape: BoxShape.circle),
                    child: Text(
                      '${cart.itemCount}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                // min: trong bottomNavigationBar, Column mặc định giãn hết chiều cao màn hình.
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tổng cộng',
                      style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                  Text(
                    _formatPrice(cart.total),
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFEF4444)),
                  ),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: () {
                // ĐÃ SỬA (Lỗi 2): trước đây chỉ hiện Toast "đang phát
                // triển" -> giờ điều hướng sang màn hình Giỏ hàng/Thanh
                // toán hoàn chỉnh (CartScreen) để khách xem lại danh sách
                // sản phẩm, nhập địa chỉ, chọn phương thức thanh toán và
                // đặt hàng thật sự.
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CartScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: const Text('Xem giỏ hàng',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }
}
