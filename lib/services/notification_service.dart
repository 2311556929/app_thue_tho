// lib/services/notification_service.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// Thông báo do BACKEND tạo (notifyService.js): server luôn ghi notifications/{uid}/items TRƯỚC rồi mới
// bắn FCM. Vì vậy app chỉ HIỂN THỊ và ĐIỀU HƯỚNG, không ghi lại vào Firestore (tránh thông báo trùng).
// Khi app chạy nền/tắt, hệ điều hành tự hiện push (payload có `notification`), không cần background handler.

/// Navigator gốc của app — để mở màn hình từ thông báo mà không cần BuildContext.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

// ─────────────────────────────────────────────────────────────
class NotificationService {
  static final _fcm = FirebaseMessaging.instance;
  static final _local = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static Map<String, dynamic>? _pendingTap;

  static Future<void> init() async {
    if (_initialized) return;

    // 1. Xin quyền thông báo
    final settings = await _fcm.requestPermission(
      alert: true, badge: true, sound: true,
    );
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;

    // 2. Cấu hình local notification (popup khi app mở)
    await _setupLocalNotifications();

    // 3. Nhận message khi app đang FOREGROUND
    FirebaseMessaging.onMessage.listen((msg) async {
      // Hiện popup hệ thống
      await _showLocal(
        title: msg.notification?.title ?? 'Thông báo mới',
        body: msg.notification?.body ?? '',
        payload: jsonEncode(msg.data),
      );
    });

    // 4. Tap vào notification khi app BACKGROUND → foreground
    FirebaseMessaging.onMessageOpenedApp.listen((msg) => _openFromData(msg.data));

    // 5. Tap khi app bị TẮT hoàn toàn: chờ màn hình chính sẵn sàng (xem handlePendingTap)
    final initial = await _fcm.getInitialMessage();
    if (initial != null) _pendingTap = Map<String, dynamic>.from(initial.data);

    // 6. Đăng ký FCM token ngay nếu đã login
    await _refreshToken();

    // Auto-refresh token sau khi login/logout
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) _refreshToken();
    });

    _fcm.onTokenRefresh.listen((token) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) _saveToken(uid, token);
    });

    _initialized = true;
    print('✅ NotificationService ready');
  }

  /// Gọi ngay sau khi đăng nhập thành công
  static Future<void> onUserLoggedIn() => _refreshToken();

  // ── Private helpers ──────────────────────────────────────
  static Future<void> _refreshToken() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final token = await _fcm.getToken();
      if (token != null) await _saveToken(user.uid, token);
    } catch (e) {
      print('⚠️ FCM token: $e');
    }
  }

  static Future<void> _saveToken(String uid, String token) async {
    await FirebaseFirestore.instance.collection('users').doc(uid).set(
      {'fcmToken': token, 'fcmUpdatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
  }

  /// Gọi từ màn hình chính (khách/thợ) sau khung hình đầu: mở thông báo đã bấm lúc app còn tắt.
  /// Không mở ngay trong init() vì SplashScreen sẽ thay thế (pushReplacement) màn hình vừa mở.
  static void handlePendingTap() {
    final data = _pendingTap;
    _pendingTap = null;
    if (data != null) _openFromData(data);
  }

  /// Thông báo gắn với đơn → mở màn theo dõi đơn (thợ hay khách tùy vai trò của tài khoản).
  static Future<void> _openFromData(Map<String, dynamic> data) async {
    final jobId = (data['jobId'] ?? '').toString();
    final nav = appNavigatorKey.currentState;
    if (jobId.isEmpty || nav == null) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    var isProvider = false;
    try {
      final user = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      isProvider = const ['provider', 'tho', 'technician'].contains(user.data()?['role']);
    } catch (_) {}
    nav.pushNamed('/order-tracking', arguments: {'jobId': jobId, 'isProvider': isProvider});
  }

  static Future<void> _setupLocalNotifications() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _local.initialize(
      const InitializationSettings(android: android, iOS: ios),
      // Bấm popup hiện lúc app đang mở: payload là msg.data (JSON).
      onDidReceiveNotificationResponse: (resp) {
        final payload = resp.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          _openFromData(Map<String, dynamic>.from(jsonDecode(payload) as Map));
        } catch (_) {}
      },
    );

    // Android 8+ cần channel
    await _local
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
      'high_importance_channel',
      'Thông báo App Thuê Thợ',
      description: 'Đơn hàng và cập nhật trạng thái',
      importance: Importance.high,
      playSound: true,
    ));
  }

  static Future<void> _showLocal({
    required String title,
    required String body,
    String? payload,
  }) async {
    await _local.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'high_importance_channel',
          'Thông báo App Thuê Thợ',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          color: Color(0xFF00AEEF),
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: payload,
    );
  }
}
