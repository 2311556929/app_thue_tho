// lib/views/provider/kyc/kyc_status_banner.dart
// ============================================================
// Dải nhắc ở đầu màn "Đơn mới" khi thợ CHƯA được duyệt nhận đơn: hiện trạng thái hồ sơ KYC
// (chưa nộp / chờ duyệt / bị từ chối + lý do) và nút mở màn nộp hồ sơ. Thợ đã duyệt → không hiện gì.
// Đọc thẳng users/{uid} (kycStatus, kycRejectReason, isApproved do server ghi; chủ tài khoản đọc được).
// ============================================================
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'kyc_screen.dart';

class KycStatusBanner extends StatelessWidget {
  const KycStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
      builder: (context, snap) {
        final data = snap.data?.data();
        if (data == null || data['isApproved'] == true) return const SizedBox.shrink();
        final status = (data['kycStatus'] ?? 'NONE').toString();
        late final Color color;
        late final String text;
        late final String action;
        switch (status) {
          case 'PENDING':
            color = Colors.orange;
            text = 'Hồ sơ xác minh đang chờ duyệt. Bạn sẽ nhận đơn được ngay khi hồ sơ được duyệt.';
            action = 'Xem';
            break;
          case 'REJECTED':
            color = Colors.red;
            text = 'Hồ sơ chưa được duyệt: ${data['kycRejectReason'] ?? 'xem chi tiết'}.';
            action = 'Nộp lại';
            break;
          case 'APPROVED':
            color = Colors.orange;
            text = 'Hồ sơ đã được xác minh nhưng tài khoản đang tạm ngừng nhận đơn. Liên hệ CSKH để biết thêm.';
            action = 'Xem';
            break;
          default:
            color = const Color(0xFF00AEEF);
            text = 'Bạn cần xác minh danh tính (ảnh CCCD + chân dung) trước khi nhận đơn.';
            action = 'Xác minh';
        }
        return Material(
          color: color.withOpacity(0.1),
          child: InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const KycScreen())),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Icon(Icons.verified_user_outlined, color: color),
                const SizedBox(width: 10),
                Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.35))),
                const SizedBox(width: 8),
                Text(action, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
              ]),
            ),
          ),
        );
      },
    );
  }
}
