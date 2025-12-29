import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:limitlesstrading/home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _obscure = true;
  bool _loading = false;

  // أنيميشنات
  late final AnimationController _marketCtrl;  // خلفية الشموع
  late final AnimationController _bgPulseCtrl; // نبض خفيف للخلفية
  late final AnimationController _tickerCtrl;  // شريط الأسعار

  static const _primary = Color(0xFF6A0DAD);

  @override
  void initState() {
    super.initState();
    _marketCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800))..repeat();
    _bgPulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat(reverse: true);
    _tickerCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();
  }

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    _marketCtrl.dispose();
    _bgPulseCtrl.dispose();
    _tickerCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _email.text.trim(),
        password: _pass.text.trim(),
      );
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen()));
    } on FirebaseAuthException catch (e) {
      _toast(e.message ?? "حدث خطأ أثناء تسجيل الدخول");
    } catch (_)
    {
      _toast("حدث خطأ غير متوقع");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forgotPassword() async {
    final c = TextEditingController(text: _email.text.trim());
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("إعادة تعيين كلمة السر"),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: "البريد الإلكتروني",
            hintText: "example@mail.com",
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("إلغاء")),
          ElevatedButton(
            onPressed: () async {
              final email = c.text.trim();
              if (email.isEmpty) {
                _toast("من فضلك أدخل البريد الإلكتروني");
                return;
              }
              try {
                await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
                if (context.mounted) {
                  Navigator.pop(context);
                  _toast("تم إرسال رابط إعادة التعيين إلى بريدك");
                }
              } on FirebaseAuthException catch (e) {
                _toast(e.message ?? "تعذّر إرسال الرابط");
              }
            },
            child: const Text("إرسال"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 900;

    // نبضة خفيفة للألوان
    final pulse = Curves.easeInOut.transform(_bgPulseCtrl.value);
    final gradTop = Color.lerp(const Color(0xFF8D35E7), const Color(0xFF7D28E0), pulse)!;
    final gradMid = Color.lerp(const Color(0xFF6A0DAD), const Color(0xFF5B0F96), pulse)!;

    return Scaffold(
      body: Stack(
        children: [
          // خلفية جريدينت (مع نبض)
          AnimatedBuilder(
            animation: _bgPulseCtrl,
            builder: (context, _) {
              return Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [gradTop, gradMid, const Color(0xFFFFFFFF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              );
            },
          ),

          // طبقة سوق: Grid + شموع + ترند (خفيفة الأوباسيتي)
          IgnorePointer(
            ignoring: true,
            child: AnimatedBuilder(
              animation: _marketCtrl,
              builder: (context, _) => CustomPaint(
                painter: _MarketBackgroundPainter(progress: _marketCtrl.value),
                size: Size.infinite,
              ),
            ),
          ),

          // دوائر زخرفية شفافة (مع Scale بسيط)
          Positioned(
            top: -60,
            right: -40,
            child: AnimatedBuilder(
              animation: _bgPulseCtrl,
              builder: (context, _) => Transform.scale(
                scale: 0.95 + 0.1 * pulse,
                child: _blurCircle(160),
              ),
            ),
          ),
          Positioned(
            bottom: -50,
            left: -30,
            child: AnimatedBuilder(
              animation: _bgPulseCtrl,
              builder: (context, _) => Transform.scale(
                scale: 1.0 - 0.06 * pulse,
                child: _blurCircle(120),
              ),
            ),
          ),

          // المحتوى
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isWide) Expanded(child: _BrandSide()),

                    // الكارت الزجاجي + الفورم
                    Expanded(
                      child: _GlassCard(
                        child: Form(
                          key: _formKey,
                          child: AutofillGroup(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 8),
                                const Text(
                                  "تسجيل الدخول",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  "ادخل بريدك وكلمة السر للوصول إلى Limitless",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.black54),
                                ),
                                const SizedBox(height: 22),

                                // Email
                                TextFormField(
                                  controller: _email,
                                  autofillHints: const [AutofillHints.username, AutofillHints.email],
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: _inputDecoration(
                                    label: "البريد الإلكتروني",
                                    hint: "name@example.com",
                                    icon: Icons.alternate_email_rounded,
                                  ),
                                  validator: (v) {
                                    final val = (v ?? '').trim();
                                    if (val.isEmpty) return "البريد الإلكتروني مطلوب";
                                    if (!val.contains("@") || !val.contains(".")) return "صيغة بريد غير صحيحة";
                                    return null;
                                  },
                                  onFieldSubmitted: (_) => _login(),
                                ),
                                const SizedBox(height: 14),

                                // Password
                                TextFormField(
                                  controller: _pass,
                                  autofillHints: const [AutofillHints.password],
                                  obscureText: _obscure,
                                  decoration: _inputDecoration(
                                    label: "كلمة السر",
                                    hint: "••••••••",
                                    icon: Icons.lock_outline_rounded,
                                    suffix: IconButton(
                                      onPressed: () => setState(() => _obscure = !_obscure),
                                      icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                                    ),
                                  ),
                                  validator: (v) {
                                    final val = (v ?? '');
                                    if (val.isEmpty) return "كلمة السر مطلوبة";
                                    if (val.length < 6) return "كلمة السر يجب ألا تقل عن 6 أحرف";
                                    return null;
                                  },
                                  onFieldSubmitted: (_) => _login(),
                                ),
                                const SizedBox(height: 10),

                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    onPressed: _forgotPassword,
                                    child: const Text("نسيت كلمة السر؟"),
                                  ),
                                ),
                                const SizedBox(height: 8),

                                // زر الدخول
                                SizedBox(
                                  height: 48,
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _primary,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    onPressed: _loading ? null : _login,
                                    child: _loading
                                        ? const SizedBox(
                                      height: 22, width: 22,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                                    )
                                        : const Text("تسجيل الدخول", style: TextStyle(fontWeight: FontWeight.bold)),
                                  ),
                                ),

                                const SizedBox(height: 6),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // شريط أسعار سفلي (Ticker) — تم إصلاح الـOverflow
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(
                height: 34,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedBuilder(
                    animation: _tickerCtrl,
                    builder: (_, __) => _TickerStrip(progress: _tickerCtrl.value),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white.withOpacity(.85),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.black12.withOpacity(.08)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.black12.withOpacity(.08)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _primary, width: 1.2),
      ),
    );
  }

  // دائرة شفافة (زخرفة)
  Widget _blurCircle(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withOpacity(.15),
      ),
    );
  }
}

