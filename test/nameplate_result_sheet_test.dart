import 'package:appthuetho/controllers/nameplate_scan_controller.dart';
import 'package:appthuetho/services/nameplate_scan_service.dart';
import 'package:appthuetho/views/shared/nameplate/nameplate_result_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/nameplate_fakes.dart';

void main() {
  late FakeNameplateScanService service;

  Future<(NameplateScanController, List<NameplateSheetAction>)> pumpSheet(
    WidgetTester tester, {
    NameplatePurpose purpose = NameplatePurpose.customerJob,
    NameplateResult? result,
  }) async {
    service = FakeNameplateScanService(scanResult: result ?? sampleResult());
    final controller = NameplateScanController(
      purpose: purpose,
      jobId: purpose.isTechnician ? 'job_1' : null,
      service: service,
      device: FakeCaptureDevice(),
    );
    await controller.capture(NameplateSource.camera);
    final actions = <NameplateSheetAction>[];

    tester.view.physicalSize = const Size(360, 780) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChangeNotifierProvider.value(
          value: controller,
          child: NameplateResultSheet(onAction: actions.add),
        ),
      ),
    ));
    await tester.pump();
    return (controller, actions);
  }

  InputDecoration decorationOf(WidgetTester tester, String field) =>
      tester.widget<TextField>(find.byKey(Key('nameplate-field-$field'))).decoration!;

  testWidgets('trường độ tin cậy thấp: viền vàng + "Kiểm tra lại"; trường khác bình thường', (tester) async {
    await pumpSheet(tester, result: sampleResult(lowConfidence: ['serialNumber']));

    final low = decorationOf(tester, 'serialNumber');
    expect(low.helperText, 'Kiểm tra lại');
    expect((low.enabledBorder as OutlineInputBorder).borderSide.color, const Color(0xFFF59E0B));

    final normal = decorationOf(tester, 'brand');
    expect(normal.helperText, isNull);
    expect((normal.enabledBorder as OutlineInputBorder).borderSide.color, isNot(const Color(0xFFF59E0B)));

    expect(find.text('Độ tin cậy 86%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ô số chặn chữ; ô serial chỉ nhận chữ, số, - / .', (tester) async {
    await pumpSheet(tester);

    await tester.enterText(find.byKey(const Key('nameplate-field-powerW')), '12a3W');
    expect(tester.widget<TextField>(find.byKey(const Key('nameplate-field-powerW'))).controller!.text, '123');

    await tester.enterText(find.byKey(const Key('nameplate-field-serialNumber')), 'AB-12/3.x y#');
    expect(
      tester.widget<TextField>(find.byKey(const Key('nameplate-field-serialNumber'))).controller!.text,
      'AB-12/3.xy',
    );
  });

  testWidgets('"Dùng thông tin này" gọi confirm với dữ liệu đã sửa', (tester) async {
    final (_, actions) = await pumpSheet(tester);

    await tester.enterText(find.byKey(const Key('nameplate-field-powerW')), '1100');
    await tester.enterText(find.byKey(const Key('nameplate-field-brand')), 'DAIKIN');
    await tester.ensureVisible(find.byKey(const Key('nameplate-use')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nameplate-use')));
    await tester.pumpAndSettle();

    expect(service.confirmCalls, 1);
    expect(service.lastConfirmScanId, 'scan_1');
    expect(
      service.lastConfirmFields,
      const NameplateFields(
        deviceType: 'Sửa điều hòa',
        brand: 'DAIKIN',
        model: 'FTKB35XVMV',
        serialNumber: 'E0123456',
        powerW: 1100,
        voltageV: 220,
        manufactureYear: 2022,
      ),
    );
    expect(actions, [NameplateSheetAction.confirmed]);
  });

  testWidgets('kết quả đã lưu trước đó hiện nhãn; khách có nút Nhập tay', (tester) async {
    final (_, actions) = await pumpSheet(tester, result: sampleResult(cached: true));
    expect(find.text('Kết quả đã lưu trước đó'), findsOneWidget);
    await tester.ensureVisible(find.text('Nhập tay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhập tay'));
    expect(actions, [NameplateSheetAction.manual]);
  });

  testWidgets('thợ, tem lệch: hiện thẻ so sánh + bắt chọn lý do trước khi xác nhận', (tester) async {
    await pumpSheet(
      tester,
      purpose: NameplatePurpose.technicianOnsite,
      result: sampleResult(
        comparison: const NameplateComparison(
          serial: MatchStatus.mismatch,
          brand: MatchStatus.match,
          overall: MatchStatus.mismatch,
        ),
      ),
    );

    expect(find.text('Tem khách'), findsOneWidget);
    expect(find.text('Nhập tay'), findsNothing); // thợ không có nhập tay
    expect(find.byKey(const Key('nameplate-reasons')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('nameplate-use')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nameplate-use')));
    await tester.pump();
    expect(find.byKey(const Key('nameplate-confirm-error')), findsOneWidget);
    expect(service.confirmCalls, 0);

    await tester.ensureVisible(find.byKey(const Key('nameplate-reason-differentDevice')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nameplate-reason-differentDevice')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('nameplate-use')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nameplate-use')));
    await tester.pumpAndSettle();

    expect(service.confirmCalls, 1);
    expect(service.lastReason, MismatchReason.differentDevice);
  });
}
