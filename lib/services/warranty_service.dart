// lib/services/warranty_service.dart
// ============================================================
// TRỤ CỘT 1.2 — Gọi API /api/warranty/* (Ticket Workflow bảo hành).
// Xem warrantyTicketService.js (backend) cho logic nghiệp vụ đầy đủ:
// khách báo lỗi -> tự động triage + phân bổ thợ backup -> SLA 24h.
// ============================================================
import 'package:firebase_auth/firebase_auth.dart';

import 'api_service.dart';

class WarrantyService {
  final ApiService _api = ApiService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<Map<String, String>> _authHeaders() async {
    final idToken = await _auth.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  /// Khách hàng báo lỗi bảo hành cho 1 đơn đã hoàn thành còn trong hạn.
  Future<Map<String, dynamic>> createTicket({required String jobId, required String description}) async {
    try {
      final result = await _api.postWithHeaders(
        'warranty/tickets',
        {'jobId': jobId, 'description': description},
        headers: await _authHeaders(),
      );
      return {'success': true, 'ticket': result['ticket']};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Danh sách ticket bảo hành của chính khách hàng.
  Future<List<Map<String, dynamic>>> getMyTickets() async {
    final result = await _api.getRawWithHeaders('warranty/tickets/mine', headers: await _authHeaders());
    return List<Map<String, dynamic>>.from(result);
  }

  /// Thợ: danh sách ticket đang mời mình xử lý (chưa ai nhận).
  Future<List<Map<String, dynamic>>> getAvailableTickets() async {
    final result = await _api.getRawWithHeaders('warranty/tickets/available', headers: await _authHeaders());
    return List<Map<String, dynamic>>.from(result);
  }

  /// Thợ: danh sách ticket mình đang/đã xử lý.
  Future<List<Map<String, dynamic>>> getAssignedTickets() async {
    final result = await _api.getRawWithHeaders('warranty/tickets/assigned', headers: await _authHeaders());
    return List<Map<String, dynamic>>.from(result);
  }

  /// Thợ bấm "Nhận xử lý" — ai bấm trước được (chống nhận trùng ở backend).
  Future<Map<String, dynamic>> acceptTicket(String ticketId) async {
    try {
      await _api.postWithHeaders('warranty/tickets/$ticketId/accept', {}, headers: await _authHeaders());
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Thợ báo đã xử lý xong ticket.
  Future<Map<String, dynamic>> resolveTicket(String ticketId, {String? note}) async {
    try {
      await _api.postWithHeaders('warranty/tickets/$ticketId/resolve', {'note': note ?? ''}, headers: await _authHeaders());
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }
}