/* ===================== رسومات السوق الخلفية ===================== */
class _MarketBackgroundPainter extends CustomPainter {
  final double progress;
  _MarketBackgroundPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    // Grid خفيف
    final grid = Paint()..color = Colors.white.withOpacity(0.12)..strokeWidth = 1;
    final rows = 12;
    for (int i = 0; i <= rows; i++) {
      final y = size.height * i / rows;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // شموع متحركة (دخلة من اليمين)
    final bodyW = 10.0;
    final gap = 10.0;
    final visible = (size.width / (bodyW + gap)).floor() + 4;
    final t = progress; // 0..1
    final cols = [Colors.red.shade600.withOpacity(0.25), Colors.green.shade700.withOpacity(0.25)];

    for (int i = 0; i < visible; i++) {
      final ix = (i + (t * visible)).toInt();
      final x = size.width - i * (bodyW + gap);
      final up = ix % 2 == 0;
      final color = cols[up ? 1 : 0];
      final bodyH = 20 + (ix % 7) * 18.0;
      final baseY = size.height * 0.55 + math.sin(ix * 0.6) * 20;
      final top = up ? baseY - bodyH : baseY;

      final wickPaint = Paint()..color = color..strokeWidth = 2;
      final bodyPaint = Paint()..color = color;

      // wick
      canvas.drawLine(Offset(x + bodyW/2, top - 12), Offset(x + bodyW/2, top + bodyH + 12), wickPaint);
      // body
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, top, bodyW, bodyH), const Radius.circular(3));
      canvas.drawRRect(r, bodyPaint);
    }

    // ترند بنفسجي خفيف
    final line = Path();
    final lp = Paint()
      ..color = const Color(0xFF6A00FF).withOpacity(0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (int i = 0; i <= 60; i++) {
      final xx = size.width * (i / 60);
      final yy = size.height * (0.65 - 0.18 * math.sin(i * 0.35 + t * 6.283) - i / 300);
      if (i == 0) {
        line.moveTo(xx, yy);
      } else {
        line.lineTo(xx, yy);
      }
    }
    canvas.drawPath(line, lp);
  }

  @override
  bool shouldRepaint(covariant _MarketBackgroundPainter old) => old.progress != progress;
}

