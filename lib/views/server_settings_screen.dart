// lib/views/server_settings_screen.dart
//
// MÀN HÌNH MỚI — Cài đặt địa chỉ máy chủ backend (Node.js/Express).
//
// LÝ DO CẦN MÀN HÌNH NÀY: trước đây địa chỉ backend bị hard-code là
// 'http://localhost:5000/api' trong api_service.dart. Trên Android
// Emulator, 'localhost' trỏ vào CHÍNH thiết bị ảo (không phải máy tính
// đang chạy backend), còn trên điện thoại thật thì 'localhost' càng vô
// nghĩa — dẫn đến MỌI API bị lỗi kết nối: nạp tiền ví, nhận đơn, xác
// thực blockchain... đều báo "Có lỗi xảy ra, vui lòng thử lại".
//
// Màn hình này cho phép người dùng (hoặc người demo/thầy cô chấm bài)
// tự nhập địa chỉ backend đang chạy thực tế — ví dụ:
//   - Android Emulator (mặc định, không cần đổi): http://10.0.2.2:5000/api
//   - Điện thoại thật cùng mạng Wi-Fi với máy tính: http://192.168.x.x:5000/api
//   - Chạy qua ngrok (khi demo/chấm thi ở xa): https://xxxx.ngrok-free.app/api
import 'package:flutter/material.dart';
import '../services/api_service.dart';

class ServerSettingsScreen extends StatefulWidget {
  const ServerSettingsScreen({super.key});

  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  static const primaryColor = Color(0xFF00AEEF);
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ApiService.baseUrl);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = _controller.text.trim();
    await ApiService.setBaseUrlOverride(value.isEmpty ? null : value);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✓ Đã lưu địa chỉ máy chủ: ${ApiService.baseUrl}'),
        backgroundColor: Colors.green,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _reset(String url) async {
    setState(() => _controller.text = url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FA),
      appBar: AppBar(
        title: const Text('Cài đặt máy chủ'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFE0F5FF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Nếu các tính năng như nạp tiền, nhận đơn, xác thực blockchain... '
              'báo "Có lỗi xảy ra, vui lòng thử lại", nhiều khả năng địa chỉ '
              'máy chủ backend bên dưới chưa đúng với máy đang chạy server '
              'Node.js. Hãy nhập lại địa chỉ chính xác rồi lưu lại.',
              style: TextStyle(fontSize: 13, height: 1.5, color: Color(0xFF075985)),
            ),
          ),
          const SizedBox(height: 20),
          const Text('Địa chỉ backend (baseUrl)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            decoration: InputDecoration(
              hintText: 'http://10.0.2.2:5000/api',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                label: const Text('Android Emulator'),
                onPressed: () => _reset('http://10.0.2.2:5000/api'),
              ),
              ActionChip(
                label: const Text('localhost (Desktop/iOS Sim)'),
                onPressed: () => _reset('http://localhost:5000/api'),
              ),
            ],
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Lưu', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
