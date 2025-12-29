import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import 'package:limitlesstrading/firebase_options.dart';
import 'package:limitlesstrading/SPLACH.dart';            // SplashScreen
import 'package:limitlesstrading/onboarding_screen.dart';
import 'package:limitlesstrading/login.dart';
import 'package:limitlesstrading/home_screen.dart';       // أضف الملف لو مش مضاف
import 'package:limitlesstrading/settings_page.dart';     // فيه AppTheme

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 🔹 Firebase init
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // 🔹 تحميل الثيم المحفوظ
  await AppTheme.init();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // نقرأ الثيم من AppTheme.mode ونطبّقه فورًا
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.mode,
      builder: (_, mode, __) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,

          // 🔹 ثيم فاتح/غامق + seed موحّد
          theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF6A0DAD),
            brightness: Brightness.light,
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF6A0DAD),
            brightness: Brightness.dark,
          ),
          themeMode: mode,

          // 🔹 مسارات التطبيق
          initialRoute: '/',
          routes: {
            '/':            (_) => const SplashScreen(),
            '/onboarding':  (_) => const OnboardingScreen(),
            '/login':       (_) => const LoginScreen(),
            '/home':        (_) => const HomeScreen(),
          },

          // 🔹 فرض RTL للتطبيق كله
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        );
      },
    );
  }
}
