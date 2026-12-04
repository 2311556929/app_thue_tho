// lib/services/technician_jobs_repository.dart
// ============================================================
// Nguồn dữ liệu cho màn hình bản đồ nhận đơn của thợ (TechnicianMapProvider).
//
// Đọc:
//   1) Đơn đang mời thợ: qua backend GET /api/jobs/pending (tải lại định kỳ),
//      chỉ đơn có thợ trong candidateIds, không có SĐT khách / serial tem.
//   2) Đơn của chính thợ: Firestore trực tiếp, technicianId == uid (rules cho phép).
// Ghi trạng thái / tiền: luôn qua backend (JobService). Client chỉ ghi
// users/{uid}.isOnline, vị trí, và tự thêm mình vào jobs.rejectedBy.
//
// Tách interface để test widget không cần Firebase (xem test/).
// ============================================================
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/job_status.dart';
import '../models/order_model.dart';
import 'chat_service.dart';
import 'job_service.dart';

/// Hồ sơ rút gọn của thợ đang đăng nhập (users/{uid}).
class TechnicianProfile {
  final String name;
  final String? avatarUrl;
  final bool isOnline;
  final LatLng? lastKnownPosition;

  const TechnicianProfile({
    required this.name,
    this.avatarUrl,
    this.isOnline = false,
    this.lastKnownPosition,
  });
}

enum AcceptFailure { none, alreadyTaken, insufficientDeposit, notApproved, other }

class AcceptOutcome {
  final AcceptFailure failure;
  final String? message;

  const AcceptOutcome.success() : failure = AcceptFailure.none, message = null;
  const AcceptOutcome.failed(this.failure, [this.message]);

  bool get ok => failure == AcceptFailure.none;
}

abstract class TechnicianJobsRepository {
  Stream<TechnicianProfile> watchProfile();
  Future<void> setOnline(bool online);

  /// Đơn chờ nhận mà thợ chưa từ chối.
  Stream<List<OrderModel>> watchPendingOrders();

  /// Đơn thợ đang phụ trách (ACCEPTED … COMPLETED_PENDING_CONFIRM, DISPUTED).
  Stream<List<OrderModel>> watchMyActiveOrders();

  /// Vị trí GPS hiện tại; null nếu tắt định vị / chưa cấp quyền.
  Future<LatLng?> currentPosition();

  Future<AcceptOutcome> acceptOrder(OrderModel order);

  /// ACCEPTED → EN_ROUTE
  Future<ActionResult> markEnRoute(String jobId);

  /// EN_ROUTE → ARRIVED_INSPECTING (backend chặn nếu cách địa chỉ quá xa).
  Future<ActionResult> checkIn(String jobId);

  /// Bỏ qua đơn: thêm mình vào jobs.rejectedBy để đơn không hiện lại.
  Future<void> skipOrder(String jobId);
}

class FirestoreTechnicianJobsRepository implements TechnicianJobsRepository {
  FirestoreTechnicianJobsRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    JobService? jobService,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _jobService = jobService ?? JobService();

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final JobService _jobService;

  static const _myActiveStatuses = [
    JobStatus.accepted,
    JobStatus.enRoute,
    JobStatus.arrivedInspecting,
    JobStatus.quotedWaitingApproval,
    JobStatus.inProgress,
    JobStatus.completedPendingConfirm,
    JobStatus.disputed,
    'accepted',
    'on_the_way',
    'in_progress',
  ];

  String? get _uid => _auth.currentUser?.uid;

  @override
  Stream<TechnicianProfile> watchProfile() {
    final uid = _uid;
    if (uid == null) return Stream.error('Vui lòng đăng nhập lại');
    return _db.collection('users').doc(uid).snapshots().map((snap) {
      final d = snap.data() ?? const <String, dynamic>{};
      final lat = d['latitude'];
      final lng = d['longitude'];
      final avatar = (d['avatar'] ?? d['avatarUrl'] ?? '').toString();
      return TechnicianProfile(
        name: (d['name'] ?? _auth.currentUser?.displayName ?? 'Thợ sửa chữa').toString(),
        avatarUrl: avatar.isEmpty ? null : avatar,
        isOnline: d['isOnline'] == true,
        lastKnownPosition:
            lat is num && lng is num && (lat != 0 || lng != 0) ? LatLng(lat.toDouble(), lng.toDouble()) : null,
      );
    });
  }

