import 'dart:async';

import 'package:appthuetho/models/job_status.dart';
import 'package:appthuetho/models/order_model.dart';
import 'package:appthuetho/services/job_service.dart' show ActionResult;
import 'package:appthuetho/services/technician_jobs_repository.dart';
import 'package:appthuetho/views/provider/map_home/technician_home_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

/// Repository giả: giữ dữ liệu trong bộ nhớ, đẩy qua stream như Firestore.
class FakeTechnicianJobsRepository implements TechnicianJobsRepository {
  FakeTechnicianJobsRepository({List<OrderModel>? pending, this.online = true})
      : _pending = pending ?? _sampleOrders();

  bool online;
  List<OrderModel> _pending;
  final List<OrderModel> _mine = [];
  AcceptOutcome nextAccept = const AcceptOutcome.success();
  ActionResult nextCheckIn = const ActionResult(ok: true, status: JobStatus.arrivedInspecting);
  final List<String> calls = [];

  final _profile = StreamController<TechnicianProfile>.broadcast();
  final _pendingCtl = StreamController<List<OrderModel>>.broadcast();
  final _mineCtl = StreamController<List<OrderModel>>.broadcast();

  TechnicianProfile get _p => TechnicianProfile(
        name: 'Phạm Hoàng Khánh',
        isOnline: online,
        lastKnownPosition: const LatLng(10.7769, 106.7009),
      );

  Stream<T> _seeded<T>(StreamController<T> ctl, T Function() current) async* {
    yield current();
    yield* ctl.stream;
  }

  @override
  Stream<TechnicianProfile> watchProfile() => _seeded(_profile, () => _p);

  @override
  Stream<List<OrderModel>> watchPendingOrders() => _seeded(_pendingCtl, () => [..._pending]);

  @override
  Stream<List<OrderModel>> watchMyActiveOrders() => _seeded(_mineCtl, () => [..._mine]);

  @override
  Future<void> setOnline(bool value) async {
    calls.add('setOnline:$value');
    online = value;
    _profile.add(_p);
  }

  @override
  Future<LatLng?> currentPosition() async => null;

  @override
  Future<AcceptOutcome> acceptOrder(OrderModel order) async {
    calls.add('accept:${order.id}');
    if (nextAccept.ok) {
      _pending = _pending.where((o) => o.id != order.id).toList();
      _mine.add(order.copyWith(status: JobStatus.accepted));
      _pendingCtl.add([..._pending]);
      _mineCtl.add([..._mine]);
    }
    return nextAccept;
  }

  @override
  Future<ActionResult> markEnRoute(String jobId) async {
    calls.add('enRoute:$jobId');
    return const ActionResult(ok: true, status: JobStatus.enRoute);
  }

  @override
  Future<ActionResult> checkIn(String jobId) async {
    calls.add('checkIn:$jobId');
    return nextCheckIn;
  }

  @override
  Future<void> skipOrder(String jobId) async {
    calls.add('skip:$jobId');
    _pending = _pending.where((o) => o.id != jobId).toList();
    _pendingCtl.add([..._pending]);
  }

  static List<OrderModel> _sampleOrders() => [
        OrderModel.fromFirestore('job-1', {
          'serviceType': 'Sửa điều hòa',
          'description': 'Máy lạnh không lạnh, chảy nước dàn lạnh',
          'customerAddress': '45 Lê Thánh Tôn, P. Bến Nghé, Q.1, TP.HCM',
          'latitude': 10.7781,
          'longitude': 106.7036,
          'estimatedPrice': 250000,
          'paymentMethod': 'CASH',
          'status': 'pending',
          'jobType': 'immediate',
          'customerId': 'cus-1',
        }),
        OrderModel.fromFirestore('job-2', {
          'serviceType': 'Sửa nước',
          'description': 'Ống nước dưới bồn rửa bị rò rỉ',
          'customerAddress': '88 Xô Viết Nghệ Tĩnh, P.21, Q. Bình Thạnh, TP.HCM',
          'latitude': 10.7962,
          'longitude': 106.7113,
          'estimatedPrice': 0,
          'paymentMethod': 'WALLET',
          'status': 'PENDING',
          'jobType': 'scheduled',
          'scheduledTime': DateTime.now().add(const Duration(hours: 5)).toIso8601String(),
          'depositAmount': 30000,
        }),
      ];
}

