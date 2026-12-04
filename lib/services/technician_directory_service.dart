// lib/services/technician_directory_service.dart
// Danh bạ thợ cho khách hàng — đọc qua backend (GET /api/technicians/...):
//   - featured()  : Thợ nổi bật (chỉ thợ đã duyệt, xếp hạng Bayes theo rating + số đơn)
//   - mine()      : Thợ cũ / thợ thân thiết của khách (server tính từ lịch sử đơn)
//   - detail(id)  : Hồ sơ công khai + đánh giá gần đây + quan hệ với khách đang xem
// Không đọc thẳng collection users: server mới biết thợ nào đã duyệt và mới đọc được đánh giá
// (jobs của người khác bị Rules chặn).
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:appthuetho/models/technician_profile.dart';
import 'package:appthuetho/services/api_service.dart';

class MyTechniciansResult {
  final List<TechnicianProfile> technicians;
  final LoyaltyPolicy policy;
  const MyTechniciansResult(this.technicians, this.policy);
}

class TechnicianDirectoryService {
  final ApiService _api = ApiService();

  Future<Map<String, String>> _headers() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<List<TechnicianProfile>> featured({int limit = 20, String? serviceType}) async {
    final query = <String, String>{'limit': '$limit', if (serviceType != null) 'serviceType': serviceType};
    try {
      final res = await _api.getWithHeaders(
        'technicians/featured?${Uri(queryParameters: query).query}',
        headers: await _headers(),
      );
      return (res['technicians'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => TechnicianProfile.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on ApiException catch (e) {
      if (e.statusCode != 0 && e.statusCode < 500) rethrow; // lỗi nghiệp vụ thật: không che đi
      return _featuredFromFirestore(limit: limit, serviceType: serviceType);
    } catch (_) {
      // Không với tới backend (máy thật chưa cấu hình địa chỉ server…): vẫn hiện thợ đã duyệt.
      return _featuredFromFirestore(limit: limit, serviceType: serviceType);
    }
  }

  /// Dự phòng: đọc hồ sơ thợ ĐÃ DUYỆT từ Firestore (Rules cho người đã đăng nhập đọc users), chỉ lấy
  /// các trường công khai, xếp hạng giống server (trung bình Bayes + kinh nghiệm).
  Future<List<TechnicianProfile>> _featuredFromFirestore({required int limit, String? serviceType}) async {
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .where('role', whereIn: const ['provider', 'tho'])
        .limit(60)
        .get();
    final list = snap.docs.where((d) {
      final x = d.data();
      final status = (x['accountStatus'] ?? 'ACTIVE').toString().toUpperCase();
      if (x['isApproved'] != true || status != 'ACTIVE') return false;
      if (serviceType == null) return true;
      final services = (x['serviceTypes'] ?? x['services']) as List? ?? const [];
      return services.contains(serviceType);
    }).map((d) {
      final x = d.data();
      return TechnicianProfile.fromJson({
        'id': d.id,
        'name': x['name'],
        'avatar': x['avatar'],
        'bio': x['bio'],
        'serviceTypes': x['serviceTypes'] ?? x['services'],
        'rating': x['rating'],
        'ratingCount': x['ratingCount'],
        'completedJobs': x['completedJobs'],
        'isOnline': x['isOnline'],
      });
    }).toList();
    double score(TechnicianProfile t) {
      const prior = 4.2, weight = 5;
      final bayes = (t.rating * t.ratingCount + prior * weight) / (t.ratingCount + weight);
      final experience = (math.log(t.completedJobs.clamp(0, 1 << 30) + 1) / math.ln10 / 2.5).clamp(0.0, 1.0);
      return bayes / 5 * 0.7 + experience * 0.25 + (t.isOnline ? 0.05 : 0);
    }
    list.sort((a, b) => score(b).compareTo(score(a)));
    return list.take(limit).toList();
  }

  Future<MyTechniciansResult> mine() async {
    final res = await _api.getWithHeaders('technicians/mine', headers: await _headers());
    final list = (res['technicians'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => TechnicianProfile.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    return MyTechniciansResult(list, LoyaltyPolicy.fromJson(res['policy'] as Map<String, dynamic>?));
  }

  Future<({TechnicianProfile profile, LoyaltyPolicy policy})> detail(String technicianId) async {
    final res = await _api.getWithHeaders('technicians/${Uri.encodeComponent(technicianId)}', headers: await _headers());
    return (
      profile: TechnicianProfile.fromJson(res),
      policy: LoyaltyPolicy.fromJson(res['policy'] as Map<String, dynamic>?),
    );
  }

  Future<LoyaltyPolicy> policy() async {
    try {
      final res = await _api.getWithHeaders('technicians/loyalty-policy', headers: await _headers());
      return LoyaltyPolicy.fromJson(res['policy'] as Map<String, dynamic>?);
    } catch (_) {
      return const LoyaltyPolicy(); // backend không với tới: vẫn hiện chính sách mặc định
    }
  }
}
