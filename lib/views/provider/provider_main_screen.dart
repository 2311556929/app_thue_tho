import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'kyc/kyc_status_banner.dart';
import 'map_home/technician_home_map_screen.dart';

// ✅ IMPORT FILE PROFILE CHUẨN
import 'provider_profile_screen_complete.dart';   // Hoặc 'provider_profile_screen.dart' tuỳ tên file bạn đặt

// Dùng chung màn hình NotificationScreen với khách hàng — cả hai đều đọc
// đúng collection notifications/{uid}/items nên không cần viết lại UI.
import '../customer/notification_screen.dart';
import '../../services/notification_service.dart';

class ProviderMainScreen extends StatefulWidget {
  const ProviderMainScreen({super.key});

  @override
  State<ProviderMainScreen> createState() => _ProviderMainScreenState();
}

class _ProviderMainScreenState extends State<ProviderMainScreen> {
  int _currentIndex = 0;

  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    // Mở đơn từ thông báo đã bấm lúc app còn tắt (sau khi màn chính đã hiện).
    WidgetsBinding.instance.addPostFrameCallback((_) => NotificationService.handlePendingTap());
    _screens = [
      // Tab nhận đơn dạng bản đồ (thay danh sách NewJobsScreen cũ): đơn chờ quanh đây
      // trên bản đồ + tab "ĐANG LÀM" cho đơn đã nhận.
      const TechnicianHomeMapScreen(banner: KycStatusBanner()),
      // Thông báo: "khách khiếu nại bảo hành", "đơn bị huỷ", "khiếu nại đã được admin xử lý"...
      const NotificationScreen(),
      const ProviderProfileScreen(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack( // IndexedStack giúp giữ trạng thái màn hình khi chuyển tab
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        selectedItemColor: const Color(0xFF00AEEF),
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.map_outlined), label: 'Nhận đơn'),
          BottomNavigationBarItem(
            icon: const _ProviderNotifIcon(),
            label: 'Thông báo',
          ),
          const BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Tài khoản'),
        ],
      ),
    );
  }
}

// ── Icon tab "Thông báo" có huy hiệu (badge) đếm số chưa đọc ──────────────
class _ProviderNotifIcon extends StatelessWidget {
  const _ProviderNotifIcon();

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const Icon(Icons.notifications_active);

    final unreadStream = FirebaseFirestore.instance
        .collection('notifications')
        .doc(uid)
        .collection('items')
        .where('isRead', isEqualTo: false)
        .snapshots();

    return StreamBuilder<QuerySnapshot>(
      stream: unreadStream,
      builder: (context, snapshot) {
        final count = snapshot.data?.docs.length ?? 0;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(Icons.notifications_active),
            if (count > 0)
              Positioned(
                right: -6,
                top: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  constraints: const BoxConstraints(minWidth: 16),
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                  child: Text(
                    count > 9 ? '9+' : '$count',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
