// lib/services/contact_service.dart
// ============================================================
// SỐ ĐIỆN THOẠI — Phase 6B: chỉ hiện khi hai bên đang có đơn với nhau.
//
//  - Số của CHÍNH MÌNH lưu ở Firestore `user_private/{uid}` (Rules: chỉ chủ tài khoản và Admin đọc
//    được). Trước đây số nằm trong `users/{uid}` — ai đăng nhập cũng đọc được số của mọi người.
//  - Số của BÊN KIA: hỏi server (GET /api/jobs/:id/contact hoặc GET /api/chat/rooms/:id/contact).
//    Server chỉ trả số từ lúc thợ nhận đơn tới khi hoàn thành, và ghi lại mỗi lần xem.
// ============================================================
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_service.dart';

class ContactResult {
  final String? phone;
  final String? name;
  final String? code;
  final String message;

  const ContactResult._({this.phone, this.name, this.code, this.message = ''});
  factory ContactResult.found(String phone, String? name) => ContactResult._(phone: phone, name: name);
  factory ContactResult.unavailable(String? code, String message) => ContactResult._(code: code, message: message);

  bool get ok => phone != null && phone!.isNotEmpty;
}

class ContactService {
  ContactService({ApiService? api, FirebaseAuth? auth, FirebaseFirestore? db})
      : _api = api ?? ApiService(),
        _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance;

  final ApiService _api;
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  static const String collection = 'user_private';

  /// '0903 123 456' | '+84 903.123.456' | '84903123456' → '0903123456'. Không hợp lệ → null.
  /// Giống hệt phoneLookup.normalizePhone của backend và điều kiện trong Firestore Rules.
  static String? normalizePhone(String? raw) {
    if (raw == null) return null;
    var s = raw.trim().replaceAll(RegExp(r'[\s.\-()]'), '');
    if (s.isEmpty) return null;
    if (s.startsWith('+84')) {
      s = '0${s.substring(3)}';
    } else if (RegExp(r'^84\d{9,10}$').hasMatch(s)) {
      s = '0${s.substring(2)}';
    }
    return RegExp(r'^0\d{9,10}$').hasMatch(s) ? s : null;
  }

  /// Dùng cho `validator:` của TextFormField.
  static String? validatePhone(String? value, {bool required = true}) {
    if (value == null || value.trim().isEmpty) return required ? 'Vui lòng nhập số điện thoại' : null;
    return normalizePhone(value) == null ? 'Số điện thoại không hợp lệ (vd 0912 345 678)' : null;
  }

  /// Số của chính mình. Tài khoản chưa chuyển dữ liệu (Phase 6B) thì lấy tạm số cũ trong users.
  Future<String> getMyPhone() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return '';
    final snap = await _db.collection(collection).doc(uid).get();
    final phone = snap.data()?['phone'];
    if (phone is String && phone.isNotEmpty) return phone;
    final legacy = (await _db.collection('users').doc(uid).get()).data()?['phone'];
    return legacy is String ? legacy : '';
  }

  /// Lưu số của chính mình vào user_private và gỡ bản cũ (nếu còn) khỏi users.
  /// Ném [FormatException] nếu số không hợp lệ.
  Future<String> saveMyPhone(String raw, {String? uid}) async {
    final phone = normalizePhone(raw);
    if (phone == null) throw const FormatException('Số điện thoại không hợp lệ');
    final owner = uid ?? _auth.currentUser?.uid;
    if (owner == null) throw StateError('Chưa đăng nhập');
    await _db.collection(collection).doc(owner).set({
      'phone': phone,
      'phoneValid': true,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    final userRef = _db.collection('users').doc(owner);
    final userSnap = await userRef.get();
    if (userSnap.exists && (userSnap.data() ?? const {}).containsKey('phone')) {
      await userRef.update({'phone': FieldValue.delete()});
    }
    return phone;
  }

  Future<ContactResult> forJob(String jobId) => _fetch('jobs/$jobId/contact');
  Future<ContactResult> forChatRoom(String roomId) => _fetch('chat/rooms/$roomId/contact');

  Future<ContactResult> _fetch(String endpoint) async {
    try {
      final token = await _auth.currentUser?.getIdToken();
      final data = await _api.getWithHeaders(endpoint, headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });
      final phone = data['phone']?.toString() ?? '';
      if (phone.isEmpty) return ContactResult.unavailable('CONTACT_PHONE_MISSING', 'Không lấy được số điện thoại.');
      return ContactResult.found(phone, data['name']?.toString());
    } on ApiException catch (e) {
      return ContactResult.unavailable(e.code, _messageFor(e));
    }
  }

  static String _messageFor(ApiException e) {
    if (e.code != 'CONTACT_NOT_AVAILABLE') return e.message;
    final nested = e.details['details'];
    final reason = (nested is Map ? nested['reason'] : null) ?? e.details['reason'];
    switch (reason) {
      case 'NO_TECHNICIAN':
        return 'Chưa có thợ nhận đơn. Số điện thoại sẽ hiện khi thợ nhận đơn.';
      case 'JOB_NOT_ACTIVE':
        return 'Đơn đã kết thúc nên số điện thoại không còn hiển thị. Cần hỗ trợ, hãy liên hệ CSKH.';
      case 'NO_ACTIVE_JOB':
        return 'Chỉ gọi được khi hai bên đang có đơn với nhau. Hãy nhắn tin trong ứng dụng.';
      default:
        return e.message;
    }
  }

  /// Hỏi số của bên kia rồi mở trình gọi điện; không được thì báo lý do.
  Future<void> callForJob(BuildContext context, String jobId) => _call(context, forJob(jobId));
  Future<void> callForChatRoom(BuildContext context, String roomId) => _call(context, forChatRoom(roomId));

  Future<void> _call(BuildContext context, Future<ContactResult> pending) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await pending;
    if (!result.ok) {
      messenger.showSnackBar(SnackBar(content: Text(result.message), backgroundColor: Colors.orange.shade800));
      return;
    }
    final uri = Uri(scheme: 'tel', path: result.phone);
    final launched = await canLaunchUrl(uri) && await launchUrl(uri);
    if (!launched) {
      messenger.showSnackBar(SnackBar(content: Text('Không mở được trình gọi điện. Số: ${result.phone}')));
    }
  }
}
