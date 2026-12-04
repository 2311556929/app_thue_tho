// lib/providers/cart_provider.dart
import 'package:flutter/material.dart';
import '../models/product_model.dart';

/// Quản lý giỏ hàng của Cửa hàng vật tư & dụng cụ.
///
/// TRƯỚC ĐÂY: giỏ hàng (`_cart`) chỉ là 1 biến `Map` sống bên trong
/// State của `ShoppingScreen`. Vì vậy không có màn hình Giỏ hàng /
/// Thanh toán riêng nào có thể đọc được dữ liệu này — đây chính là lý
/// do khi người dùng "chuyển sang màn hình giỏ hàng" thì không có gì
/// để hiển thị (màn hình trắng), vì thực chất chưa hề có nơi lưu trữ
/// giỏ hàng dùng chung.
///
/// NAY: giỏ hàng được nâng lên thành `ChangeNotifierProvider` toàn cục
/// (đăng ký trong `main.dart`), để bất kỳ màn hình nào (ShoppingScreen,
/// CartScreen,...) cũng đọc/ghi được cùng 1 nguồn dữ liệu, và tự động
/// rebuild khi có thay đổi (thêm/xoá/sửa số lượng).
class CartProvider extends ChangeNotifier {
  // productId -> số lượng
  final Map<String, int> _items = {};

  // Cache danh sách sản phẩm mới nhất (đồng bộ từ Firestore) để tính
  // tổng tiền / hiển thị chi tiết item trong giỏ mà không cần query lại.
  List<Product> _catalog = [];

  Map<String, int> get items => Map.unmodifiable(_items);

  /// Cập nhật danh sách sản phẩm mới nhất (gọi mỗi khi ShoppingScreen
  /// nhận dữ liệu mới từ Firestore) để CartScreen luôn hiển thị đúng
  /// tên/giá/ảnh sản phẩm hiện tại, kể cả khi Admin vừa sửa giá.
  void updateCatalog(List<Product> products) {
    _catalog = products;
  }

  int get itemCount => _items.values.fold(0, (sum, qty) => sum + qty);

  bool get isEmpty => _items.isEmpty;

  /// Danh sách sản phẩm đang có trong giỏ kèm số lượng, bỏ qua an toàn
  /// những sản phẩm đã bị Admin xoá/ẩn khỏi hệ thống.
  List<MapEntry<Product, int>> get cartLines {
    final List<MapEntry<Product, int>> lines = [];
    _items.forEach((id, qty) {
      Product? product;
      for (final p in _catalog) {
        if (p.id == id) {
          product = p;
          break;
        }
      }
      if (product != null) {
        lines.add(MapEntry(product, qty));
      }
    });
    return lines;
  }

  double get total {
    double sum = 0;
    for (final line in cartLines) {
      sum += line.key.price * line.value;
    }
    return sum;
  }

  void add(Product product, {int qty = 1}) {
    _items[product.id] = (_items[product.id] ?? 0) + qty;
    notifyListeners();
  }

  void increment(String productId) {
    _items[productId] = (_items[productId] ?? 0) + 1;
    notifyListeners();
  }

  void decrement(String productId) {
    final current = _items[productId] ?? 0;
    if (current <= 1) {
      _items.remove(productId);
    } else {
      _items[productId] = current - 1;
    }
    notifyListeners();
  }

  void remove(String productId) {
    _items.remove(productId);
    notifyListeners();
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }
}
