import 'dart:io';
import '../../models/job_status.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../utils/image_upload_helper.dart';

class ProviderProfileService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Lấy thông tin profile thợ
  Future<Map<String, dynamic>?> getProviderProfile() async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) return null;

      DocumentSnapshot doc = await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .get();

      if (doc.exists) {
        return doc.data() as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      print('Lỗi lấy profile: $e');
      return null;
    }
  }

  // Stream profile thợ realtime
  Stream<DocumentSnapshot> streamProviderProfile() {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      return Stream.empty();
    }

    return _firestore
        .collection('users')
        .doc(currentUser.uid)
        .snapshots();
  }

  // Cập nhật profile thợ
  // [6B] Số điện thoại / tài khoản ngân hàng / CCCD không còn ghi vào users (ai đăng nhập cũng đọc được):
  // số điện thoại → ContactService (user_private), CCCD → hồ sơ KYC (KycService), ngân hàng → user_private.
  Future<bool> updateProfile({
    String? name,
    String? avatar,
    List<String>? serviceTypes,
    String? bio,
    String? address,
  }) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) return false;

      Map<String, dynamic> updateData = {};

      if (name != null) updateData['name'] = name;
      if (avatar != null) updateData['avatar'] = avatar;
      if (serviceTypes != null) updateData['serviceTypes'] = serviceTypes;
      if (bio != null) updateData['bio'] = bio;
      if (address != null) updateData['address'] = address;

      if (updateData.isNotEmpty) {
        updateData['updatedAt'] = FieldValue.serverTimestamp();

        await _firestore
            .collection('users')
            .doc(currentUser.uid)
            .update(updateData);
      }

      return true;
    } catch (e) {
      print('Lỗi cập nhật profile: $e');
      return false;
    }
  }

  // Cập nhật trạng thái online/offline
  Future<bool> updateOnlineStatus(bool isOnline) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) return false;

      await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .update({
        'isOnline': isOnline,
        'lastOnline': FieldValue.serverTimestamp(),
      });

      return true;
    } catch (e) {
      print('Lỗi cập nhật online status: $e');
      return false;
    }
  }

  // Cập nhật vị trí
  Future<bool> updateLocation(double latitude, double longitude) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) return false;

      await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .update({
        'latitude': latitude,
        'longitude': longitude,
        'locationUpdatedAt': FieldValue.serverTimestamp(),
      });

      return true;
    } catch (e) {
      print('Lỗi cập nhật location: $e');
      return false;
    }
  }

  // Lấy thống kê thợ
  Future<Map<String, dynamic>> getProviderStats() async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) {
        return {
          'totalJobs': 0,
          'completedJobs': 0,
          'totalEarnings': 0.0,
          'rating': 0.0,
          'acceptanceRate': 0.0,
        };
      }

      // Đếm tổng số đơn
      QuerySnapshot totalJobsQuery = await _firestore
          .collection('jobs')
          .where('technicianId', isEqualTo: currentUser.uid)
          .get();

      // Đếm đơn hoàn thành
      QuerySnapshot completedJobsQuery = await _firestore
          .collection('jobs')
          .where('technicianId', isEqualTo: currentUser.uid)
          .where('status', whereIn: JobStatus.closedValues)
          .get();

      // Tính tổng thu nhập
      // ĐÃ SỬA: ưu tiên 'technicianEarning' (đã trừ hoa hồng hệ thống,
      // do backend ghi khi đơn hoàn thành) thay vì 'estimatedPrice' (giá
      // GỐC, chưa trừ gì) — xem giải thích chi tiết ở wallet_screen.dart.
      double totalEarnings = 0.0;
      for (var doc in completedJobsQuery.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final netEarning = data['technicianEarning'];
        totalEarnings += netEarning != null
            ? (netEarning as num).toDouble()
            : (data['estimatedPrice'] ?? 0).toDouble();
      }

      // Lấy rating từ profile
      DocumentSnapshot profileDoc = await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .get();

      final profileData = profileDoc.data() as Map<String, dynamic>;
      double rating = (profileData['rating'] ?? 0).toDouble();
      int totalOffered = (profileData['totalOffered'] ?? 0);

      double acceptanceRate = totalOffered > 0
          ? (totalJobsQuery.docs.length / totalOffered * 100)
          : 0.0;

      return {
        'totalJobs': totalJobsQuery.docs.length,
        'completedJobs': completedJobsQuery.docs.length,
        'totalEarnings': totalEarnings,
        'rating': rating,
        'acceptanceRate': acceptanceRate,
      };
    } catch (e) {
      print('Lỗi lấy stats: $e');
      return {
        'totalJobs': 0,
        'completedJobs': 0,
        'totalEarnings': 0.0,
        'rating': 0.0,
        'acceptanceRate': 0.0,
      };
    }
  }

  // Lấy lịch sử đơn hàng
  Stream<QuerySnapshot> streamJobHistory() {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      return Stream.empty();
    }

    return _firestore
        .collection('jobs')
        .where('technicianId', isEqualTo: currentUser.uid)
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots();
  }

  // Thêm service type
  Future<bool> addServiceType(String serviceType) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) return false;

      await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .update({
        'serviceTypes': FieldValue.arrayUnion([serviceType]),
      });

      return true;
    } catch (e) {
      print('Lỗi thêm service type: $e');
      return false;
    }
  }

  // Xóa service type
  Future<bool> removeServiceType(String serviceType) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) return false;

      await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .update({
        'serviceTypes': FieldValue.arrayRemove([serviceType]),
      });

      return true;
    } catch (e) {
      print('Lỗi xóa service type: $e');
      return false;
    }
  }

  // Upload avatar
  // ĐÃ SỬA: trước đây hàm này chỉ là STUB, luôn trả về 1 link
  // pravatar.cc GIẢ bất kể ảnh người dùng chọn là gì — nghĩa là tính
  // năng đổi ảnh đại diện của thợ chưa từng hoạt động thật. Giờ upload
  // đúng file ảnh lên Firebase Storage (thư mục avatars/{uid}/...) và
  // trả về download URL thật, đồng thời tự cập nhật field 'avatar' của
  // user luôn cho gọn (nơi gọi không cần tự update lại).
  Future<String?> uploadAvatar(String localPath) async {
    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) return null;

      final result = await ImageUploadHelper.upload(
        file: File(localPath),
        folder: 'avatars',
        subId: currentUser.uid,
      );

      await _firestore.collection('users').doc(currentUser.uid).set(
        {'avatar': result.url, 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );

      return result.url;
    } catch (e) {
      print('Lỗi upload avatar: $e');
      return null;
    }
  }

  // Lấy reviews/ratings
  Stream<QuerySnapshot> streamReviews() {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      return Stream.empty();
    }

    return _firestore
        .collection('reviews')
        .where('providerId', isEqualTo: currentUser.uid)
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots();
  }

  // Điểm đánh giá (rating) do SERVER tính lại từ đánh giá thật của khách sau mỗi đơn
  // (backend technicianStats). App không tự ghi rating/completedJobs/totalEarnings — Rules đã khóa.
}