// lib/controllers/technician_map_provider.dart
// ============================================================
// State cho màn hình bản đồ nhận đơn của thợ (TechnicianHomeMapScreen).
//
// Dữ liệu thật qua TechnicianJobsRepository:
//   - Đơn chờ & đơn của thợ: stream Firestore (tự cập nhật realtime).
//   - Trạng thái trực tuyến, tên, avatar: users/{uid}.
//   - Nhận đơn / xuất phát / check-in: backend qua JobService.
// Các bước sau khi đến nơi (ảnh SOP, báo giá, bảo hành, mã nghiệm thu)
// do JobProgressScreen xử lý — màn hình bản đồ mở màn đó.
// ============================================================
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/job_status.dart';
import '../models/order_model.dart';
import '../services/api_service.dart' show ApiException;
import '../services/job_service.dart' show ActionResult;
import '../services/technician_jobs_repository.dart';

class TechnicianMapProvider extends ChangeNotifier {
  TechnicianMapProvider({TechnicianJobsRepository? repository})
      : _repo = repository ?? FirestoreTechnicianJobsRepository() {
    _subscribe();
    _updatePosition();
  }

  final TechnicianJobsRepository _repo;

  /// Tâm mặc định khi chưa có vị trí thợ: trung tâm TP.HCM.
  static const LatLng defaultCenter = LatLng(10.7769, 106.7009);

  static const String allServices = 'Tất cả dịch vụ';
  static const String otherServices = 'Dịch vụ khác';

  /// Nhóm lọc → các giá trị serviceType thật (danh sách ở post_job_screen.dart).
  static const Map<String, List<String>> _filterGroups = {
    'Sửa điều hòa': ['Sửa điều hòa', 'Vệ sinh máy lạnh'],
    'Sửa tủ lạnh': ['Sửa tủ lạnh'],
    'Sửa máy giặt': ['Sửa máy giặt'],
    'Sửa điện nước': ['Sửa điện', 'Sửa nước', 'Sửa điện nước'],
  };

  static final List<String> serviceFilters = [
    allServices,
    ..._filterGroups.keys,
    otherServices,
  ];

  /// Khu vực nhu cầu cao (lớp heatmap) — các cụm quận đông đơn ở TP.HCM.
  static const List<LatLng> highDemandZones = [
    LatLng(10.7790, 106.7000), // Q.1
    LatLng(10.8015, 106.7120), // Bình Thạnh
    LatLng(10.7985, 106.7320), // Thảo Điền
    LatLng(10.7620, 106.6820), // Q.5 - Q.10
  ];

  StreamSubscription<TechnicianProfile>? _profileSub;
  StreamSubscription<List<OrderModel>>? _pendingSub;
  StreamSubscription<List<OrderModel>>? _mineSub;
  Completer<void>? _firstPending;

  TechnicianProfile _profile = const TechnicianProfile(name: '');
  bool _profileLoaded = false;
  LatLng? _gpsPosition;
  bool _hasGps = false;

  List<OrderModel> _pending = [];
  List<OrderModel> _mine = [];
  bool _pendingLoaded = false;
  String? _error;

  String _serviceFilter = allServices;
  String? _selectedOrderId;
  bool _showHeatmap = false;
  bool _isRefreshing = false;
  bool _savingOnline = false;
  final Set<String> _busyOrderIds = {};
  bool _disposed = false;

  // ── Getter ──────────────────────────────────────────────────

  String get technicianName => _profile.name.isEmpty ? 'Thợ sửa chữa' : _profile.name;
  String? get avatarUrl => _profile.avatarUrl;
  bool get isAvailable => _profile.isOnline;
  bool get profileLoaded => _profileLoaded;
  bool get savingOnline => _savingOnline;

  /// GPS hiện tại → vị trí đã lưu trong hồ sơ → trung tâm TP.HCM.
  LatLng get technicianPosition => _gpsPosition ?? _profile.lastKnownPosition ?? defaultCenter;

  /// false = đang dùng vị trí dự phòng (khoảng cách chỉ mang tính tương đối).
  bool get hasRealPosition => _hasGps || _profile.lastKnownPosition != null;

  bool get isLoading => !_pendingLoaded;
  String? get error => _error;
  String get serviceFilter => _serviceFilter;
  bool get showHeatmap => _showHeatmap;
  bool get isRefreshing => _isRefreshing;
  bool isBusy(String orderId) => _busyOrderIds.contains(orderId);

  /// Đơn chờ nhận có tọa độ, đã lọc theo dịch vụ, gần nhất trước.
  List<OrderModel> get nearbyOrders {
    final pos = technicianPosition;
    const distance = Distance();
    return _pending
        .where((o) => o.isPending && o.address.hasCoordinates && _matchesFilter(o.serviceName))
        .map((o) => o.copyWith(
              distanceKm: double.parse(
                (distance.as(LengthUnit.Meter, pos, LatLng(o.address.lat, o.address.lng)) / 1000)
                    .toStringAsFixed(1),
              ),
            ))
        .toList()
      ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
  }

