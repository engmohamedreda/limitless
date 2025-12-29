import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:limitlesstrading/home_screen.dart';
import 'package:limitlesstrading/onboarding_screen.dart';


class LimitlessApp extends StatelessWidget {
  const LimitlessApp({super.key});

  static const primary = Color(0xFF824773);
  static const background = Colors.white;

  @override
  Widget build(BuildContext context) {
    final baseTheme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: primary),
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        shape: CircleBorder(),
      ),
      textTheme: GoogleFonts.cairoTextTheme(),
      useMaterial3: true,
    );

    return MaterialApp(
      title: 'Limitless',
      debugShowCheckedModeBanner: false,
      theme: baseTheme,
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (snap.hasData) return const HomeScreen();
          return const OnboardingScreen();
        },
      ),
    );
  }
}
