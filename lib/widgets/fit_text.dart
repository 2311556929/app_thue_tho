// lib/widgets/fit_text.dart
import 'package:flutter/material.dart';

/// Chữ luôn nằm trên 1 dòng: nếu không đủ chỗ thì tự thu nhỏ cỡ chữ thay vì
/// rớt xuống dòng (gây mất thẩm mỹ) hay tràn viền (sọc vàng đen).
/// Dùng cho nhãn nút, chip, ô thống kê… trên màn hình hẹp.
class FitText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final Alignment alignment;

  const FitText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(
        text,
        style: style,
        textAlign: textAlign,
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}