  /// Đơn thợ đang phụ trách, giờ hẹn sớm nhất trước (đơn gọi ngay lên đầu).
  List<OrderModel> get activeOrders => [..._mine]..sort((a, b) {
      final ta = a.scheduledTime ?? DateTime.fromMillisecondsSinceEpoch(0);
      final tb = b.scheduledTime ?? DateTime.fromMillisecondsSinceEpoch(0);
      return ta.compareTo(tb);
    });

  int get activeCount => _mine.length;

  String? get selectedOrderId => _selectedOrderId;

  OrderModel? get selectedOrder {
    final list = nearbyOrders;
    if (list.isEmpty) return null;
    return list.firstWhere((o) => o.id == _selectedOrderId, orElse: () => list.first);
  }

  bool _matchesFilter(String serviceType) {
    if (_serviceFilter == allServices) return true;
    if (_serviceFilter == otherServices) {
      return !_filterGroups.values.any((types) => types.contains(serviceType));
    }
    return _filterGroups[_serviceFilter]?.contains(serviceType) ?? false;
  }

  // ── Đăng ký stream ─────────────────────────────────────────

  void _subscribe() {
    _profileSub?.cancel();
    _pendingSub?.cancel();
    _mineSub?.cancel();
    _firstPending = Completer<void>();

    _profileSub = _repo.watchProfile().listen((p) {
      _profile = p;
      _profileLoaded = true;
      _notify();
    }, onError: (Object e) {
      _profileLoaded = true;
      _error = _describe(e);
      _notify();
    });

    _pendingSub = _repo.watchPendingOrders().listen((orders) {
      _pending = orders;
      _pendingLoaded = true;
      _error = null;
      _completeFirstPending();
      _notify();
    }, onError: (Object e) {
      _pendingLoaded = true;
      _error = _describe(e);
      _completeFirstPending();
      _notify();
    });

    _mineSub = _repo.watchMyActiveOrders().listen((orders) {
      _mine = orders;
      _notify();
    }, onError: (Object e) {
      _error = _describe(e);
      _notify();
    });
  }

  void _completeFirstPending() {
    final c = _firstPending;
    if (c != null && !c.isCompleted) c.complete();
  }

  /// Lấy lại GPS (nút "Về vị trí của tôi"). Trả về false nếu không lấy được.
  Future<bool> locate() async {
    final pos = await _repo.currentPosition();
    if (pos == null || _disposed) return false;
    _gpsPosition = pos;
    _hasGps = true;
    _notify();
    return true;
  }

  Future<void> _updatePosition() async {
    final pos = await _repo.currentPosition();
    if (pos == null || _disposed) return;
    _gpsPosition = pos;
    _hasGps = true;
    _notify();
  }

  // ── Hành động ───────────────────────────────────────────────

  /// Bật/tắt nhận đơn (users/{uid}.isOnline — backend chỉ mời thợ đang online).
  /// Trả về thông báo lỗi, hoặc null nếu thành công.
  Future<String?> setAvailable(bool value) async {
    if (_profile.isOnline == value || _savingOnline) return null;
    final previous = _profile;
    _profile = TechnicianProfile(
      name: previous.name,
      avatarUrl: previous.avatarUrl,
      isOnline: value,
      lastKnownPosition: previous.lastKnownPosition,
    );
    _savingOnline = true;
    _notify();
    try {
      await _repo.setOnline(value);
      if (value) unawaited(_updatePosition());
      return null;
    } catch (e) {
      _profile = previous;
      return 'Không cập nhật được trạng thái: ${_describe(e)}';
    } finally {
      _savingOnline = false;
      _notify();
    }
  }

  void selectOrder(String orderId) {
    if (_selectedOrderId == orderId) return;
    _selectedOrderId = orderId;
    _notify();
  }

  void setServiceFilter(String filter) {
    if (_serviceFilter == filter) return;
    _serviceFilter = filter;
    final list = nearbyOrders;
    _selectedOrderId = list.isNotEmpty ? list.first.id : null;
    _notify();
  }

  void toggleHeatmap() {
    _showHeatmap = !_showHeatmap;
    _notify();
  }

  /// Lấy lại vị trí GPS và đăng ký lại stream. Trả về số đơn chờ quanh đây.
  Future<int> refreshOrders() async {
    if (_isRefreshing) return nearbyOrders.length;
    _isRefreshing = true;
    _notify();

    _subscribe();
    await Future.wait([
      _updatePosition(),
      _firstPending!.future.timeout(const Duration(seconds: 10), onTimeout: () {}),
    ]);

    _isRefreshing = false;
    _notify();
    return nearbyOrders.length;
  }