/* ===================== Ticker شريط الأسعار — نسخة ثابتة بلا Overflow ===================== */
class _TickerStrip extends StatelessWidget {
  final double progress; // 0..1
  const _TickerStrip({required this.progress});

  static const items = [
    ("BTC/USDT", "+1.24%"),
    ("EUR/USD", "+0.32%"),
    ("GOLD", "-0.18%"),
    ("NAS100", "+0.87%"),
    ("AAPL", "+0.42%"),
    ("TSLA", "-0.36%"),
    ("ETH/USDT", "+2.10%"),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, c) {
        final w = c.maxWidth;
        // حركة متصلة (لوب) مبنية على عرض الحاوية
        final dx = - (progress * w) % w;

        return Container(
          color: Colors.white.withOpacity(0.85),
          child: ClipRect( // قص أي جزء خارج الإطار
            child: Stack(
              children: [
                _movingRow(left: dx, width: w),
                _movingRow(left: dx + w, width: w), // نسخة للّوب السلس
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _movingRow({required double left, required double width}) {
    // نخلي المحتوى LTR فقط داخل التيكر عشان RTL ما يعكسش الترتيب
    return Positioned(
      left: left,
      top: 0,
      bottom: 0,
      child: SizedBox(
        width: width,
        height: double.infinity,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            minWidth: width,
            maxWidth: double.infinity, // اسمح للـRow يتمد بلا حدّ
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (_) => _itemsRow()) // كرر العناصر علشان صف طويل سلس
                  .expand((w) => [w, const SizedBox(width: 24)])
                  .toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _itemsRow() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: items.map((e) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: _TickerChip(name: e.$1, change: e.$2),
      )).toList(),
    );
  }
}

class _TickerChip extends StatelessWidget {
  final String name;
  final String change;
  const _TickerChip({required this.name, required this.change});

  @override
  Widget build(BuildContext context) {
    final isUp = change.startsWith('+');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: (isUp ? Colors.green : Colors.red).withOpacity(0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            change,
            style: TextStyle(
              color: isUp ? const Color(0xFF0A7A2A) : Colors.red.shade700,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/* ===================== GlassCard و BrandSide ===================== */
class _GlassCard extends StatelessWidget {
  final Widget child;
  const _GlassCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 320),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.25),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(.4), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.08),
            blurRadius: 30,
            spreadRadius: 2,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _BrandSide extends StatelessWidget {
  static const _primary = Color(0xFF6A0DAD);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Container(
        height: 460,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
            colors: [Color(0xFF7B24D8), Color(0xFF6A0DAD)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(.12), blurRadius: 22, offset: Offset(0, 12))],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -30,
              top: -30,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(.08),
                ),
              ),
            ),
            Positioned(
              left: -20,
              bottom: -25,
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(.08),
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(26),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Text(
                      "Limitless",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    SizedBox(height: 10),
                    Text(
                      "تعلم • توصيات • تداول مباشر",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                    SizedBox(height: 18),
                    Text(
                      "صمّمنا لك تجربة دخول نظيفة وسريعة بلمسة بنفسجية أنيقة.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            )
          ],
        ),
      ),
    );
  }
}