  @override
  Future<void> setOnline(bool online) async {
    final uid = _uid;
    if (uid == null) throw 'Vui lòng đăng nhập lại';
    await _db.collection('users').doc(uid).update({'isOnline': online});
  }

  @override
  Stream<List<OrderModel>> watchPendingOrders() {
    if (_uid == null) return Stream.error('Vui lòng đăng nhập lại');
    // Qua backend (GET /api/jobs/pending), tải lại mỗi 20 giây: rules không cho thợ
    // đọc thẳng đơn chưa thuộc về mình. Danh sách đã bỏ đơn thợ đã từ chối.
    return _jobService.watchPendingJobs().map((rows) => rows
        .map((r) => OrderModel.fromFirestore((r['id'] ?? '').toString(), r))
        .where((o) => o.id.isNotEmpty)
        .toList());
  }

  @override
  Stream<List<OrderModel>> watchMyActiveOrders() {
    final uid = _uid;
    if (uid == null) return Stream.error('Vui lòng đăng nhập lại');
    return _db
        .collection('jobs')
        .where('technicianId', isEqualTo: uid)
        .where('status', whereIn: _myActiveStatuses)
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map((doc) => OrderModel.fromFirestore(doc.id, doc.data())).toList());
  }

  @override
  Future<LatLng?> currentPosition() async {
    try {
      final position = await _gpsPosition(LocationAccuracy.high);
      final uid = _uid;
      if (uid != null) {
        // Backend khớp đơn theo users.latitude/longitude của thợ (matchingService.js).
        unawaited(_db.collection('users').doc(uid).update({
          'latitude': position.latitude,
          'longitude': position.longitude,
          'locationUpdatedAt': FieldValue.serverTimestamp(),
        }).catchError((_) {}));
      }
      return LatLng(position.latitude, position.longitude);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AcceptOutcome> acceptOrder(OrderModel order) async {
    final uid = _uid;
    if (uid == null) return const AcceptOutcome.failed(AcceptFailure.other, 'Vui lòng đăng nhập lại');

    final result = await _jobService.acceptJob(order.id, uid);
    if (result['success'] != true) {
      final message = result['message'] as String?;
      if (result['alreadyTaken'] == true) {
        return AcceptOutcome.failed(AcceptFailure.alreadyTaken, message);
      }
      if (result['insufficientDeposit'] == true) {
        return AcceptOutcome.failed(AcceptFailure.insufficientDeposit, message);
      }
      if (result['notApproved'] == true) {
        return AcceptOutcome.failed(AcceptFailure.notApproved, message);
      }
      return AcceptOutcome.failed(AcceptFailure.other, message);
    }

    // Như NewJobsScreen: mở sẵn phòng chat với khách. Lỗi chat không làm hỏng việc nhận đơn.
    if (order.customerId.isNotEmpty) {
      try {
        await ChatService().createOrGetChatRoom(order.customerId, uid);
      } catch (_) {}
    }
    return const AcceptOutcome.success();
  }

  @override
  Future<ActionResult> markEnRoute(String jobId) => _jobService.enRoute(jobId);

  @override
  Future<ActionResult> checkIn(String jobId) async {
    final Position position;
    try {
      position = await _gpsPosition(LocationAccuracy.best);
    } catch (e) {
      return ActionResult(ok: false, code: 'GPS_UNAVAILABLE', message: e.toString());
    }
    return _jobService.checkIn(
      jobId,
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
      isMocked: position.isMocked,
    );
  }

  @override
  Future<void> skipOrder(String jobId) async {
    final uid = _uid;
    if (uid == null) throw 'Vui lòng đăng nhập lại';
    await _db.collection('jobs').doc(jobId).update({
      'rejectedBy': FieldValue.arrayUnion([uid]),
    });
  }

  /// Lấy vị trí GPS; ném chuỗi lỗi tiếng Việt khi không lấy được.
  Future<Position> _gpsPosition(LocationAccuracy accuracy) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw 'Vui lòng bật GPS/Định vị trên điện thoại';
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) throw 'Chưa cấp quyền truy cập vị trí';
    if (permission == LocationPermission.deniedForever) {
      throw 'Quyền vị trí đã bị tắt vĩnh viễn. Hãy bật lại trong Cài đặt của điện thoại.';
    }
    return Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(accuracy: accuracy, timeLimit: const Duration(seconds: 20)),
    );
  }
}
