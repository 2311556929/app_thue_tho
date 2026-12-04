// ============================================================
// lib/services/job_service.dart
// ============================================================
// ĐÃ CẬP NHẬT: createJobAndGetSuggestions(), acceptJob(),
// markOnTheWay(), startJob(), completeJob(), cancelJob() giờ gọi
// qua BACKEND API (/api/jobs/...) thay vì client tự ý update
// thẳng Firestore.
//
// LÝ DO: trước đây acceptJob() update Firestore trực tiếp từ
// client, không có gì ngăn HAI thợ cùng bấm "Nhận đơn" trong
// cùng khoảnh khắc — dữ liệu ai ghi sau cùng thắng (last-write-
// wins), dẫn tới một đơn có thể bị "gán" cho cả hai thợ. Backend
// mới xử lý việc này bằng Firestore Transaction nguyên tử, đảm
// bảo chỉ MỘT thợ duy nhất nhận được đơn.
//
// Đọc dữ liệu: getCustomerJobs/getTechnicianJobs đọc thẳng Firestore
// (đơn của chính mình). Đơn đang mời thợ (getPendingJobs, watchPendingJobs)
// đọc qua backend vì rules không cho thợ đọc đơn của người khác.
// ============================================================
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:appthuetho/models/job_model.dart';
import 'package:appthuetho/models/job_status.dart';
import 'package:appthuetho/services/api_service.dart';

class JobService {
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

