// lib/services/subscription_service.dart
// ============================================================
// TRỤ CỘT 3.1 — Gọi API /api/subscriptions/* (Subscription B2C)
// ============================================================
import 'package:firebase_auth/firebase_auth.dart';

import 'api_service.dart';

class SubscriptionService {
  final ApiService _api = ApiService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<Map<String, String>> _authHeaders() async {
    final idToken = await _auth.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  /// Danh sách gói thuê bao đang mở bán.
  Future<List<Map<String, dynamic>>> getPlans() async {
    final result = await _api.getRawWithHeaders('subscriptions/plans', headers: await _authHeaders());
    return List<Map<String, dynamic>>.from(result);
  }

  /// Gói đang active của khách hàng hiện tại (null nếu chưa đăng ký/đã hết hạn).
  Future<Map<String, dynamic>?> getMySubscription() async {
    final result = await _api.getWithHeaders('subscriptions/mine', headers: await _authHeaders());
    if (result.isEmpty) return null;
    return result;
  }

  /// Mua gói mới hoặc gia hạn gói hiện tại (trừ tiền qua ví nội bộ).
  Future<Map<String, dynamic>> purchase(String planId) async {
    try {
      final result = await _api.postWithHeaders('subscriptions/purchase', {'planId': planId}, headers: await _authHeaders());
      return {'success': true, 'renewed': result['renewed'] == true};
    } on ApiException catch (e) {
      return {'success': false, 'insufficientBalance': e.statusCode == 402, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Hủy gói đang active (không hoàn tiền — hệ thống demo không có cổng hoàn tiền thật).
  Future<Map<String, dynamic>> cancel() async {
    try {
      await _api.postWithHeaders('subscriptions/cancel', {}, headers: await _authHeaders());
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }
}
