import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'api_service.dart';

// Chat khách ↔ thợ: TẠO PHÒNG và GỬI TIN đi qua backend (POST /api/chat/*) để server lọc số điện
// thoại / Zalo / link / số tài khoản (Lớp 4 chống gian lận) và gửi thông báo cho người nhận.
// Đọc tin realtime và đánh dấu đã đọc vẫn dùng Firestore (Rules cho phép thành viên phòng).
class ChatService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final ApiService _api = ApiService();

  Future<Map<String, String>> _authHeaders() async {
    final idToken = await _auth.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  /// Tạo hoặc lấy phòng chat giữa khách và thợ (id = 2 uid sắp xếp, giữ nguyên lịch sử cũ).
  Future<String> createOrGetChatRoom(String customerId, String providerId) async {
    final me = _auth.currentUser?.uid;
    final otherUserId = me == customerId ? providerId : customerId;
    final res = await _api.postWithHeaders('chat/rooms', {'otherUserId': otherUserId}, headers: await _authHeaders());
    return res['roomId'] as String;
  }

  /// Gửi tin nhắn. Server có thể CHE thông tin liên hệ trong [message]; kết quả trả về gồm
  /// `message` (bản đã che), `filtered`, `flags` và `notice` (câu nhắc hiển thị cho người gửi, có thể null).
  Future<Map<String, dynamic>> sendMessage({
    required String chatRoomId,
    required String message,
    String? imageUrl,
  }) async {
    return _api.postWithHeaders(
      'chat/rooms/$chatRoomId/messages',
      {
        if (message.trim().isNotEmpty) 'text': message.trim(),
        if (imageUrl != null) 'imageUrl': imageUrl,
      },
      headers: await _authHeaders(),
    );
  }

  // Stream messages realtime
  Stream<QuerySnapshot> getMessages(String chatRoomId) {
    return _firestore
        .collection('chatRooms')
        .doc(chatRoomId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots();
  }

  // Lấy danh sách chat rooms của user
  Stream<QuerySnapshot> getChatRooms(String userId) {
    return _firestore
        .collection('chatRooms')
        .where('participants', arrayContains: userId)
        .orderBy('lastMessageTime', descending: true)
        .snapshots();
  }

  // Đánh dấu tin nhắn đã đọc
  Future<void> markMessagesAsRead(String chatRoomId, String currentUserId) async {
    try {
      QuerySnapshot unreadMessages = await _firestore
          .collection('chatRooms')
          .doc(chatRoomId)
          .collection('messages')
          .where('receiverId', isEqualTo: currentUserId)
          .where('isRead', isEqualTo: false)
          .get();

      for (var doc in unreadMessages.docs) {
        await doc.reference.update({'isRead': true});
      }
    } catch (e) {
      print('Lỗi đánh dấu đã đọc: $e');
    }
  }

  // Đếm số tin nhắn chưa đọc
  Future<int> getUnreadCount(String chatRoomId, String currentUserId) async {
    try {
      QuerySnapshot unreadMessages = await _firestore
          .collection('chatRooms')
          .doc(chatRoomId)
          .collection('messages')
          .where('receiverId', isEqualTo: currentUserId)
          .where('isRead', isEqualTo: false)
          .get();

      return unreadMessages.docs.length;
    } catch (e) {
      print('Lỗi đếm tin nhắn: $e');
      return 0;
    }
  }

  // Lấy thông tin người chat
  Future<Map<String, dynamic>?> getUserInfo(String userId) async {
    try {
      DocumentSnapshot userDoc = await _firestore
          .collection('users')
          .doc(userId)
          .get();

      if (userDoc.exists) {
        return userDoc.data() as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      print('Lỗi lấy user info: $e');
      return null;
    }
  }
}