  // ── Tạo job mới + khởi động vòng khớp đơn (backend xử lý) ──
  // jobType: 'immediate' (đặt đơn thường) | 'scheduled' (đặt lịch hẹn,
  // có phụ phí +10% và bắt buộc cọc 10% — xem depositService.js)
  //
  // Luồng "Chẩn đoán 3 lớp" (tùy chọn — Bước 1/2 đã thu thập trước khi
  // gọi hàm này): khi truyền symptomCodes, backend sẽ chạy lại rule
  // engine, lưu chẩn đoán vào đơn, và giữ phí kiểm tra tận nơi cố định
  // trong ví khách (xem jobController.createJob).
  Future<Map<String, dynamic>> createJobAndGetSuggestions(
    Job job, {
    String jobType = 'immediate',
    String? deviceType,
    String? deviceBrand,
    List<String>? symptomCodes,
    List<String>? mediaUrls,
    String? assetId,
    String paymentMethod = 'CASH', // 'CASH' | 'WALLET' — WALLET: tiền được giữ trong escrow ngay khi tạo đơn
    String? preferredTechnicianId, // Đặt lại thợ cũ: server mời riêng thợ này trước (xem loyaltyService.js)
  }) async {
    try {
      final result = await _api.postWithHeaders(
        'jobs',
        {
          'serviceType': job.serviceType,
          'description': job.description,
          'imagePath': job.imagePath,
          'latitude': job.latitude,
          'longitude': job.longitude,
          'customerAddress': job.customerAddress,
          'scheduledTime': job.scheduledTime?.toIso8601String(),
          'jobType': jobType,
          if (deviceType != null) 'deviceType': deviceType,
          if (deviceBrand != null) 'deviceBrand': deviceBrand,
          if (symptomCodes != null && symptomCodes.isNotEmpty) 'symptomCodes': symptomCodes,
          if (mediaUrls != null && mediaUrls.isNotEmpty) 'mediaUrls': mediaUrls,
          if (assetId != null) 'assetId': assetId,
          'paymentMethod': paymentMethod,
          if (preferredTechnicianId != null) 'preferredTechnicianId': preferredTechnicianId,
        },
        headers: await _authHeaders(),
      );

      return {
        'success': true,
        'jobId': result['jobId'],
        'suggestedTechnicians': List<Map<String, dynamic>>.from(result['candidates'] ?? []),
        'jobType': result['jobType'] ?? jobType,
        'finalPrice': (result['finalPrice'] ?? 0).toDouble(),
        'depositAmount': (result['depositAmount'] ?? 0).toDouble(),
        'inspectionFee': (result['inspectionFee'] ?? 0).toDouble(),
        'paymentMethod': result['paymentMethod'] ?? paymentMethod,
        'preferredTechnicianId': result['preferredTechnicianId'],
      };
    } on ApiException catch (e) {
      // 402 = số dư ví không đủ để giữ cọc/phí kiểm tra/tiền thanh toán
      return {
        'success': false,
        'insufficientDeposit': e.statusCode == 402,
        'code': e.code,
        'requiredAmount': e.details['requiredAmount'],
        'message': e.message,
      };
    } catch (e) {
      print('Lỗi tạo job: $e');
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  // ── Thợ nhận đơn — NGUYÊN TỬ qua backend, chống double-accept ──
  // Trả về Map thay vì bool để UI phân biệt được lỗi "đã bị nhận" (409)
  // với lỗi hệ thống khác, và hiển thị thông báo phù hợp cho thợ.
  Future<Map<String, dynamic>> acceptJob(String jobId, String technicianId) async {
    try {
      final result = await _api.postWithHeaders(
        'jobs/$jobId/accept',
        {},
        headers: await _authHeaders(),
      );
      return {'success': true, 'message': result['message'] ?? 'Nhận đơn thành công'};
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        return {'success': false, 'alreadyTaken': true, 'message': e.message};
      }
      if (e.code == 'TECHNICIAN_NOT_APPROVED') {
        // [6B] Chưa có hồ sơ KYC được duyệt → màn hình mời nộp hồ sơ.
        return {'success': false, 'notApproved': true, 'code': e.code, 'message': e.message};
      }
      if (e.statusCode == 402) {
        // Thiếu tiền cọc (đơn đặt lịch) hoặc ký quỹ hoa hồng (đơn tiền mặt)
        return {
          'success': false,
          'insufficientDeposit': true,
          'code': e.code,
          'requiredAmount': e.details['requiredAmount'],
          'message': e.message,
        };
      }
      return {'success': false, 'message': e.message};
    } catch (e) {
      print('Lỗi nhận đơn: $e');
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  // ════════════════════════════════════════════════════════════
  // VÒNG ĐỜI ĐƠN (Phase 2A-2) — mọi chuyển trạng thái đi qua backend (máy trạng thái + escrow).
  // Trả ActionResult kèm `code` của backend để màn hình rẽ nhánh (vd GEOFENCE_TOO_FAR, OTP_INVALID).
  // ════════════════════════════════════════════════════════════
  Future<ActionResult> _action(Future<Map<String, dynamic>> Function(Map<String, String> headers) call) async {
    try {
      final data = await call(await _authHeaders());
      return ActionResult(ok: true, data: data, status: data['status'] != null ? JobStatus.normalize(data['status']) : null);
    } on ApiException catch (e) {
      return ActionResult(
        ok: false,
        message: e.message,
        code: e.code,
        statusCode: e.statusCode,
        data: e.details,
        blockedByFraud: e.code == 'fraud_review_required' || e.code == 'fraud_check_unavailable',
      );
    } catch (e) {
      return ActionResult(ok: false, message: 'Không thể kết nối máy chủ, vui lòng thử lại');
    }
  }

  /// Thợ xuất phát: ACCEPTED → EN_ROUTE
  Future<ActionResult> enRoute(String jobId) =>
      _action((h) => _api.postWithHeaders('jobs/$jobId/en-route', {}, headers: h));

  /// Thợ check-in tại nhà khách: backend CHẶN nếu cách địa chỉ > bán kính cho phép (mặc định 100 m),
  /// GPS kém chính xác (> 50 m) hoặc vị trí giả lập. Lỗi trả code + data['distanceM'].
  Future<ActionResult> checkIn(
    String jobId, {
    required double latitude,
    required double longitude,
    double? accuracy,
    bool isMocked = false,
  }) =>
      _action((h) => _api.postWithHeaders(
            'jobs/$jobId/check-in',
            {
              'latitude': latitude,
              'longitude': longitude,
              if (accuracy != null) 'accuracy': accuracy,
              'isMocked': isMocked,
            },
            headers: h,
          ));

  /// Đơn giá cố định: thợ bắt đầu sửa sau khi đã check-in (ARRIVED_INSPECTING → IN_PROGRESS).
  Future<ActionResult> startWork(String jobId) =>
      _action((h) => _api.postWithHeaders('jobs/$jobId/start', {}, headers: h));

  /// Thợ báo xong việc → sinh mã nghiệm thu cho khách. warrantyDays 0–365 (bảo hành tính từ lúc đơn đóng).
  Future<ActionResult> completeWork(String jobId, {int warrantyDays = 0}) =>
      _action((h) => _api.postWithHeaders('jobs/$jobId/complete', {'warrantyDays': warrantyDays}, headers: h));

  /// CHỈ khách của đơn: lấy mã nghiệm thu 6 số + chuỗi QR. data: { code, qrPayload, expiresAt, lockedUntil }
  Future<ActionResult> getCompletionCode(String jobId) =>
      _action((h) => _api.getWithHeaders('jobs/$jobId/completion-code', headers: h));

  /// Thợ nhập mã khách đọc → đóng đơn + giải ngân. data khi ok: { payout, commission, cashPortion }.
  /// Lỗi: OTP_INVALID (data['attemptsLeft']), OTP_LOCKED (data['lockedUntil']), fraud_review_required.
  Future<ActionResult> confirmOtp(String jobId, String code) =>
      _action((h) => _api.postWithHeaders('jobs/$jobId/confirm-otp', {'code': code}, headers: h));

  /// Khách hoặc thợ hủy đơn. Đang sửa/chờ nghiệm thu → CANCEL_REQUIRES_DISPUTE (phải mở tranh chấp).
  Future<ActionResult> cancelJobWithReason(String jobId, {String? reason}) =>
      _action((h) => _api.postWithHeaders('jobs/$jobId/cancel', {if (reason != null && reason.isNotEmpty) 'reason': reason}, headers: h));

  /// Mở tranh chấp: tiền đang giữ được đóng băng chờ Admin phân xử.
  Future<ActionResult> openDispute(String jobId, {required String reasonCode, String? description}) =>
      _action((h) => _api.postWithHeaders(
            'jobs/$jobId/dispute',
            {'reasonCode': reasonCode, if (description != null && description.isNotEmpty) 'description': description},
            headers: h,
          ));

  /// Tình trạng tiền của đơn (mỗi bên chỉ thấy khoản của mình). data: { status, paymentMethod, total, summary, escrows }
  Future<ActionResult> getJobMoney(String jobId) =>
      _action((h) => _api.getWithHeaders('jobs/$jobId/money', headers: h));

  // ── Tên cũ — giữ để các màn hình khác không phải sửa đồng loạt ──
  Future<bool> markOnTheWay(String jobId) async => (await enRoute(jobId)).ok;

  Future<bool> startJob(String jobId) async => (await startWork(jobId)).ok;

  /// ĐÃ ĐỔI NGHĨA (2A-2): "hoàn thành" giờ là thợ BÁO XONG → đơn chờ khách nghiệm thu bằng mã OTP.
  Future<bool> completeJob(String jobId) async => (await completeWork(jobId)).ok;

  Future<ActionResult> completeJobResult(String jobId, {int warrantyDays = 0}) =>
      completeWork(jobId, warrantyDays: warrantyDays);

  Future<bool> cancelJob(String jobId, String reason) async => (await cancelJobWithReason(jobId, reason: reason)).ok;

  // ════════════════════════════════════════════════════════════
  // LUỒNG "CHẨN ĐOÁN 3 LỚP" — Bước 4 & 5 (App Thợ)
  // ════════════════════════════════════════════════════════════

  /// Thợ xác nhận "Đã đến nơi" — giữ chữ ký cũ, gọi check-in có cổng GPS (xem checkIn).
  Future<Map<String, dynamic>> arriveJob(
    String jobId, {
    required double latitude,
    required double longitude,
    double? accuracy,
    bool isMocked = false,
  }) async {
    final r = await checkIn(jobId, latitude: latitude, longitude: longitude, accuracy: accuracy, isMocked: isMocked);
    return {'success': r.ok, 'message': r.message, 'code': r.code, 'distanceM': r.data['distanceM']};
  }

  /// Thợ gửi Checklist kiểm tra tiêu chuẩn (Bước 4).
  /// items: [{ code, label, value, photoUrl }]
  Future<Map<String, dynamic>> submitChecklist(
    String jobId, {
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    try {
      await _api.postWithHeaders(
        'jobs/$jobId/checklist',
        {'items': items, 'notes': notes ?? ''},
        headers: await _authHeaders(),
      );
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Thợ xuất Báo giá số (Bước 5) — giá lấy từ danh mục vật tư/công
  /// chuẩn (partCodes), không cho tự nhập giá tay ngoài niêm yết.
  Future<Map<String, dynamic>> submitEstimate(
    String jobId, {
    required List<String> partCodes,
    int warrantyMonths = 3,
  }) async {
    try {
      final result = await _api.postWithHeaders(
        'jobs/$jobId/estimate',
        {'partCodes': partCodes, 'warrantyMonths': warrantyMonths},
        headers: await _authHeaders(),
      );
      return {'success': true, 'estimate': result['estimate']};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Khách duyệt / từ chối báo giá (Bước 5, Kịch bản A/B).
  /// paymentMethod: 'WALLET' (giữ tiền trong escrow ngay) | 'CASH' (trả thợ sau, thợ ký quỹ hoa hồng).
  /// [acknowledgePriceWarning]: khách đã tích xác nhận cảnh báo đôn giá (báo giá ≥130% mức dự kiến).
  Future<Map<String, dynamic>> decideEstimate(String jobId,
      {required bool approve, String? paymentMethod, bool acknowledgePriceWarning = false}) async {
    try {
      await _api.postWithHeaders(
        'jobs/$jobId/estimate/decision',
        {
          'decision': approve ? 'approve' : 'reject',
          if (approve && paymentMethod != null) 'paymentMethod': paymentMethod,
          if (approve && acknowledgePriceWarning) 'acknowledgePriceWarning': true,
        },
        headers: await _authHeaders(),
      );
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message, 'code': e.code, 'requiredAmount': e.details['requiredAmount']};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  // ════════════════════════════════════════════════════════════
  // TRỤ CỘT 1.1 — SOP Framework (5 điểm chạm xác thực)
  // ════════════════════════════════════════════════════════════

  /// Nộp ẢNH CHỤP TẠI CHỖ cho 1 trong 4 điểm chạm SOP (Lớp 2): server kiểm thời điểm chụp,
  /// GPS lúc chụp (trong bán kính địa chỉ khách), ảnh trùng, rồi đóng watermark.
  /// Lỗi trả về `code`: CAPTURE_TOO_OLD, GEOFENCE_TOO_FAR, MOCK_LOCATION, GPS_ACCURACY_LOW,
  /// SOP_PHOTO_REUSED, IMAGE_BLANK, SOP_PHOTO_NOT_AT_SITE…
  Future<Map<String, dynamic>> submitSopPhoto(
    String jobId, {
    required String type,
    required String imageBase64,
    required int capturedAt,
    required double latitude,
    required double longitude,
    double? accuracy,
    bool isMocked = false,
  }) async {
    try {
      final res = await _api.postWithHeaders(
        'jobs/$jobId/sop/photo',
        {
          'type': type,
          'imageBase64': imageBase64,
          'capturedAt': capturedAt,
          'latitude': latitude,
          'longitude': longitude,
          'accuracy': accuracy,
          'isMocked': isMocked,
        },
        headers: await _authHeaders(),
      );
      return {'success': true, 'url': res['url'], 'distanceM': res['distanceM']};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message, 'code': e.code, 'distanceM': e.details['distanceM']};
    } catch (e) {
      return {'success': false, 'message': 'Không gửi được ảnh, vui lòng thử lại'};
    }
  }

  /// Luồng CŨ: nộp URL ảnh đã tải lên (ảnh không được xác minh — server ghi verified=false).
  /// Bản app hiện tại dùng [submitSopPhoto]; giữ hàm này cho tương thích.
  /// Nộp ảnh cho 1 trong 4 điểm chạm: đồng phục / bạt lót sàn /
  /// dọn dẹp trước / dọn dẹp sau.
  Future<Map<String, dynamic>> submitSopMedia(
    String jobId, {
    required String type, // 'uniform' | 'tarp_before' | 'cleanup_before' | 'cleanup_after'
    required String photoUrl,
  }) async {
    try {
      await _api.postWithHeaders(
        'jobs/$jobId/sop/media',
        {'type': type, 'photoUrl': photoUrl},
        headers: await _authHeaders(),
      );
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Nộp clip bằng chứng sự cố phát sinh ngoài báo giá ban đầu.
  Future<Map<String, dynamic>> submitSopIncidentClip(String jobId, {required String clipUrl}) async {
    try {
      await _api.postWithHeaders(
        'jobs/$jobId/sop/incident-clip',
        {'clipUrl': clipUrl},
        headers: await _authHeaders(),
      );
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Điểm chạm #5: khách xác nhận nghiệm thu bằng chữ ký cảm ứng.
  Future<Map<String, dynamic>> submitSopAcceptance(String jobId, {required String signatureUrl}) async {
    try {
      await _api.postWithHeaders(
        'jobs/$jobId/sop/acceptance',
        {'signatureUrl': signatureUrl},
        headers: await _authHeaders(),
      );
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  // ════════════════════════════════════════════════════════════
  // TRỤ CỘT 3.2 — Đánh giá thợ (nguồn dữ liệu "rating trung bình"
  // cho Tiering System, xem tierService.js)
  // ════════════════════════════════════════════════════════════

  /// Khách đánh giá thợ sau khi đơn đã hoàn thành — chỉ 1 lần/đơn.
  Future<Map<String, dynamic>> rateJob(String jobId, {required int rating, String? review}) async {
    try {
      await _api.postWithHeaders(
        'jobs/$jobId/rate',
        {'rating': rating, if (review != null) 'review': review},
        headers: await _authHeaders(),
      );
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  // ─── Từ chối đơn (thêm uid vào rejectedBy) — vẫn ghi thẳng Firestore
  //     vì chỉ ảnh hưởng tới góc nhìn của riêng thợ này, không tranh
  //     chấp với thợ khác nên không cần nguyên tử hoá qua backend.
  Future<void> rejectJob(String jobId, String technicianId) async {
    try {
      await _firestore.collection('jobs').doc(jobId).update({
        'rejectedBy': FieldValue.arrayUnion([technicianId]),
      });
    } catch (e) {
      print('Lỗi rejectJob: $e');
    }
  }

  // ─── Đơn đang mời thợ: đọc qua BACKEND (GET /api/jobs/pending) ───
  // Không đọc thẳng Firestore nữa: rules chỉ cho đọc jobs khi là khách/thợ của đơn.
  // Backend chỉ trả đơn mời đúng thợ này (candidateIds) và đã bỏ SĐT khách,
  // serial và ảnh tem (thay bằng nameplateSummary).

  /// Khoảng thời gian tải lại danh sách đơn mời (không có cập nhật tức thì như Firestore).
  static const Duration pendingPollInterval = Duration(seconds: 20);

  /// Đơn đang mời thợ hiện tại, mới nhất trước, đã bỏ đơn thợ đã từ chối.
  /// Mỗi phần tử có `id`; `createdAt` là DateTime (hoặc null). Ném [ApiException] khi lỗi.
  Future<List<Map<String, dynamic>>> fetchPendingJobs() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw ApiException(401, 'Vui lòng đăng nhập lại');
    final rows = await _api.getRawWithHeaders('jobs/pending', headers: await _authHeaders());
    return rows
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .where((r) => !List<String>.from((r['rejectedBy'] as List?) ?? const []).contains(uid))
        .map((r) => {
              ...r,
              'createdAt': parseApiDate(r['createdAt']),
              if (r['scheduledTime'] is Map) 'scheduledTime': parseApiDate(r['scheduledTime'])?.toIso8601String(),
            })
        .toList();
  }

  /// Tải [fetchPendingJobs] ngay rồi lặp lại mỗi [interval]. Lỗi được phát qua stream
  /// (lần tải sau vẫn chạy). Hủy subscription để dừng.
  Stream<List<Map<String, dynamic>>> watchPendingJobs({Duration interval = pendingPollInterval}) {
    late final StreamController<List<Map<String, dynamic>>> controller;
    Timer? timer;
    var busy = false;
    Future<void> tick() async {
      if (busy || controller.isClosed) return;
      busy = true;
      try {
        final rows = await fetchPendingJobs();
        if (!controller.isClosed) controller.add(rows);
      } catch (e, st) {
        if (!controller.isClosed) controller.addError(e, st);
      } finally {
        busy = false;
      }
    }

    controller = StreamController<List<Map<String, dynamic>>>(
      onListen: () {
        tick();
        timer = Timer.periodic(interval, (_) => tick());
      },
      onCancel: () {
        timer?.cancel();
      },
    );
    return controller.stream;
  }

  /// Ngày từ JSON của backend: Timestamp Firestore bị tuần tự hóa thành
  /// `{_seconds, _nanoseconds}`, hoặc chuỗi ISO, hoặc số mili-giây.
  static DateTime? parseApiDate(dynamic v) {
    if (v == null) return null;
    if (v is DateTime) return v;
    if (v is Map) {
      final s = v['_seconds'] ?? v['seconds'];
      if (s is num) return DateTime.fromMillisecondsSinceEpoch((s * 1000).round());
      return null;
    }
    if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.round());
    return DateTime.tryParse(v.toString())?.toLocal();
  }

  Future<List<Job>> getPendingJobs() async {
    try {
      final rows = await fetchPendingJobs();
      return rows.take(20).map((data) {
        final id = (data['id'] ?? '').toString();
        return Job.fromJson({
          ...data,
          // Job.fromJson đọc createdAt là Timestamp.
          'createdAt': Timestamp.fromDate((data['createdAt'] as DateTime?) ?? DateTime.now()),
        }, id);
      }).toList();
    } catch (e) {
      print('Lỗi getPendingJobs: $e');
      return [];
    }
  }

  // ─── Đơn của chính khách / thợ — đọc thẳng Firestore (rules cho phép) ───
  Future<List<Job>> getCustomerJobs(String customerId) async {
    try {
      final snapshot = await _firestore
          .collection('jobs')
          .where('customerId', isEqualTo: customerId)
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        data['createdAt'] =
            (data['createdAt'] as Timestamp?)?.toDate().toIso8601String() ??
                DateTime.now().toIso8601String();
        return Job.fromJson(data, doc.id);
      }).toList();
    } catch (e) {
      print('Lỗi getCustomerJobs: $e');
      return [];
    }
  }

  Future<List<Job>> getTechnicianJobs(String technicianId) async {
    try {
      final snapshot = await _firestore
          .collection('jobs')
          .where('technicianId', isEqualTo: technicianId)
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        data['createdAt'] =
            (data['createdAt'] as Timestamp?)?.toDate().toIso8601String() ??
                DateTime.now().toIso8601String();
        return Job.fromJson(data, doc.id);
      }).toList();
    } catch (e) {
      print('Lỗi getTechnicianJobs: $e');
      return [];
    }
  }
}

/// Kết quả một thao tác có thể bị backend từ chối, kèm thông điệp để hiển thị.
class ActionResult {
  final bool ok;
  final String? message;
  final bool blockedByFraud;

  /// Mã lỗi backend (vd 'GEOFENCE_TOO_FAR', 'OTP_INVALID', 'CANCEL_REQUIRES_DISPUTE').
  final String? code;
  final int? statusCode;

  /// Body phản hồi (thành công) hoặc chi tiết lỗi (vd distanceM, attemptsLeft, lockedUntil).
  final Map<String, dynamic> data;

  /// Trạng thái đơn sau thao tác (đã chuẩn hóa), nếu backend trả về.
  final String? status;

  const ActionResult({
    required this.ok,
    this.message,
    this.blockedByFraud = false,
    this.code,
    this.statusCode,
    this.data = const {},
    this.status,
  });
}
