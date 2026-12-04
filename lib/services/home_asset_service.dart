// lib/services/home_asset_service.dart
// ============================================================
// TRỤ CỘT 3.1 (phần 2) — Gọi API /api/assets/* ("Tủ đồ Thiết bị Gia
// đình"). Xem homeAssetService.js (backend) cho logic nghiệp vụ đầy đủ.
// [Phase 7] Thông số tem: model, serialNumber, specs, nameplateScanId
// (server điền từ lượt quét, giá trị khách nhập được ưu tiên) và
// GET assets/:id trả thêm nameplateImageUrl.
// ============================================================
import 'package:firebase_auth/firebase_auth.dart';

import '../models/nameplate_models.dart';
import 'api_service.dart';

class HomeAssetService {
  HomeAssetService({ApiService? api, Future<Map<String, String>> Function()? authHeaders})
      : _api = api ?? ApiService(),
        _authHeadersOverride = authHeaders;

  final ApiService _api;
  final Future<Map<String, String>> Function()? _authHeadersOverride;

  Future<Map<String, String>> _authHeaders() async {
    if (_authHeadersOverride != null) return _authHeadersOverride();
    // Đọc FirebaseAuth lúc gọi để test dựng service không cần Firebase.
    final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  /// Danh sách thiết bị của khách + hạn mức hiện tại (theo gói thuê bao).
  Future<({List<Map<String, dynamic>> assets, int limit, String? planName})> listAssets() async {
    final result = await _api.getWithHeaders('assets', headers: await _authHeaders());
    return (
      assets: List<Map<String, dynamic>>.from(result['assets'] ?? []),
      limit: (result['limit'] ?? 3) as int,
      planName: result['planName'] as String?,
    );
  }

  /// Chi tiết 1 thiết bị: thông số tem + `nameplateImageUrl` (link có token).
  Future<Map<String, dynamic>> getAsset(String assetId) async {
    final result = await _api.getWithHeaders('assets/$assetId', headers: await _authHeaders());
    final asset = result['asset'];
    return Map<String, dynamic>.from(asset is Map ? asset : result);
  }

  /// Thêm thiết bị mới vào Tủ đồ. [nameplate] / [nameplateScanId] lấy từ lượt quét tem (nếu có).
  Future<Map<String, dynamic>> createAsset({
    required String name,
    required String deviceType,
    String? brand,
    int? maintenanceIntervalMonths,
    NameplateFields? nameplate,
    String? nameplateScanId,
  }) async {
    try {
      final result = await _api.postWithHeaders(
        'assets',
        {
          ...?nameplate?.toAssetJson(),
          'name': name,
          'deviceType': deviceType,
          if (brand != null && brand.isNotEmpty) 'brand': brand,
          'maintenanceIntervalMonths': ?maintenanceIntervalMonths,
          'nameplateScanId': ?nameplateScanId,
        },
        headers: await _authHeaders(),
      );
      return {'success': true, 'asset': result};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Sửa thông tin thiết bị.
  Future<Map<String, dynamic>> updateAsset(String assetId, Map<String, dynamic> changes) async {
    try {
      await _api.putWithHeaders('assets/$assetId', changes, headers: await _authHeaders());
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Cập nhật thông số từ lượt quét tem mới ("Quét lại tem").
  Future<Map<String, dynamic>> updateNameplate(String assetId, {required NameplateFields fields, String? scanId}) =>
      updateAsset(assetId, {
        ...fields.toAssetJson(),
        'nameplateScanId': ?scanId,
      });

  /// Xoá thiết bị khỏi Tủ đồ.
  Future<Map<String, dynamic>> deleteAsset(String assetId) async {
    try {
      await _api.deleteWithHeaders('assets/$assetId', headers: await _authHeaders());
      return {'success': true};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Chi tiết 1 thiết bị + toàn bộ lịch sử sửa chữa/bảo trì liên quan.
  Future<({Map<String, dynamic> asset, List<Map<String, dynamic>> jobs})> getAssetHistory(String assetId) async {
    final result = await _api.getWithHeaders('assets/$assetId/history', headers: await _authHeaders());
    return (
      asset: Map<String, dynamic>.from(result['asset'] ?? {}),
      jobs: List<Map<String, dynamic>>.from(result['jobs'] ?? []),
    );
  }
}
