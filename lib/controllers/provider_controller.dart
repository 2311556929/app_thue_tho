// lib/controllers/provider_controller.dart
import 'package:appthuetho/models/job_model.dart';
import 'package:appthuetho/services/job_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class ProviderController with ChangeNotifier {
  final JobService _jobService = JobService();
  List<Job> pendingJobs = [];
  bool isLoading = false;

  /// Lấy UID thợ hiện tại (đã đăng nhập)
  String get _currentTechId =>
      FirebaseAuth.instance.currentUser?.uid ?? '';

  Future<void> loadPendingJobs() async {
    isLoading = true;
    notifyListeners();

    pendingJobs = await _jobService.getPendingJobs();

    isLoading = false;
    notifyListeners();
  }

  /// Thông báo lỗi gần nhất từ lần acceptJob() thất bại (VD: "đơn đã
  /// bị thợ khác nhận"), để UI hiển thị đúng nội dung cho người dùng.
  String? lastAcceptError;

  /// Nhận đơn – dùng UID thật thay vì hardcode 'tech_001'.
  /// LƯU Ý: _jobService.acceptJob() giờ trả về Map (không còn là bool đơn
  /// thuần) vì backend cần phân biệt rõ 3 trường hợp: thành công, đơn đã
  /// bị thợ khác nhận trước (HTTP 409), hoặc lỗi hệ thống khác.
  Future<bool> acceptJob(String jobId) async {
    final techId = _currentTechId;
    if (techId.isEmpty) {
      debugPrint('❌ acceptJob: Chưa đăng nhập');
      lastAcceptError = 'Vui lòng đăng nhập lại';
      return false;
    }
    final result = await _jobService.acceptJob(jobId, techId);
    final success = result['success'] == true;
    lastAcceptError = success ? null : (result['message'] as String? ?? 'Có lỗi xảy ra');
    if (success) await loadPendingJobs();
    return success;
  }

  /// Từ chối đơn (thêm uid vào rejectedBy)
  Future<void> rejectJob(String jobId) async {
    final techId = _currentTechId;
    if (techId.isEmpty) return;
    await _jobService.rejectJob(jobId, techId);
    await loadPendingJobs();
  }
}
