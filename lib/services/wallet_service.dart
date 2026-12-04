// lib/services/wallet_service.dart
// ============================================================
// Gọi API Ví tiền (/api/wallet/*) trên backend — dùng CHUNG cho
// cả khách hàng lẫn thợ. Backend là nơi DUY NHẤT ghi số dư (xem
// src/services/walletService.js), Flutter chỉ đọc/hiển thị và gọi
// nạp tiền mô phỏng, không tự ý cộng/trừ ví ở phía client nữa.
// ============================================================
import 'package:firebase_auth/firebase_auth.dart';
import 'api_service.dart';

class WalletTransaction {
  final String id;
  final String type;
  final double amount;
  final String? jobId;
  final String description;
  final double? balanceAfter;
  final DateTime? createdAt;

  WalletTransaction({
    required this.id,
    required this.type,
    required this.amount,
    this.jobId,
    required this.description,
    this.balanceAfter,
    this.createdAt,
  });

  factory WalletTransaction.fromJson(Map<String, dynamic> json) {
    DateTime? created;
    final rawCreatedAt = json['createdAt'];
    if (rawCreatedAt is String) {
      created = DateTime.tryParse(rawCreatedAt);
    }
    return WalletTransaction(
      id: json['id'] ?? '',
      type: json['type'] ?? '',
      amount: (json['amount'] ?? 0).toDouble(),
      jobId: json['jobId'],
      description: json['description'] ?? '',
      balanceAfter: json['balanceAfter'] != null ? (json['balanceAfter'] as num).toDouble() : null,
      createdAt: created,
    );
  }

  /// true nếu giao dịch này CỘNG tiền vào ví, false nếu TRỪ tiền
  bool get isCredit => const {
        'earning',
        'deposit_refund',
        'deposit_forfeit_in',
        'topup',
      }.contains(type);
}

class WalletService {
  final ApiService _api = ApiService();

