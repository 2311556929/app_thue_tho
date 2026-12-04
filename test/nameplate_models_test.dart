import 'package:appthuetho/models/nameplate_models.dart';
import 'package:appthuetho/services/api_service.dart';
import 'package:appthuetho/views/shared/nameplate/nameplate_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NameplateResult.fromJson', () {
    test('đủ trường (ví dụ thật trong hợp đồng v1.1)', () {
      final r = NameplateResult.fromJson({
        'success': true,
        'scanId': 'auto_32',
        'reason': null,
        'nameplate': {
          'brand': 'Sharp',
          'model': 'SJ-X201E',
          'serialNumber': 'SN-OTHER-9',
          'powerW': 150,
          'voltageV': 220,
          'manufactureYear': 2021,
          'deviceType': 'Sửa tủ lạnh',
          'confidence': 0.9,
        },
        'lowConfidenceFields': ['serialNumber'],
        'warnings': ['Công suất hơi thấp'],
        'needsManualReview': false,
        'imageUrl': 'https://host/api/images/1?t=x',
        'cached': true,
        'comparison': {
          'serial': 'MISMATCH',
          'brand': 'MATCH',
          'model': 'MATCH',
          'deviceType': 'MATCH',
          'overall': 'MISMATCH',
          'mismatchedFields': ['serial'],
        },
        'serialMatch': false,
        'imageHash': 'ca533aa9',
      });

      expect(r.success, isTrue);
      expect(r.scanId, 'auto_32');
      expect(r.reason, isNull);
      expect(r.fields.brand, 'Sharp');
      expect(r.brand, 'Sharp'); // getter cũ
      expect(r.powerW, 150);
      expect(r.fields.deviceType, 'Sửa tủ lạnh');
      expect(r.confidence, closeTo(0.9, 1e-9));
      expect(r.isLowConfidence('serialNumber'), isTrue);
      expect(r.isLowConfidence('brand'), isFalse);
      expect(r.warnings, ['Công suất hơi thấp']);
      expect(r.cached, isTrue);
      expect(r.imageUrl, startsWith('https://'));
      expect(r.serialMatch, isFalse);
      expect(r.comparison!.overall, MatchStatus.mismatch);
      expect(r.comparison!.serial, MatchStatus.mismatch);
      expect(r.comparison!.mismatchedFields, ['serial']);
      expect(r.comparison!.requiresReason, isTrue);
    });

    test('thiếu trường: không lỗi, giá trị mặc định an toàn', () {
      final r = NameplateResult.fromJson({});
      expect(r.success, isFalse);
      expect(r.scanId, isNull);
      expect(r.fields.isEmpty, isTrue);
      expect(r.confidence, 0);
      expect(r.lowConfidenceFields, isEmpty);
      expect(r.warnings, isEmpty);
      expect(r.comparison, isNull);
      expect(r.serialMatch, isNull);
      expect(r.cached, isFalse);
    });

    test('NOT_NAMEPLATE: success=false + reason, không có scanId', () {
      final r = NameplateResult.fromJson({
        'success': false,
        'reason': 'NOT_NAMEPLATE',
        'scanId': null,
        'imageUrl': null,
        'nameplate': null,
      });
      expect(r.success, isFalse);
      expect(r.reason, 'NOT_NAMEPLATE');
      expect(r.fields.isEmpty, isTrue);
    });

    test('số kiểu double / chuỗi, chuỗi rỗng thành null', () {
      final r = NameplateResult.fromJson({
        'success': true,
        'nameplate': {
          'brand': '  ',
          'powerW': 1050.0,
          'voltageV': '220',
          'manufactureYear': 2022.4,
          'confidence': '0.75',
        },
      });
      expect(r.fields.brand, isNull);
      expect(r.fields.powerW, 1050);
      expect(r.fields.voltageV, 220);
      expect(r.fields.manufactureYear, 2022);
      expect(r.confidence, closeTo(0.75, 1e-9));
    });

    test('confidence dạng 0–100 được quy về 0–1', () {
      final r = NameplateResult.fromJson({
        'success': true,
        'nameplate': {'confidence': 86},
      });
      expect(r.confidence, closeTo(0.86, 1e-9));
    });
  });

  group('NameplateComparison', () {
    test('PARTIAL cần lý do, MATCH / UNKNOWN thì không', () {
      expect(NameplateComparison.fromJson({'overall': 'PARTIAL'})!.requiresReason, isTrue);
      expect(NameplateComparison.fromJson({'overall': 'MATCH'})!.requiresReason, isFalse);
      expect(NameplateComparison.fromJson({'overall': 'UNKNOWN'})!.requiresReason, isFalse);
    });

    test('giá trị lạ → unknown, không phải map → null', () {
      final c = NameplateComparison.fromJson({'serial': 'weird', 'overall': null})!;
      expect(c.serial, MatchStatus.unknown);
      expect(c.overall, MatchStatus.unknown);
      expect(NameplateComparison.fromJson(null), isNull);
      expect(NameplateComparison.fromJson('MATCH'), isNull);
    });

    test('forField nhận cả serial và serialNumber', () {
      final c = NameplateComparison.fromJson({'serial': 'MATCH', 'model': 'mismatch'})!;
      expect(c.forField('serial'), MatchStatus.match);
      expect(c.forField('serialNumber'), MatchStatus.match);
      expect(c.forField('model'), MatchStatus.mismatch);
      expect(c.forField('powerW'), MatchStatus.unknown);
    });
  });

  group('JobNameplates / ScanView', () {
    test('đủ 2 tem + scannedAt dạng ms, ISO và Timestamp', () {
      final j = JobNameplates.fromJson({
        'customer': {
          'scanId': 's1',
          'nameplate': {'brand': 'Daikin', 'model': 'FTKB35'},
          'imageUrl': 'u1',
          'scannedAt': 1764730000000,
          'confirmed': true,
          'needsManualReview': false,
          'reviewStatus': 'none',
        },
        'technician': {
          'scanId': 's2',
          'nameplate': {'brand': 'Daikin'},
          'scannedAt': {'_seconds': 1764730100},
          'reviewStatus': 'pending',
        },
        'comparison': {'overall': 'MATCH'},
      });
      expect(j.customer!.fields.model, 'FTKB35');
      expect(j.customer!.confirmed, isTrue);
      expect(j.customer!.scannedAt, DateTime.fromMillisecondsSinceEpoch(1764730000000));
      expect(j.technician!.scannedAt, DateTime.fromMillisecondsSinceEpoch(1764730100000));
      expect(j.technician!.reviewStatus, 'pending');
      expect(j.comparison!.overall, MatchStatus.match);

      final iso = NameplateScanView.fromJson({'scannedAt': '2026-12-03T04:00:00Z'})!;
      expect(iso.scannedAt!.toUtc(), DateTime.utc(2026, 12, 3, 4));
    });

    test('đơn cũ trước Phase 7: scanId/imageUrl null; đơn không tem: rỗng', () {
      final j = JobNameplates.fromJson({
        'customer': {'scanId': null, 'nameplate': {'brand': 'LG'}, 'imageUrl': null, 'reviewStatus': null},
        'technician': null,
        'comparison': null,
      });
      expect(j.customer!.scanId, isNull);
      expect(j.customer!.fields.brand, 'LG');
      expect(j.technician, isNull);
      expect(JobNameplates.fromJson({}).isEmpty, isTrue);
    });
  });

  group('NameplateFields', () {
    test('toJson gửi đủ 7 trường (null = xóa), summary ngắn gọn', () {
      const f = NameplateFields(brand: 'Daikin', model: 'FTKB35XVMV', powerW: 1050);
      expect(f.toJson().keys, hasLength(7));
      expect(f.toJson()['serialNumber'], isNull);
      expect(f.summary, 'Daikin · FTKB35XVMV · 1050W');
      expect(const NameplateFields().isEmpty, isTrue);
      expect(const NameplateFields(brand: 'A'), const NameplateFields(brand: 'A'));
    });
  });

  group('NameplateMessages', () {
    test('mã → câu hiển thị, có chèn số liệu', () {
      expect(NameplateMessages.messageFor('NOT_NAMEPLATE'), contains('chưa phải tem thông số'));
      expect(
        NameplateMessages.messageFor('GEOFENCE_TOO_FAR', details: {'distanceM': 432.6}),
        contains('khoảng 433 m'),
      );
      final reset = DateTime(2026, 12, 4).millisecondsSinceEpoch;
      expect(
        NameplateMessages.messageFor('VISION_QUOTA_EXCEEDED', details: {'resetAt': reset}),
        contains('00:00 ngày 04/12'),
      );
    });

    test('ApiException: mạng, 429/503 không có code, mã lạ dùng câu của server', () {
      expect(NameplateMessages.fromError(ApiException(0, 'x')).code, NameplateMessages.network);
      expect(NameplateMessages.fromError(ApiException(429, 'x')).code, 'VISION_QUOTA_EXCEEDED');
      final unavailable = NameplateMessages.fromError(ApiException(503, 'x'));
      expect(unavailable.code, 'VISION_UNAVAILABLE');
      expect(unavailable.allowManual, isTrue);
      final unknown = NameplateMessages.fromError(ApiException(400, 'Lỗi riêng', code: 'SOMETHING_NEW'));
      expect(unknown.message, 'Lỗi riêng');
      final geo = NameplateMessages.fromError(
        ApiException(422, 'far', code: 'GEOFENCE_TOO_FAR', details: {
          'code': 'GEOFENCE_TOO_FAR',
          'details': {'distanceM': 850},
        }),
      );
      expect(geo.message, contains('850 m'));
    });
  });
}
