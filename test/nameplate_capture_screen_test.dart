import 'package:appthuetho/controllers/nameplate_scan_controller.dart';
import 'package:appthuetho/services/api_service.dart';
import 'package:appthuetho/services/nameplate_scan_service.dart';
import 'package:appthuetho/views/shared/nameplate/nameplate_capture_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/nameplate_fakes.dart';

void main() {
  Future<List<NameplateScanOutcome?>> pumpHost(
    WidgetTester tester,
    FakeNameplateScanService service, {
    NameplatePurpose purpose = NameplatePurpose.customerJob,
  }) async {
    final results = <NameplateScanOutcome?>[];
    tester.view.physicalSize = const Size(360, 780) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                results.add(await Navigator.push<NameplateScanOutcome>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => NameplateCaptureScreen(
                      purpose: purpose,
                      jobId: purpose.isTechnician ? 'job_1' : null,
                      service: service,
                      device: FakeCaptureDevice(),
                    ),
                  ),
                ));
              },
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('khách: chọn ảnh → sheet tự mở → xác nhận → trả outcome về màn gọi', (tester) async {
    final service = FakeNameplateScanService(scanResult: sampleResult());
    final results = await pumpHost(tester, service);

    expect(find.text('Quét tem thông số'), findsOneWidget);
    expect(find.byKey(const Key('nameplate-capture-gallery')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(const Key('nameplate-capture-gallery')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nameplate-capture-gallery')));
    await tester.pumpAndSettle();
    expect(find.text('Thông số đọc được'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('nameplate-use')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nameplate-use')));
    await tester.pumpAndSettle();

    expect(results, hasLength(1));
    expect(results.single!.scanId, 'scan_1');
    expect(results.single!.fields.brand, 'Daikin');
    expect(find.text('Mở'), findsOneWidget); // đã quay về màn gọi
  });

  testWidgets('AI bận → thẻ lỗi có "Nhập tay" → form trống → trả outcome nhập tay', (tester) async {
    final service = FakeNameplateScanService(scanError: ApiException(503, 'down', code: 'VISION_UNAVAILABLE'));
    final results = await pumpHost(tester, service);

    await tester.ensureVisible(find.byKey(const Key('nameplate-capture-camera')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nameplate-capture-camera')));
    await tester.pumpAndSettle();
    expect(find.textContaining('AI đang bận'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('nameplate-manual')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nameplate-manual')));
    await tester.pumpAndSettle();
    expect(find.text('Nhập thông số thiết bị'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('nameplate-field-brand')), 'Panasonic');
    await tester.ensureVisible(find.byKey(const Key('nameplate-use')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nameplate-use')));
    await tester.pumpAndSettle();

    expect(results.single!.manual, isTrue);
    expect(results.single!.scanId, isNull);
    expect(results.single!.fields.brand, 'Panasonic');
    expect(service.confirmCalls, 0);
  });

  testWidgets('thợ: chỉ có nút "Chụp tem", có mẹo về GPS', (tester) async {
    final service = FakeNameplateScanService(scanResult: sampleResult());
    await pumpHost(tester, service, purpose: NameplatePurpose.technicianOnsite);

    expect(find.text('Xác minh thiết bị'), findsOneWidget);
    expect(find.byKey(const Key('nameplate-capture-gallery')), findsNothing);
    expect(find.text('Ở nhà khách'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
