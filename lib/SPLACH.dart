import 'dart:math' as math;
import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _intro;   // دخول من اليمين
  late final AnimationController _pulse;   // نبض/زووم
  late final AnimationController _shimmer; // شيمر
  late final AnimationController _parts;   // بارتيكلز

  @override
  void initState() {
    super.initState();
    _intro  = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
    _pulse  = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700))..repeat(reverse: true);
    _shimmer= AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();
    _parts  = AnimationController(vsync: this, duration: const Duration(milliseconds: 3300))..repeat();

    // بعد ثانية → Onboarding
    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed('/onboarding');
    });
  }

  @override
  void dispose() {
    _intro.dispose(); _pulse.dispose(); _shimmer.dispose(); _parts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final imgW = (w * 0.75).clamp(240.0, 520.0); // حجم الصورة
    final imgH = imgW / 2 + 60; // لأن تصميمك بانورامي

    final slide = Tween<Offset>(begin: const Offset(1.1, 0), end: Offset.zero)
        .chain(CurveTween(curve: Curves.elasticOut))
        .animate(_intro);
    final scale = Tween<double>(begin: .985, end: 1.015)
        .chain(CurveTween(curve: Curves.easeInOut))
        .animate(_pulse);

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // بارتيكلز خفيفة حوالين الصورة
            AnimatedBuilder(
              animation: _parts,
              builder: (_, __) => CustomPaint(
                painter: _Particles(progress: _parts.value),
              ),
            ),
            // الصورة بأنيميشن
            Center(
              child: SlideTransition(
                position: slide,
                child: Transform.scale(
                  scale: scale.value,
                  child: _Shimmer(
                    v: _shimmer.value,
                    child: Container(
                      width: imgW, height: imgH,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF6A00FF).withOpacity(.16 + .10 * _pulse.value),
                            blurRadius: 26 + 10 * _pulse.value,
                            spreadRadius: 2 + 1 * _pulse.value,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset(
                          'assets/images/logo.png', // ← صورة التصميم اللي بعتّها
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Shimmer extends StatelessWidget {
  final double v; final Widget child;
  const _Shimmer({required this.v, required this.child});
  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (rect) {
        final dx = rect.width * (v * 1.2 - 0.1);
        return const LinearGradient(
          begin: Alignment.centerLeft, end: Alignment.centerRight,
          colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
          stops: [0.35, 0.48, 0.52, 0.65],
        ).createShader(Rect.fromLTWH(dx, 0, rect.width, rect.height));
      },
      blendMode: BlendMode.srcATop,
      child: child,
    );
  }
}

class _Particles extends CustomPainter {
  final double progress; const _Particles({required this.progress});
  @override
  void paint(Canvas c, Size s) {
    final rnd = math.Random(42);
    final p1 = Paint()..color = const Color(0xFF6A00FF).withOpacity(.18);
    final p2 = Paint()..color = Colors.black.withOpacity(.10);
    for (int i = 0; i < 80; i++) {
      final seed = i * 7919; final r1 = math.Random(seed); final r2 = math.Random(seed + 7);
      final bx = s.width  * (0.5 + (r1.nextDouble() - .5) * .36);
      final by = s.height * (0.5 + (r2.nextDouble() - .5) * .36);
      final ang = progress * 6.283 + i * .11;
      final rad = 16 + 22 * r1.nextDouble();
      final x = bx + math.cos(ang) * rad;
      final y = by + math.sin(ang) * rad * .7;
      final size = 1.8 + 3.2 * r2.nextDouble();
      c.drawCircle(Offset(x, y), size, i.isEven ? p1 : p2);
    }
  }
  @override
  bool shouldRepaint(covariant _Particles o) => o.progress != progress;
}
