// Phase C (khách): thẻ quét tem ở form, thẻ "Thông số thiết bị" của đơn, mục thông số trong Tủ đồ.
import 'package:appthuetho/controllers/nameplate_scan_controller.dart';
import 'package:appthuetho/models/job_status.dart';
import 'package:appthuetho/services/api_service.dart';
import 'package:appthuetho/services/home_asset_service.dart';
import 'package:appthuetho/services/nameplate_scan_service.dart';
import 'package:appthuetho/views/customer/assets/asset_detail_screen.dart';
import 'package:appthuetho/views/shared/nameplate/nameplate_cards.dart';
import 'package:appthuetho/views/shared/nameplate/nameplate_compare_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/nameplate_fakes.dart';

class _FakeAssetService extends HomeAssetService {
  _FakeAssetService({required this.detail}) : super(authHeaders: () async => const {});

  Map<String, dynamic> detail;

  @override
  Future<Map<String, dynamic>> getAsset(String assetId) async => detail;

  @override
  Future<({Map<String, dynamic> asset, List<Map<String, dynamic>> jobs})> getAssetHistory(String assetId) async =>
      (asset: detail, jobs: const <Map<String, dynamic>>[]);
}

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 780) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

void main() {
  group('NameplateFields cho Tủ đồ / mô tả', () {
    test('fromAsset đọc specs; toAssetJson chỉ gửi trường có giá trị', () {
      final f = NameplateFields.fromAsset({
        'deviceType': 'Sửa điều hòa',
        'brand': 'Daikin',
        'model': 'FTKB35',
        'serialNumber': null,
        'specs': {'powerW': 1050, 'voltageV': null, 'manufactureYear': 2022.0},
      });
      expect(f.model, 'FTKB35');
      expect(f.powerW, 1050);
      expect(f.manufactureYear, 2022);
      expect(f.toAssetJson(), {
        'brand': 'Daikin',
        'model': 'FTKB35',
        'specs': {'powerW': 1050, 'manufactureYear': 2022},
      });
      expect(const NameplateFields().toAssetJson(), isEmpty);
    });

    test('withoutSerial giữ các trường khác', () {
      const f = NameplateFields(brand: 'LG', model: 'M1', serialNumber: 'S1', powerW: 900);
      expect(f.withoutSerial(), const NameplateFields(brand: 'LG', model: 'M1', powerW: 900));
    });

    test('descriptionLine ghép các dòng có giá trị', () {
      const f = NameplateFields(brand: 'LG', powerW: 900, voltageV: 220);
      expect(f.descriptionLine, 'Hãng: LG, Công suất: 900 W, Điện áp: 220 V');
    });
  });

  group('NameplateAttachCard', () {
    testWidgets('chưa có thông số: bấm ô → mở quét', (tester) async {
      var scans = 0;
      await tester.pumpWidget(_host(NameplateAttachCard(outcome: null, onScan: () => scans++, onRemove: () {})));
      expect(find.text('Quét tem thông số (không bắt buộc)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('nameplate-attach-scan')));
      expect(scans, 1);
    });

    testWidgets('có kết quả: tóm tắt, nguồn Tủ đồ, bỏ thông số, quét lại', (tester) async {
      var scans = 0, removes = 0;
      await tester.pumpWidget(_host(NameplateAttachCard(
        outcome: const NameplateScanOutcome(
          scanId: 's1',
          fields: NameplateFields(brand: 'Daikin', model: 'FTKB35XVMV', powerW: 1050, serialNumber: 'E01'),
        ),
        sourceLabel: 'Từ Tủ đồ',
        onScan: () => scans++,
        onRemove: () => removes++,
      )));
      expect(find.text('Daikin · FTKB35XVMV · 1050W'), findsOneWidget);
      expect(find.text('Từ Tủ đồ · Serial E01'), findsOneWidget);
      expect(find.textContaining('ghi kèm phần mô tả'), findsNothing);
      await tester.tap(find.byKey(const Key('nameplate-attach-remove')));
      await tester.tap(find.byKey(const Key('nameplate-attach-rescan')));
      expect((removes, scans), (1, 1));
    });

    testWidgets('nhập tay: báo thông số sẽ ghi kèm mô tả', (tester) async {
      await tester.pumpWidget(_host(NameplateAttachCard(
        outcome: const NameplateScanOutcome(fields: NameplateFields(brand: 'LG'), manual: true),
        onScan: () {},
        onRemove: () {},
      )));
      expect(find.text('Bạn tự nhập'), findsOneWidget);
      expect(find.textContaining('ghi kèm phần mô tả'), findsOneWidget);
    });
  });

  group('JobNameplatesCard', () {
    late FakeNameplateScanService service;
    setUp(() => service = FakeNameplateScanService(scanResult: sampleResult()));

    Future<void> pump(WidgetTester tester, {NameplateViewer viewer = NameplateViewer.customer, String status = JobStatus.accepted, String token = ''}) async {
      _phone(tester);
      await tester.pumpWidget(_host(JobNameplatesCard(
        jobId: 'job_1',
        viewer: viewer,
        status: status,
        refreshToken: token,
        service: service,
      )));
      await tester.pump();
    }

    testWidgets('chỉ có tem khách: hiện thông số + lời nhắc thợ sẽ xác minh', (tester) async {
      service.jobViews = const JobNameplates(
        customer: NameplateScanView(fields: NameplateFields(brand: 'Daikin', model: 'FTKB35')),
      );
      await pump(tester);
      expect(find.text('Thông số thiết bị'), findsOneWidget);
      expect(find.text('Daikin'), findsOneWidget);
      expect(find.text('Thợ sẽ xác minh lại tem khi đến nhà.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('có tem thợ lệch: khách thấy câu trung tính "CSKH sẽ kiểm tra"', (tester) async {
      service.jobViews = const JobNameplates(
        customer: NameplateScanView(fields: NameplateFields(brand: 'Daikin', serialNumber: 'E1')),
        technician: NameplateScanView(fields: NameplateFields(brand: 'Daikin', serialNumber: 'E2')),
        comparison: NameplateComparison(serial: MatchStatus.mismatch, overall: MatchStatus.mismatch),
      );
      await pump(tester, status: JobStatus.inProgress);
      expect(find.byType(NameplateCompareCard), findsOneWidget);
      expect(find.textContaining('CSKH sẽ kiểm tra'), findsOneWidget);
      expect(find.textContaining('gian lận'), findsNothing);
    });

    testWidgets('thợ xem sau khi đã xác nhận: không nhắc chọn lý do nữa', (tester) async {
      service.jobViews = const JobNameplates(
        customer: NameplateScanView(fields: NameplateFields(serialNumber: 'E1')),
        technician: NameplateScanView(fields: NameplateFields(serialNumber: 'E2')),
        comparison: NameplateComparison(serial: MatchStatus.mismatch, overall: MatchStatus.mismatch),
      );
      await pump(tester, viewer: NameplateViewer.technician, status: JobStatus.inProgress);
      expect(find.textContaining('chọn lý do'), findsNothing);
      expect(find.textContaining('đã ghi nhận lý do'), findsOneWidget);
    });

    testWidgets('chưa có tem: khách được mời quét trước khi thợ tới; thợ đã đến thì ẩn', (tester) async {
      await pump(tester, status: JobStatus.pending);
      expect(find.byKey(const Key('nameplate-attach-scan')), findsOneWidget);

      await pump(tester, status: JobStatus.inProgress);
      expect(find.byKey(const Key('job-nameplates-card')), findsNothing);
    });

    testWidgets('lỗi tải: hiện "Thử lại", bấm thì gọi lại', (tester) async {
      service.jobViewsError = ApiException(0, 'offline');
      await pump(tester);
      expect(find.text('Chưa tải được thông số thiết bị.'), findsOneWidget);
      service.jobViewsError = null;
      service.jobViews = const JobNameplates(customer: NameplateScanView(fields: NameplateFields(brand: 'LG')));
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      expect(find.text('LG'), findsOneWidget);
    });

    testWidgets('cỡ chữ 130%: mã model không bị ngắt giữa chừng, không tràn', (tester) async {
      _phone(tester);
      service.jobViews = const JobNameplates(
        customer: NameplateScanView(fields: NameplateFields(brand: 'Daikin', model: 'FTKB35XVMV', deviceType: 'Sửa điều hòa')),
        technician: NameplateScanView(fields: NameplateFields(brand: 'DAIKIN', model: 'FTKB35XVMV', deviceType: 'Sửa điều hòa')),
        comparison: NameplateComparison(model: MatchStatus.match, overall: MatchStatus.match),
      );
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(360, 780), textScaler: TextScaler.linear(1.3)),
          child: Scaffold(body: SingleChildScrollView(child: JobNameplatesCard(
            jobId: 'job_1',
            viewer: NameplateViewer.customer,
            status: JobStatus.inProgress,
            service: service,
          ))),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final models = find.text('FTKB35XVMV');
      expect(models, findsNWidgets(2));
      for (final e in models.evaluate()) {
        expect(find.ancestor(of: find.byWidget(e.widget), matching: find.byType(FittedBox)), findsOneWidget);
      }
    });

    testWidgets('refreshToken đổi (backend ghi tem mới) → tải lại', (tester) async {
      await pump(tester, token: 'a');
      final before = service.jobViewsCalls;
      await pump(tester, token: 'b');
      expect(service.jobViewsCalls, before + 1);
    });
  });

  group('Tủ đồ — chi tiết thiết bị', () {
    testWidgets('có thông số tem: hiện dòng thông số, ảnh tem, nút "Quét lại tem"', (tester) async {
      _phone(tester);
      final service = _FakeAssetService(detail: {
        '_id': 'a1',
        'name': 'Máy lạnh phòng khách',
        'deviceType': 'Sửa điều hòa',
        'brand': 'Daikin',
        'model': 'FTKB35XVMV',
        'serialNumber': 'E0123456',
        'specs': {'powerW': 1050, 'voltageV': 220, 'manufactureYear': null},
        'nameplateScanId': 's1',
        'nameplateImageUrl': 'https://example.invalid/tem.jpg',
      });
      await tester.pumpWidget(MaterialApp(home: AssetDetailScreen(assetId: 'a1', service: service)));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('asset-nameplate-section')), findsOneWidget);
      expect(find.text('FTKB35XVMV'), findsOneWidget);
      expect(find.text('1050 W'), findsOneWidget);
      expect(find.byKey(const Key('nameplate-image')), findsOneWidget);
      expect(find.text('Quét lại tem'), findsOneWidget);
    });

    testWidgets('chưa có thông số: lời mời quét tem', (tester) async {
      _phone(tester);
      final service = _FakeAssetService(detail: {'_id': 'a1', 'name': 'Tủ lạnh', 'deviceType': 'Sửa tủ lạnh'});
      await tester.pumpWidget(MaterialApp(home: AssetDetailScreen(assetId: 'a1', service: service)));
      await tester.pumpAndSettle();
      expect(find.text('Quét tem'), findsOneWidget);
      expect(find.textContaining('Chưa có thông số'), findsOneWidget);
      expect(find.byKey(const Key('nameplate-image')), findsNothing);
    });
  });
}
