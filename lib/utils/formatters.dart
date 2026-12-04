// lib/utils/formatters.dart
//
// FILE MỚI — gom logic format tiền vào 1 chỗ để sửa 2 lỗi từng lặp lại
// rải rác ở nhiều màn hình:
//   1) In thẳng số double ra màn hình (vd: jobData['estimatedPrice'])
//      khiến hiển thị dư đuôi ".0" -> "100000.0đ" thay vì "100000đ".
//   2) Khi giá ước tính = 0 (vì AI chưa chẩn đoán được / khách chưa chọn
//      gợi ý giá), app hiện "0đ" trông như "miễn phí", gây hiểu nhầm cho
//      cả khách lẫn thợ. Nay hiện "Thương lượng" cho rõ ràng hơn.
//
// Nhận `dynamic` (không bắt buộc num) vì dữ liệu đọc thẳng từ Firestore
// (Map<String, dynamic>) có thể là int, double hoặc null tuỳ đơn hàng;
// ép kiểu "as num" cứng ở nơi gọi rất dễ ném lỗi runtime nếu lệch kiểu.
num _toNum(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value;
  return num.tryParse(value.toString()) ?? 0;
}

/// Định dạng số tiền thành chuỗi hiển thị có "đ".
/// price null/0/âm  ->  "Thương lượng"
/// price > 0        ->  "123456đ" (không còn đuôi .0)
String formatPriceOrNegotiable(dynamic price) {
  final n = _toNum(price);
  if (n <= 0) return 'Thương lượng';
  return '${n.toStringAsFixed(0)}đ';
}

/// Định dạng số tiền luôn ra số (kể cả 0đ), chỉ để sửa lỗi đuôi ".0".
/// Dùng cho những chỗ 0đ là giá trị hợp lệ, có ý nghĩa thật (vd: số dư ví).
String formatVnd(dynamic price) {
  return '${_toNum(price).toStringAsFixed(0)}đ';
}