  Future<Map<String, String>> _authHeaders() async {
    final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  Future<double> getBalance() async {
    try {
      final result = await _api.getWithHeaders('wallet/balance', headers: await _authHeaders());
      return (result['balance'] ?? 0).toDouble();
    } catch (e) {
      print('Lỗi getBalance: $e');
      return 0;
    }
  }

  Future<List<WalletTransaction>> getTransactions({int limit = 50}) async {
    try {
      final headers = await _authHeaders();
      final response = await _api.getRawWithHeaders('wallet/transactions?limit=$limit', headers: headers);
      return response.map((e) => WalletTransaction.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      print('Lỗi getTransactions: $e');
      return [];
    }
  }

  // ── NẠP VÍ QUA CỔNG THANH TOÁN (VNPAY / MoMo) — Phase 6B ──

  /// Cổng đang bật trên máy chủ + hạn mức. { providers: ['VNPAY','MOMO'], minAmount, maxAmount }
  Future<Map<String, dynamic>> getTopupProviders() async {
    return _api.getWithHeaders('payments/providers', headers: await _authHeaders());
  }

  /// Tạo đơn nạp: { orderId, payUrl, deeplink?, expiresAt, … }. Ném ApiException nếu lỗi
  /// (INVALID_TOPUP_AMOUNT, PAYMENT_PROVIDER_DISABLED, TOO_MANY_PENDING_TOPUPS, PAYMENT_GATEWAY_ERROR).
  Future<Map<String, dynamic>> createGatewayTopup({required String provider, required int amount}) async {
    return _api.postWithHeaders(
      'payments/topups',
      {'provider': provider, 'amount': amount},
      headers: await _authHeaders(),
    );
  }

  /// Trạng thái đơn nạp: PENDING | PAID | FAILED.
  Future<Map<String, dynamic>> getTopupOrder(String orderId) async {
    return _api.getWithHeaders('payments/topups/$orderId', headers: await _authHeaders());
  }

  /// Nạp tiền MÔ PHỎNG (demo/khóa luận) — không qua cổng thanh toán thật.
  /// Chỉ chạy khi backend bật ALLOW_SIMULATED_TOPUP=true (không bao giờ ở production).
  Future<Map<String, dynamic>> topup(double amount) async {
    try {
      final result = await _api.postWithHeaders(
        'wallet/topup',
        {'amount': amount, 'description': 'Nạp tiền vào ví (mô phỏng)'},
        headers: await _authHeaders(),
      );
      return {'success': true, 'balance': (result['balance'] ?? 0).toDouble()};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  // ── MÔ PHỎNG BLOCKCHAIN — xem backend/src/services/blockchainService.js ──

  /// Lấy chuỗi hash các giao dịch của CHÍNH mình.
  /// Thợ gửi yêu cầu rút tiền: SERVER trừ ví + ghi sổ cái, Admin chuyển khoản rồi duyệt.
  /// Trả { success, message, code, data }. Lỗi thường gặp: BELOW_MIN_WITHDRAWAL, DAILY_LIMIT_EXCEEDED,
  /// WITHDRAWAL_PENDING_EXISTS, INSUFFICIENT_BALANCE, TECHNICIAN_NOT_APPROVED, INVALID_BANK_ACCOUNT.
  Future<Map<String, dynamic>> requestWithdrawal({
    required int amount,
    required String bankName,
    required String accountNumber,
    required String accountHolder,
    String? note,
  }) async {
    try {
      final result = await _api.postWithHeaders(
        'wallet/withdrawals',
        {
          'amount': amount,
          'bank': {'bankName': bankName, 'accountNumber': accountNumber, 'accountHolder': accountHolder},
          if (note != null && note.isNotEmpty) 'note': note,
        },
        headers: await _authHeaders(),
      );
      return {'success': true, 'data': result};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message, 'code': e.code, 'data': e.details};
    } catch (_) {
      return {'success': false, 'message': 'Không kết nối được máy chủ, vui lòng thử lại'};
    }
  }

  /// Danh sách yêu cầu rút tiền của chính thợ (số tài khoản đã che). Mỗi phần tử:
  /// { id, amount, status: PENDING|PAID|REJECTED, bank: {bankName, accountHolder, accountMasked}, rejectReason, createdAt }
  Future<List<Map<String, dynamic>>> getWithdrawals({int limit = 20}) async {
    try {
      final list = await _api.getRawWithHeaders('wallet/withdrawals?limit=$limit', headers: await _authHeaders());
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      print('Lỗi lấy yêu cầu rút tiền: $e');
      return [];
    }
  }

  Future<BlockchainResult?> getBlockchain() async {
    try {
      final result = await _api.getWithHeaders('wallet/blockchain', headers: await _authHeaders());
      return BlockchainResult.fromJson(result);
    } catch (e) {
      print('Lỗi getBlockchain: $e');
      return null;
    }
  }

  /// Niêm phong chuỗi hiện tại (chốt mốc để đối chiếu sau này).
  Future<Map<String, dynamic>> sealBlockchain() async {
    try {
      final result = await _api.postWithHeaders('wallet/blockchain/seal', {}, headers: await _authHeaders());
      return {'success': true, ...result};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Có lỗi xảy ra, vui lòng thử lại'};
    }
  }

  /// Xác thực chuỗi hiện tại so với bản đã niêm phong gần nhất.
  Future<Map<String, dynamic>?> verifyBlockchain() async {
    try {
      return await _api.getWithHeaders('wallet/blockchain/verify', headers: await _authHeaders());
    } catch (e) {
      print('Lỗi verifyBlockchain: $e');
      return null;
    }
  }
}

/// Một "khối" trong chuỗi hash mô phỏng — tương ứng 1 giao dịch ví đã
/// được băm nối với khối liền trước.
class BlockchainBlock {
  final String id;
  final String type;
  final double amount;
  final String description;
  final String prevHash;
  final String hash;
  final DateTime? createdAt;

  BlockchainBlock({
    required this.id,
    required this.type,
    required this.amount,
    required this.description,
    required this.prevHash,
    required this.hash,
    this.createdAt,
  });

  factory BlockchainBlock.fromJson(Map<String, dynamic> json) {
    DateTime? created;
    final raw = json['createdAt'];
    if (raw is String) created = DateTime.tryParse(raw);
    return BlockchainBlock(
      id: json['id'] ?? '',
      type: json['type'] ?? '',
      amount: (json['amount'] ?? 0).toDouble(),
      description: json['description'] ?? '',
      prevHash: json['prevHash'] ?? '',
      hash: json['hash'] ?? '',
      createdAt: created,
    );
  }
}

class BlockchainResult {
  final List<BlockchainBlock> chain;
  final String finalHash;
  final int count;

  BlockchainResult({required this.chain, required this.finalHash, required this.count});

  factory BlockchainResult.fromJson(Map<String, dynamic> json) {
    final rawChain = (json['chain'] as List<dynamic>? ?? []);
    return BlockchainResult(
      chain: rawChain.map((e) => BlockchainBlock.fromJson(e as Map<String, dynamic>)).toList(),
      finalHash: json['finalHash'] ?? '',
      count: json['count'] ?? 0,
    );
  }
}
