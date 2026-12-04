// lib/main.dart
import 'dart:io';

import 'package:appthuetho/controllers/auth_controller.dart';
import 'package:appthuetho/data/csv_knowledge_base.dart';
import 'package:appthuetho/services/notification_service.dart';
import 'package:appthuetho/services/api_service.dart';
import 'package:appthuetho/services/app_check_service.dart';
import 'package:appthuetho/views/auth/forgot_password_screen.dart';
import 'package:appthuetho/views/auth/register_screen.dart';
import 'package:appthuetho/views/customer/customer_main_screen.dart';
import 'package:appthuetho/views/order_tracking_screen.dart';
import 'package:appthuetho/views/provider/provider_main_screen.dart';
import 'package:appthuetho/views/splash_screen.dart';
import 'package:appthuetho/config/app_config.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // ✅ Import thư viện quản lý hướng màn hình
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'controllers/customer_controller.dart';
import 'controllers/provider_controller.dart';
import 'views/auth/login_screen.dart';
import 'providers/cart_provider.dart';

void _setupErrorDisplay() {
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Container(
      color: Colors.white,
      alignment: Alignment.topLeft,
      padding: const EdgeInsets.all(12),
      child: SingleChildScrollView(
        child: Text(
          '⚠️ LỖI HIỂN THỊ (chụp ảnh này gửi cho lập trình viên):\n\n'
              '${details.exceptionAsString()}',
          style: const TextStyle(
              color: Colors.red, fontSize: 11, fontFamily: 'monospace'),
        ),
      ),
    );
  };
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ✅ Cố định giao diện chỉ hiển thị chiều dọc (tránh vỡ layout)
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  _setupErrorDisplay();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Kiểm thử với Firebase Emulator (dữ liệu từ `npm run seed:demo` của backend):
  //   flutter run --dart-define=USE_FIREBASE_EMULATOR=true
  // Phải gọi TRƯỚC mọi thao tác Firestore/Auth.
  if (AppConfig.useFirebaseEmulator) {
    final host = AppConfig.firebaseEmulatorHost.isNotEmpty
        ? AppConfig.firebaseEmulatorHost
        : (Platform.isAndroid ? '10.0.2.2' : 'localhost');
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    debugPrint('🧪 Đang dùng Firebase Emulator tại $host (Firestore :8080, Auth :9099)');
  }

  // [6B] Firebase App Check: mọi request tới backend kèm token chứng thực app thật (ApiService tự gắn).
  await AppCheckService.activate();

  // ✅ Nạp địa chỉ backend đã cấu hình
  await ApiService.init();

  // ✅ Khởi tạo thông báo
  await NotificationService.init();

  // Preload dữ liệu nền (CSV cục bộ cho trợ lý). Bản sao Firestore "Knowledge_Base" do backend nạp
  // (`npm run seed:demo`) — Rules chỉ cho Admin ghi collection này nên app không tự ghi nữa.
  CsvKnowledgeBase.loadData();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthController()),
        ChangeNotifierProvider(create: (_) => CustomerController()),
        ChangeNotifierProvider(create: (_) => ProviderController()),
        ChangeNotifierProvider(create: (_) => CartProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'App Thuê Thợ',
      navigatorKey: appNavigatorKey, // mở màn hình khi bấm thông báo (NotificationService)
      debugShowCheckedModeBanner: false,
      // Giới hạn cỡ chữ hệ thống: máy đặt "chữ rất lớn" không làm vỡ bố cục (sọc vàng đen).
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: child ?? const SizedBox.shrink(),
      ),
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFF00AEEF),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00AEEF),
          secondary: const Color(0xFFFF9500),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: Colors.grey[50],
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF00AEEF),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF00AEEF),
            foregroundColor: Colors.white,
            // Lề ngang gọn hơn mặc định (24) để nhãn dài vừa nút trên màn hình hẹp.
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
        ),
      ),
      initialRoute: '/',
      routes: {
        '/': (context) => const SplashScreen(),
        '/login': (context) => const LoginScreen(),
        '/register': (context) => const RegisterScreen(),
        '/forgot-password': (context) => const ForgotPasswordScreen(),
        '/customer-home': (context) => const CustomerMainScreen(),
        '/provider-home': (context) => const ProviderMainScreen(),
      },
      onGenerateRoute: (settings) {
        if (settings.name == '/order-tracking') {
          final args = settings.arguments as Map<String, dynamic>? ?? {};
          return MaterialPageRoute(
            builder: (_) => OrderTrackingScreen(
              jobId: args['jobId'] as String? ?? '',
              isProvider: args['isProvider'] as bool? ?? false,
            ),
          );
        }
        return null;
      },
    );
  }
}