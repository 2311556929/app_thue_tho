import 'package:flutter/material.dart';
import '../../services/chat_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'chat_detail_screen_realtime.dart';
import '../../utils/image_upload_helper.dart';

class TechnicianListScreen extends StatelessWidget {
  final String jobId; // ✅ Đã thêm biến jobId để nhận ID đơn hàng từ trang trước
  final List<dynamic> suggestedTechnicians;

  // ✅ Cập nhật constructor để bắt buộc truyền jobId vào
  const TechnicianListScreen({
    super.key,
    required this.jobId,
    required this.suggestedTechnicians
  });

  /// Backend (`POST jobs` → `candidates`) trả `distanceKm`, `rating`, `completedJobs`; bản cũ dùng `distance`,
  /// `serviceTypes`. Trường nào thiếu thì bỏ qua thay vì làm vỡ màn hình.
  static String _subtitle(Map tech) {
    final distance = (tech['distanceKm'] ?? tech['distance']) as num?;
    final rating = tech['rating'] as num?;
    final services = tech['serviceTypes'];
    return [
      if (distance != null) '${distance.toStringAsFixed(1)} km',
      if (rating != null && rating > 0) '⭐ ${rating.toStringAsFixed(1)}' else 'Thợ mới',
      if (services is List && services.isNotEmpty) services.join(', '),
    ].join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Thợ gợi ý gần bạn')),
      body: suggestedTechnicians.isEmpty
          ? const Center(child: Text('Không tìm thấy thợ phù hợp'))
          : ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: suggestedTechnicians.length,
        itemBuilder: (context, index) {
          final tech = suggestedTechnicians[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            elevation: 3,
            child: ListTile(
              leading: CircleAvatar(
                backgroundImage: smartImageProvider(tech['avatar'] ?? 'https://i.pravatar.cc/150'),
              ),
              title: Text('${tech['name'] ?? 'Thợ'}', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(_subtitle(tech)),
              trailing: ElevatedButton(
                onPressed: () async {
                  // ✅ TẠO HOẶC MỞ CHAT ROOM
                  final currentUserId = FirebaseAuth.instance.currentUser?.uid;
                  if (currentUserId == null) return;

                  final chatService = ChatService();
                  final chatRoomId = await chatService.createOrGetChatRoom(
                    currentUserId,
                    tech['id'],
                  );

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ChatDetailScreen(
                        chatRoomId: chatRoomId,
                        otherUserId: tech['id'],
                        otherUserName: tech['name'],
                        otherUserAvatar: tech['avatar'] ?? 'https://i.pravatar.cc/150',
                      ),
                    ),
                  );
                },
                child: const Text('Chat ngay'),
              ),
            ),
          );
        },
      ),
    );
  }
}