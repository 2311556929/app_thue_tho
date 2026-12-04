// lib/services/tier_service.dart
// ============================================================
// TRỤ CỘT 3.2 — Gọi API /api/tier/mine (hạng hiện tại của thợ + tiến
// độ lên hạng tiếp theo). Xem tierService.js (backend) cho công thức
// xếp hạng đầy đủ.
// ============================================================
import 'package:firebase_auth/firebase_auth.dart';

import 'api_service.dart';

class TierService {
  final ApiService _api = ApiService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<Map<String, String>> _authHeaders() async {
    final idToken = await _auth.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  Future<Map<String, dynamic>> getMyTierInfo() async {
    return _api.getWithHeaders('tier/mine', headers: await _authHeaders());
  }
}