void main() {
  Future<FakeTechnicianJobsRepository> pumpScreen(
    WidgetTester tester,
    Size size, {
    FakeTechnicianJobsRepository? repo,
  }) async {
    final r = repo ?? FakeTechnicianJobsRepository();
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: TechnicianHomeMapScreen(repository: r)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return r;
  }

  testWidgets('Màn hình nhỏ: hiện đơn gần nhất từ dữ liệu, không tràn chữ', (tester) async {
    await pumpScreen(tester, const Size(320, 568));

    expect(find.text('Phạm Hoàng Khánh'), findsOneWidget);
    expect(find.text('Đang hoạt động'), findsOneWidget);
    expect(find.text('Cần ngay'), findsOneWidget); // job-1 gần nhất, đơn gọi ngay
    expect(find.text('250.000đ'), findsOneWidget);
    expect(find.text('Thu tiền mặt'), findsOneWidget);
    expect(find.text('Nhận đơn'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Lọc "Sửa điện nước" khớp serviceType "Sửa nước", giá 0 hiện "Thương lượng"',
      (tester) async {
    await pumpScreen(tester, const Size(360, 640));

    await tester.tap(find.text('Tất cả dịch vụ'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Sửa điện nước').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Thương lượng'), findsOneWidget);
    expect(find.textContaining('cần cọc 30.000đ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('OrderModel.nameplate: ưu tiên nameplateSummary (backend mới), lùi về nameplate (đơn cũ)', () {
    final fresh = OrderModel.fromFirestore('j1', {
      'status': 'PENDING',
      'nameplateSummary': {'deviceType': 'Sửa điều hòa', 'brand': 'Daikin', 'model': 'FTKB35', 'powerW': 1050, 'voltageV': null},
      'nameplate': {'brand': 'Cũ'},
    });
    expect(fresh.nameplate?.brand, 'Daikin');
    final legacy = OrderModel.fromFirestore('j2', {'status': 'PENDING', 'nameplate': {'brand': 'LG', 'serialNumber': 'S1'}});
    expect(legacy.nameplate?.brand, 'LG');
    expect(OrderModel.fromFirestore('j3', {'status': 'PENDING', 'nameplateSummary': null}).nameplate, isNull);
  });

  testWidgets('Đơn có tem khách: chip thông số trên thẻ; bảng chi tiết không hiện serial', (tester) async {
    final orders = FakeTechnicianJobsRepository._sampleOrders();
    orders[0] = OrderModel.fromFirestore('job-1', {
      ...orders[0].raw,
      // Đơn cũ chưa chuyển dữ liệu: tem đầy đủ (có serial) còn trên doc đơn → serial vẫn phải bị ẩn.
      'nameplate': {
        'brand': 'Daikin',
        'model': 'FTKB35XVMV',
        'serialNumber': 'E0123456',
        'powerW': 1050,
        'voltageV': 220,
        'deviceType': 'Sửa điều hòa',
      },
    });
    await pumpScreen(tester, const Size(320, 568), repo: FakeTechnicianJobsRepository(pending: orders));

    expect(find.text('Daikin · FTKB35XVMV · 1050W'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Màn 320×568: thẻ đơn cuộn được (nút hành động nằm dưới mép từ trước khi có chip).
    await tester.ensureVisible(find.text('Chi tiết'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Chi tiết'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Mô tả sự cố'), findsOneWidget);
    expect(find.byKey(const Key('order-detail-nameplate')), findsOneWidget);
    expect(find.text('FTKB35XVMV'), findsOneWidget);
    expect(find.text('220 V'), findsOneWidget);
    expect(find.text('E0123456'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Đơn chưa có tem: không có chip', (tester) async {
    await pumpScreen(tester, const Size(360, 640));
    expect(find.byKey(const Key('nameplate-chip')), findsNothing);
  });

  testWidgets('Tắt trực tuyến ghi users.isOnline và ẩn thẻ đơn', (tester) async {
    final repo = await pumpScreen(tester, const Size(360, 640));

    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(repo.calls, contains('setOnline:false'));
    expect(find.text('Ngoại tuyến'), findsOneWidget);
    expect(find.text('Bạn đang ngoại tuyến'), findsOneWidget);
    expect(find.text('Chi tiết'), findsNothing);

    await tester.tap(find.text('Bật trực tuyến'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.calls, contains('setOnline:true'));
    expect(find.text('Chi tiết'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Nhận đơn → tab ĐANG LÀM → xuất phát → check-in', (tester) async {
    final repo = await pumpScreen(tester, const Size(360, 640));

    await tester.tap(find.text('Nhận đơn'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Xác nhận nhận đơn'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Nhận đơn').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(repo.calls, contains('accept:job-1'));
    expect(find.text('1'), findsOneWidget); // badge tab ĐANG LÀM
    expect(find.text('Đã nhận đơn'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Đang di chuyển'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.calls, contains('enRoute:job-1'));

    await tester.tap(find.widgetWithText(ElevatedButton, 'Đã đến nơi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.calls, contains('checkIn:job-1'));
    expect(find.widgetWithText(ElevatedButton, 'Tiếp tục & hoàn thành'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Check-in bị chặn vì ở xa → hiện hộp thoại giải thích', (tester) async {
    final repo = FakeTechnicianJobsRepository()
      ..nextCheckIn = const ActionResult(
        ok: false,
        code: 'GEOFENCE_TOO_FAR',
        message: 'Bạn đang cách địa chỉ khách 850 m',
      );
    await pumpScreen(tester, const Size(360, 640), repo: repo);

    await tester.tap(find.text('Nhận đơn'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Nhận đơn').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Đang di chuyển'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Đã đến nơi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Bạn chưa ở đúng địa chỉ'), findsOneWidget);
    expect(find.text('Bạn đang cách địa chỉ khách 850 m'), findsOneWidget);
    await tester.tap(find.text('Đã hiểu'));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Đơn đã bị thợ khác nhận → báo lỗi, ở lại tab bản đồ', (tester) async {
    final repo = FakeTechnicianJobsRepository()
      ..nextAccept = const AcceptOutcome.failed(AcceptFailure.alreadyTaken);
    await pumpScreen(tester, const Size(360, 640), repo: repo);

    await tester.tap(find.text('Nhận đơn'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Nhận đơn').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Đơn này vừa được thợ khác nhận, vui lòng chọn đơn khác.'), findsOneWidget);
    expect(find.text('Chưa có đơn đang làm'), findsNothing); // không chuyển tab
    await tester.pump(const Duration(seconds: 5));
  });
}