  /// Nhận đơn qua backend (nguyên tử, chống 2 thợ nhận cùng lúc).
  Future<AcceptOutcome> acceptOrder(OrderModel order) async {
    if (!isAvailable) {
      return const AcceptOutcome.failed(AcceptFailure.other, 'Bật trực tuyến để nhận đơn');
    }
    if (_busyOrderIds.contains(order.id)) {
      return const AcceptOutcome.failed(AcceptFailure.other, 'Đang xử lý, vui lòng chờ');
    }
    _busyOrderIds.add(order.id);
    _notify();

    AcceptOutcome outcome;
    try {
      outcome = await _repo.acceptOrder(order);
    } catch (e) {
      outcome = AcceptOutcome.failed(AcceptFailure.other, _describe(e));
    }

    _busyOrderIds.remove(order.id);
    if (outcome.ok || outcome.failure == AcceptFailure.alreadyTaken) {
      // Cập nhật ngay, không chờ stream Firestore báo về.
      _pending = _pending.where((o) => o.id != order.id).toList();
      if (outcome.ok && _mine.every((o) => o.id != order.id)) {
        _mine = [..._mine, order.copyWith(status: JobStatus.accepted)];
      }
      if (_selectedOrderId == order.id) {
        final list = nearbyOrders;
        _selectedOrderId = list.isNotEmpty ? list.first.id : null;
      }
    }
    _notify();
    return outcome;
  }

  /// Bỏ qua đơn (không hiện lại cho thợ này). Trả về lỗi hoặc null.
  Future<String?> skipOrder(String orderId) async {
    try {
      await _repo.skipOrder(orderId);
      _pending = _pending.where((o) => o.id != orderId).toList();
      if (_selectedOrderId == orderId) {
        final list = nearbyOrders;
        _selectedOrderId = list.isNotEmpty ? list.first.id : null;
      }
      _notify();
      return null;
    } catch (e) {
      return 'Không bỏ qua được đơn: ${_describe(e)}';
    }
  }

  /// Trạng thái kế tiếp mà màn hình bản đồ tự xử lý được:
  /// ACCEPTED → EN_ROUTE → ARRIVED_INSPECTING. Các bước sau → null (mở JobProgressScreen).
  static String? nextStatus(String status) {
    switch (status) {
      case JobStatus.accepted:
        return JobStatus.enRoute;
      case JobStatus.enRoute:
        return JobStatus.arrivedInspecting;
      default:
        return null;
    }
  }

  /// Nhãn nút hành động trên thẻ "ĐANG LÀM".
  static String actionLabel(String status) {
    switch (status) {
      case JobStatus.accepted:
        return 'Đang di chuyển';
      case JobStatus.enRoute:
        return 'Đã đến nơi';
      case JobStatus.completedPendingConfirm:
        return 'Nhập mã nghiệm thu';
      case JobStatus.disputed:
        return 'Xem tranh chấp';
      default:
        return 'Tiếp tục & hoàn thành';
    }
  }

  /// Bước tiến độ (0..3): 0 = vừa nhận, 1 = đang đi, 2 = đã đến/đang sửa, 3 = đã báo xong.
  static int progressStep(String status) {
    switch (status) {
      case JobStatus.accepted:
        return 0;
      case JobStatus.enRoute:
        return 1;
      case JobStatus.completedPendingConfirm:
        return 3;
      default:
        return 2;
    }
  }

  /// Chuyển đơn sang bước kế tiếp qua backend (xuất phát / check-in GPS).
  Future<ActionResult> advanceStatus(String orderId) async {
    final index = _mine.indexWhere((o) => o.id == orderId);
    if (index < 0) return const ActionResult(ok: false, message: 'Không tìm thấy đơn');
    final current = _mine[index].status;
    final next = nextStatus(current);
    if (next == null) return const ActionResult(ok: false, message: 'Mở tiến trình đơn để tiếp tục');
    if (_busyOrderIds.contains(orderId)) {
      return const ActionResult(ok: false, message: 'Đang xử lý, vui lòng chờ');
    }

    _busyOrderIds.add(orderId);
    _notify();
    ActionResult result;
    try {
      result = current == JobStatus.accepted
          ? await _repo.markEnRoute(orderId)
          : await _repo.checkIn(orderId);
    } catch (e) {
      result = ActionResult(ok: false, message: _describe(e));
    }
    _busyOrderIds.remove(orderId);

    if (result.ok) {
      final i = _mine.indexWhere((o) => o.id == orderId);
      if (i >= 0) {
        _mine = [..._mine]..[i] = _mine[i].copyWith(status: result.status ?? next);
      }
    }
    _notify();
    return result;
  }

  // ── Tiện ích ───────────────────────────────────────────────

  static String _describe(Object e) {
    if (e is ApiException) return e.message;
    final s = e.toString();
    if (s.contains('permission-denied')) return 'Không có quyền truy cập dữ liệu, vui lòng đăng nhập lại';
    if (s.contains('unavailable')) return 'Mất kết nối, đang thử lại...';
    return s.replaceFirst('Exception: ', '');
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _profileSub?.cancel();
    _pendingSub?.cancel();
    _mineSub?.cancel();
    super.dispose();
  }
}
