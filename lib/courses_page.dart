// lib/courses_single_page.dart
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:screen_protector/screen_protector.dart';
const kPrimary = Color(0xFF6A0DAD);
const kBg = Color(0xFFF8F6FF);
const kTileBg = Color(0xFFF7F1FF);
const kCard = Colors.white;

String randomCover(String seed, {int w = 1200, int h = 700}) =>
    'https://pocketoption.com/blog/wp-content/uploads/2025/04/1742026030961-373490650-8.webp';

class CoursesPage extends StatefulWidget {
  const CoursesPage({super.key});
  @override
  State<CoursesPage> createState() => _CoursesPageState();
}

class _CoursesPageState extends State<CoursesPage>
    with SingleTickerProviderStateMixin {


  final _search = TextEditingController();
  String _query = '';
  String _selectedCategory = '';
  String _sortKey = 'order'; // order | recent | alpha | lectures

  late final AnimationController _headerPulse;

  @override
  void initState() {
    super.initState();
    _headerPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);
  }


  @override
  void dispose() {
    _headerPulse.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final coursesRef = FirebaseFirestore.instance
        .collection('courses')
        .orderBy('order', descending: false);

    return Scaffold(
      backgroundColor: kBg,
      extendBodyBehindAppBar: true,
      body: Column(
        children: [
          _FancyHeader(
            controller: _headerPulse,
            search: _search,
            onSearchChanged: (v) => setState(() => _query = v.trim()),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: coursesRef.snapshots(),
              builder: (context, s) {
                if (s.connectionState == ConnectionState.waiting) {
                  return const _ShimmerGrid();
                }
                if (s.hasError) {
                  return Center(
                    child: Text("حدث خطأ: ${s.error}",
                        style: const TextStyle(color: Colors.red)),
                  );
                }

                final docs = s.data?.docs ?? [];
                final categories = docs
                    .map((d) => (d.data()['category'] ?? '').toString().trim())
                    .where((c) => c.isNotEmpty)
                    .toSet()
                    .toList()
                  ..sort();

                // Filter
                final filtered = docs.where((d) {
                  final data = d.data();
                  final title = (data['title'] ?? '') as String;
                  final cat = ((data['category'] ?? '') as String).trim();
                  final matchesQuery = _query.isEmpty ||
                      title.toLowerCase().contains(_query.toLowerCase());
                  final matchesCat =
                      _selectedCategory.isEmpty || cat == _selectedCategory;
                  return matchesQuery && matchesCat;
                }).toList();

                // Sort
                filtered.sort((a, b) {
                  final da = a.data(), db = b.data();
                  switch (_sortKey) {
                    case 'recent':
                      final ta = da['createdAt'];
                      final tb = db['createdAt'];
                      final aa = ta is Timestamp ? ta.toDate() : DateTime(2000);
                      final bb = tb is Timestamp ? tb.toDate() : DateTime(2000);
                      return bb.compareTo(aa);
                    case 'alpha':
                      final sa = (da['title'] ?? '') as String;
                      final sb = (db['title'] ?? '') as String;
                      return sa.toLowerCase().compareTo(sb.toLowerCase());
                    case 'lectures':
                      final la = (da['lectures'] as List?)?.length ?? 0;
                      final lb = (db['lectures'] as List?)?.length ?? 0;
                      return lb.compareTo(la);
                    case 'order':
                    default:
                      final oa = (da['order'] ?? 1 << 30) as int;
                      final ob = (db['order'] ?? 1 << 30) as int;
                      return oa.compareTo(ob);
                  }
                });

                return Column(
                  children: [
                    // Category chips
                    if (categories.isNotEmpty)
                      Container(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _CategoryChip(
                                label: "الكل",
                                selected: _selectedCategory.isEmpty,
                                onTap: () => setState(() => _selectedCategory = ''),
                              ),
                              const SizedBox(width: 8),
                              ...categories.map((c) => Padding(
                                padding: const EdgeInsetsDirectional.only(end: 8),
                                child: _CategoryChip(
                                  label: c,
                                  selected: _selectedCategory == c,
                                  onTap: () => setState(() => _selectedCategory = c),
                                ),
                              )),
                            ],
                          ),
                        ),
                      ),

                    // Sort & Count bar
                    _SortAndCountBar(
                      total: filtered.length,
                      sortKey: _sortKey,
                      onChangeSort: (v) => setState(() => _sortKey = v),
                    ),

                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, c) {
                          final w = c.maxWidth;
                          int cross = 2;
                          if (w >= 1300) cross = 5;
                          else if (w >= 1000) cross = 4;
                          else if (w >= 700) cross = 3;

                          if (filtered.isEmpty) {
                            return const Center(
                              child: Text("لا توجد كورسات مطابقة",
                                  style: TextStyle(color: Colors.black54)),
                            );
                          }

                          return GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cross,
                              mainAxisExtent: 258,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final doc = filtered[i];
                              final data = doc.data();
                              final id = doc.id;
                              final title = (data['title'] ?? '') as String;
                              final image = (data['image'] ?? '') as String;
                              final lectures = (data['lectures'] as List?) ?? const [];
                              final category = ((data['category'] ?? '') as String).trim();
                              final pro = (data['pro'] ?? false) as bool;
                              final cover = image.isEmpty ? randomCover(id) : image;

                              return _AnimatedIn(
                                index: i,
                                child: _InteractiveTilt(
                                  child: _CourseCard(
                                    id: id,
                                    title: title.isEmpty ? "بدون عنوان" : title,
                                    cover: cover,
                                    lecturesCount: lectures.length,
                                    category: category,
                                    pro: pro,
                                  ),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      PageRouteBuilder(
                                        transitionDuration:
                                        const Duration(milliseconds: 360),
                                        pageBuilder: (_, __, ___) => CourseDetailsPage(
                                          id: id,
                                          title: title,
                                          heroTag: 'course-img-$id',
                                        ),
                                        transitionsBuilder: (_, a, __, child) {
                                          final curved = CurvedAnimation(
                                              parent: a, curve: Curves.easeOutCubic);
                                          return FadeTransition(
                                            opacity: curved,
                                            child: ScaleTransition(
                                              scale: Tween(begin: 0.98, end: 1.0)
                                                  .animate(curved),
                                              child: child,
                                            ),
                                          );
                                        },
                                      ),
                                    );
                                  },
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/* ===================== Header ===================== */

class _FancyHeader extends StatelessWidget {
  final AnimationController controller;
  final TextEditingController search;
  final ValueChanged<String> onSearchChanged;

  const _FancyHeader({
    required this.controller,
    required this.search,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    final pulse = Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: controller,
      curve: Curves.easeInOut,
    ));

    return SizedBox(
      height: 232,
      child: Stack(
        children: [
          // Market candles backdrop
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: controller,
              builder: (_, __) => CustomPaint(
                painter: _MarketBackdrop(progress: controller.value),
                size: Size.infinite,
              ),
            ),
          ),
          // Aurora layer
          AnimatedBuilder(
            animation: pulse,
            builder: (_, __) => CustomPaint(
              painter: _AuroraPainter(pulse.value),
              size: Size.infinite,
            ),
          ),
          // Gradient cover
          AnimatedBuilder(
            animation: pulse,
            builder: (_, __) {
              final p = pulse.value;
              final c1 = Color.lerp(const Color(0xAA7B24D8), const Color(0xAA5E16C2), p)!;
              final c2 = Color.lerp(const Color(0xAA6A0DAD), const Color(0xAA4E0F9B), p)!;
              return Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [c1, c2],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
                ),
              );
            },
          ),

          Positioned(right: -30, top: -30, child: _softCircle(140)),
          Positioned(left: -20, bottom: 24, child: _softCircle(110)),

          // Text + Search + Ticker
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 64, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    "📘 الكورسات",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Material(
                    color: Colors.white,
                    elevation: 8,
                    shadowColor: Colors.black26,
                    borderRadius: BorderRadius.circular(16),
                    child: TextField(
                      controller: search,
                      onChanged: onSearchChanged,
                      decoration: InputDecoration(
                        hintText: "ابحث عن كورس... (تحليل فني، إدارة رأس مال، مؤشرات...)",
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: Colors.grey.shade200, width: 1),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: Colors.transparent),
                        ),
                        contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 26,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: _TickerStripMini(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _softCircle(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withOpacity(.08),
      ),
    );
  }
}

/* ===================== Aurora Painter ===================== */

class _AuroraPainter extends CustomPainter {
  final double t; // 0..1
  _AuroraPainter(this.t);

  @override
  void paint(Canvas c, Size s) {
    // 3 بقع لونية ناعمة تتحرك ببطء
    void blob(Color color, Offset center, double r) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [color.withOpacity(.35), Colors.transparent],
        ).createShader(Rect.fromCircle(center: center, radius: r));
      c.drawCircle(center, r, paint);
    }

    final w = s.width, h = s.height;
    blob(const Color(0xFF00E0FF), Offset(w * (.2 + .05 * math.sin(t * 6.28)), h * .25), 180);
    blob(const Color(0xFFFF6AC1), Offset(w * (.65 + .05 * math.cos(t * 6.28)), h * .55), 200);
    blob(const Color(0xFFB6A3FF), Offset(w * .45, h * (.9 - .15 * math.sin(t * 6.28))), 220);
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter old) => old.t != t;
}

/* ===================== Backdrop: Market ===================== */

class _MarketBackdrop extends CustomPainter {
  final double progress; // 0..1
  _MarketBackdrop({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white.withOpacity(0.08)
      ..strokeWidth = 1;
    const rows = 10;
    for (int i = 0; i <= rows; i++) {
      final y = size.height * i / rows;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final bodyW = 6.0, gap = 8.0;
    final visible = (size.width / (bodyW + gap)).floor() + 4;
    final t = progress;
    final cols = [
      Colors.red.shade600.withOpacity(0.18),
      Colors.green.shade600.withOpacity(0.18),
    ];

    for (int i = 0; i < visible; i++) {
      final ix = (i + (t * visible)).toInt();
      final x = size.width - i * (bodyW + gap);
      final up = ix % 2 == 0;
      final color = cols[up ? 1 : 0];
      final bodyH = 14 + (ix % 7) * 10.0;
      final baseY = size.height * 0.55 + math.sin(ix * 0.5) * 12;
      final top = up ? baseY - bodyH : baseY;

      final wickPaint = Paint()
        ..color = color
        ..strokeWidth = 1.5;
      final bodyPaint = Paint()..color = color;

      canvas.drawLine(Offset(x + bodyW / 2, top - 10),
          Offset(x + bodyW / 2, top + bodyH + 10), wickPaint);
      final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, top, bodyW, bodyH), const Radius.circular(2));
      canvas.drawRRect(r, bodyPaint);
    }

    final line = Path();
    final lp = Paint()
      ..color = const Color(0xFFB6A3FF).withOpacity(0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (int i = 0; i <= 60; i++) {
      final xx = size.width * (i / 60);
      final yy =
          size.height * (0.65 - 0.16 * math.sin(i * 0.32 + t * 6.283) - i / 420);
      if (i == 0) {
        line.moveTo(xx, yy);
      } else {
        line.lineTo(xx, yy);
      }
    }
    canvas.drawPath(line, lp);
  }

  @override
  bool shouldRepaint(covariant _MarketBackdrop old) =>
      old.progress != progress;
}

/* ===================== Ticker ===================== */

class _TickerStripMini extends StatefulWidget {
  @override
  State<_TickerStripMini> createState() => _TickerStripMiniState();
}

class _TickerStripMiniState extends State<_TickerStripMini>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  static const items = [
    ("BTC/USDT", "+1.2%"),
    ("XAUUSD", "-0.2%"),
    ("NAS100", "+0.8%"),
    ("AAPL", "+0.4%"),
    ("EUR/USD", "+0.3%"),
    ("ETH/USDT", "+1.9%"),
  ];

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        return LayoutBuilder(builder: (_, c) {
          final w = c.maxWidth;
          final dx = -(_ctrl.value * w) % w;
          return Container(
            color: Colors.white.withOpacity(.85),
            child: ClipRect(
              child: Stack(
                children: [
                  _movingRow(dx, w),
                  _movingRow(dx + w, w),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  Widget _movingRow(double left, double width) {
    return Positioned(
      left: left,
      top: 0,
      bottom: 0,
      child: SizedBox(
        width: width,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            minWidth: width,
            maxWidth: double.infinity,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(2, (_) => _rowItems())
                  .expand((w) => [w, const SizedBox(width: 24)])
                  .toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _rowItems() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: items.map((e) {
        final up = e.$2.startsWith('+');
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Text(e.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (up ? Colors.green : Colors.red).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  e.$2,
                  style: TextStyle(
                    color: up ? const Color(0xFF0A7A2A) : Colors.red.shade700,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

/* ===================== Sort & Count Bar ===================== */

class _SortAndCountBar extends StatelessWidget {
  final int total;
  final String sortKey;
  final ValueChanged<String> onChangeSort;

  const _SortAndCountBar({
    super.key,
    required this.total,
    required this.sortKey,
    required this.onChangeSort,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black12.withOpacity(.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.03),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.grid_view_rounded, color: kPrimary),
          const SizedBox(width: 8),
          Text('عدد النتائج: $total',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          const Text('ترتيب: '),
          const SizedBox(width: 6),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: sortKey,
              items: const [
                DropdownMenuItem(value: 'order', child: Text('الافتراضي')),
                DropdownMenuItem(value: 'recent', child: Text('الأحدث')),
                DropdownMenuItem(value: 'alpha', child: Text('الأبجدية')),
                DropdownMenuItem(value: 'lectures', child: Text('عدد المحاضرات')),
              ],
              onChanged: (v) => v == null ? null : onChangeSort(v),
            ),
          ),
        ],
      ),
    );
  }
}

/* ===================== Animated In ===================== */

class _AnimatedIn extends StatelessWidget {
  final int index;
  final Widget child;
  const _AnimatedIn({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    final delay = 60 * (index % 8);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 360 + delay),
      curve: Curves.easeOutCubic,
      builder: (_, t, __) {
        final dy = 16 * (1 - t);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: child,
          ),
        );
      },
    );
  }
}

/* ===================== Tilt ===================== */

class _InteractiveTilt extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _InteractiveTilt({required this.child, this.onTap});

  @override
  State<_InteractiveTilt> createState() => _InteractiveTiltState();
}

class _InteractiveTiltState extends State<_InteractiveTilt> {
  double _rx = 0, _ry = 0;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final child = GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateX(_rx)
            ..rotateY(_ry),
          child: widget.child,
        ),
      ),
    );

    if (!kIsWeb) return child;

    return MouseRegion(
      onHover: (e) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null) return;
        final size = box.size;
        final local = box.globalToLocal(e.position);
        final dx = (local.dx / size.width) * 2 - 1;
        final dy = (local.dy / size.height) * 2 - 1;
        setState(() {
          _ry = dx * 0.10;
          _rx = -dy * 0.10;
        });
      },
      onExit: (_) => setState(() {
        _rx = 0;
        _ry = 0;
      }),
      child: child,
    );
  }
}

/* ===================== Course Card ===================== */

class _CourseCard extends StatelessWidget {
  final String id;
  final String title;
  final String cover;
  final int lecturesCount;
  final String category;
  final bool pro;

  const _CourseCard({
    required this.id,
    required this.title,
    required this.cover,
    required this.lecturesCount,
    required this.category,
    required this.pro,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFB084FF), Color(0xFF6A0DAD)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Container(
        margin: const EdgeInsets.all(1.1),
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(17),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.06),
              blurRadius: 12,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    TweenAnimationBuilder<double>(
                      duration: const Duration(seconds: 7),
                      curve: Curves.easeInOut,
                      tween: Tween(begin: 1.02, end: 1.0),
                      builder: (_, scale, child) => Transform.scale(
                        scale: scale,
                        child: child,
                      ),
                      child: Hero(
                        tag: 'course-img-$id',
                        child: Image.network(
                          cover,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          loadingBuilder: (context, child, p) =>
                          p == null ? child : const Center(
                              child: CircularProgressIndicator(strokeWidth: 2)),
                          errorBuilder: (_, __, ___) => Container(
                            color: Colors.white,
                            alignment: Alignment.center,
                            child: const Icon(Icons.broken_image, color: Colors.grey),
                          ),
                        ),
                      ),
                    ),
                    // top info
                    Positioned(
                      top: 8, left: 8, right: 8,
                      child: Row(
                        children: [
                          _pill("${lecturesCount} محاضرة", Icons.play_circle_fill),
                          const Spacer(),
                          if (category.isNotEmpty)
                            _pill(category, Icons.category_outlined),
                        ],
                      ),
                    ),
                    if (pro)
                      Positioned(
                        bottom: 8, left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF000000).withOpacity(.55),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            "PRO",
                            style: TextStyle(
                              color: Color(0xFFFFD700),
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ),
                    // CTA overlay
                    Positioned(
                      bottom: 8, right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(.55),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.visibility_rounded, color: Colors.white, size: 16),
                            SizedBox(width: 6),
                            Text("تفاصيل", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String text, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/* ===================== Shimmer ===================== */

class _ShimmerGrid extends StatefulWidget {
  const _ShimmerGrid();

  @override
  State<_ShimmerGrid> createState() => _ShimmerGridState();
}

class _ShimmerGridState extends State<_ShimmerGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      int cross = 2;
      if (w >= 1300) cross = 5;
      else if (w >= 1000) cross = 4;
      else if (w >= 700) cross = 3;

      return GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cross,
          mainAxisExtent: 258,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
        ),
        itemCount: 8,
        itemBuilder: (_, __) {
          return AnimatedBuilder(
            animation: _ctrl,
            builder: (_, __) {
              final t = _ctrl.value;
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.black12.withOpacity(.08)),
                ),
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.grey.shade200,
                                Colors.grey.shade100,
                                Colors.grey.shade200
                              ],
                              stops: [0, t, 1],
                              begin: Alignment(-1 - t, 0),
                              end: Alignment(1 - t, 0),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 14,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
    });
  }
}

/* ===================== Details Page (unchanged core) ===================== */

class CourseDetailsPage extends StatelessWidget {
  final String id;
  final String title;
  final String heroTag;
  const CourseDetailsPage({
    super.key,
    required this.id,
    required this.title,
    required this.heroTag,
  });

  Future<void> _openVideoPopup(
      BuildContext context, String url, String t) async {
    if (url.isEmpty) return;
    await showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withOpacity(.6),
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: Colors.black,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 1000,
            minWidth: 280,
            minHeight: 200,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              children: [
                Positioned.fill(child: VideoPopupPlayer(url: url, title: t)),
                Positioned(
                  top: 8,
                  left: 8,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white),
                    style: IconButton.styleFrom(backgroundColor: Colors.black45),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseFirestore.instance.collection('courses').doc(id);

    return Scaffold(
      backgroundColor: kBg,
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ref.snapshots(),
        builder: (_, s) {
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = s.data!.data();
          if (data == null) {
            return const Center(child: Text("لا توجد بيانات لهذا الكورس"));
          }

          final image = (data['image'] ?? '') as String;
          final cover = image.isEmpty ? randomCover(id) : image;
          final lecturesRaw = (data['lectures'] as List?) ?? const [];
          final lectures = lecturesRaw
              .map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          final desc = (data['description'] ?? '') as String? ?? '';

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 280,
                backgroundColor: kPrimary,
                foregroundColor: Colors.white,
                title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      Hero(
                        tag: heroTag,
                        child: Image.network(
                          cover,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(color: Colors.black12),
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Colors.black.withOpacity(.55), Colors.transparent],
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 16,
                        right: 16,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: kPrimary,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: lectures.isEmpty
                              ? null
                              : () {
                            final l0 = lectures.first;
                            final url = (l0['videoUrl'] ?? '') as String;
                            final t = (l0['title'] ?? 'محاضرة') as String;
                            _openVideoPopup(context, url, t);
                          },
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text("ابدأ الآن"),
                        ),
                      ),
                    ],
                  ),
                ),
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(54),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                    ),
                    child: Row(
                      children: [
                        _Badge(icon: Icons.menu_book, text: "${lectures.length} محاضرات"),
                        const SizedBox(width: 10),
                        if (desc.isNotEmpty)
                          _Badge(icon: Icons.info_outline, text: "وصف متاح"),
                      ],
                    ),
                  ),
                ),
              ),

              if (desc.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.black12.withOpacity(.08)),
                      ),
                      child: Text(desc,
                          style: const TextStyle(height: 1.5, color: Colors.black87)),
                    ),
                  ),
                ),

              if (lectures.isEmpty)
                const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: Text("لا توجد محاضرات بعد")))
              else
                SliverList.separated(
                  itemCount: lectures.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final l = lectures[i];
                    final lt = (l['title'] ?? 'بدون عنوان') as String;
                    final dur = l['duration'];
                    final url = (l['videoUrl'] ?? '') as String;

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: url.isEmpty ? null : () => _openVideoPopup(context, url, lt),
                        child: Ink(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.black12.withOpacity(.08)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(.03),
                                blurRadius: 16,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: ListTile(
                            contentPadding:
                            const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            leading: CircleAvatar(
                              backgroundColor: kPrimary,
                              child: Text("${i + 1}",
                                  style: const TextStyle(color: Colors.white)),
                            ),
                            title: Text(lt, style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text(
                              dur == null ? "المدة غير متاحة" : "المدة: $dur دقيقة",
                              style: const TextStyle(color: Colors.black54),
                            ),
                            trailing:
                            const Icon(Icons.play_circle_outline, color: kPrimary),
                          ),
                        ),
                      ),
                    );
                  },
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 20)),
            ],
          );
        },
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Badge({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: kPrimary.withOpacity(.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kPrimary.withOpacity(.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: kPrimary),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/* ===================== Video Popup Player + Fallback ===================== */

class VideoPopupPlayer extends StatefulWidget {
  final String url;
  final String title;
  const VideoPopupPlayer({super.key, required this.url, required this.title});

  @override
  State<VideoPopupPlayer> createState() => _VideoPopupPlayerState();
}

class _VideoPopupPlayerState extends State<VideoPopupPlayer>
    with WidgetsBindingObserver {
  VideoPlayerController? _v;
  ChewieController? _c;
  bool _useFallback = false;
  String? _error;

  bool get _isHls => widget.url.toLowerCase().contains('.m3u8');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enableCaptureProtection();
    _init();
  }

  Future<void> _enableCaptureProtection() async {
    try {
      if (Platform.isAndroid) {
        await ScreenProtector.protectDataLeakageOn();
      } else if (Platform.isIOS) {
        await ScreenProtector.preventScreenshotOn();
        await ScreenProtector.protectDataLeakageWithBlur();
      }
    } catch (_) {}
  }

  Future<void> _disableCaptureProtection() async {
    try {
      if (Platform.isAndroid) {
        await ScreenProtector.protectDataLeakageOff();
      } else if (Platform.isIOS) {
        await ScreenProtector.preventScreenshotOff();
        await ScreenProtector.protectDataLeakageWithBlurOff();
      }
    } catch (_) {}
  }

  Future<void> _init() async {
    try {
      final v = VideoPlayerController.networkUrl(
        Uri.parse(widget.url),
        videoPlayerOptions:  VideoPlayerOptions(mixWithOthers: true),
      );
      await v.initialize();
      if (!mounted) {
        await v.dispose();
        return;
      }
      setState(() => _v = v);

      v.addListener(() {
        final val = v.value;
        if (!mounted || _useFallback) return;
        if (val.hasError) {
          final msg = val.errorDescription ?? '';
          if (msg.toLowerCase().contains('mediacodec') ||
              msg.toLowerCase().contains('illegalstateexception') ||
              msg.toLowerCase().contains('decoder')) {
            setState(() {
              _useFallback = true;
              _error = "VideoPlayer error: $msg";
            });
          }
        }
      });

      final c = ChewieController(
        videoPlayerController: v,
        autoPlay: true,
        looping: false,
        allowFullScreen: true,
        showControlsOnInitialize: true,
        allowPlaybackSpeedChanging: true,
        materialProgressColors:
         ChewieProgressColors(playedColor: kPrimary, handleColor: kPrimary),
        errorBuilder: (context, message) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _useFallback = true;
                _error = "Chewie error: $message";
              });
            }
          });
          return const SizedBox.shrink();
        },
      );

      if (!mounted) {
        await v.dispose();
        return;
      }
      setState(() => _c = c);
    } catch (e) {
      if (mounted) {
        setState(() {
          _useFallback = true;
          _error = "init exception: $e";
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final v = _v;
    if (v == null) return;
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      v.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    try {
      _v?.pause();
    } catch (_) {}
    try {
      _c?.dispose();
    } catch (_) {}
    try {
      _v?.dispose();
    } catch (_) {}
    _disableCaptureProtection();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _c != null && _v != null && _v!.value.isInitialized;

    return Container(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: AspectRatio(
            aspectRatio: (_v?.value.aspectRatio ?? 16 / 9) == 0
                ? 16 / 9
                : (_v?.value.aspectRatio ?? 16 / 9),
            child: _useFallback
                ? _WebVideoInline(
              url: widget.url,
              title: widget.title,
              isHls: _isHls,
              lastError: _error,
            )
                : (!ready
                ? const Center(child: CircularProgressIndicator())
                : Chewie(controller: _c!)),
          ),
        ),
      ),
    );
  }
}

/* ===================== WebView inline fallback ===================== */

class _WebVideoInline extends StatelessWidget {
  final String url;
  final String title;
  final bool isHls;
  final String? lastError;
  const _WebVideoInline(
      {required this.url, required this.title, required this.isHls, this.lastError});

  @override
  Widget build(BuildContext context) {
    final html = isHls ? _hlsHtml(url) : _mp4Html(url);
    final dataUrl = Uri.dataFromString(html, mimeType: 'text/html', encoding: utf8);

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(dataUrl);

    return Stack(
      children: [
        Positioned.fill(child: WebViewWidget(controller: controller)),
        if (lastError != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              color: Colors.black54,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                "Fallback: $lastError",
                style: const TextStyle(color: Colors.white, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    );
  }

  String _mp4Html(String src) => '''
<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
<style>html,body{margin:0;padding:0;height:100%;background:#000}video{width:100%;height:100%;background:#000}</style>
</head><body>
<video controls autoplay playsinline src="$src"></video>
</body></html>
''';

  String _hlsHtml(String src) => '''
<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
<script src="https://cdn.jsdelivr.net/npm/hls.js@latest"></script>
<style>html,body{margin:0;padding:0;height:100%;background:#000}video{width:100%;height:100%;background:#000}</style>
</head><body>
<video id="v" controls autoplay playsinline></video>
<script>
  if (Hls.isSupported()) {
    const hls = new Hls({lowLatencyMode:true, liveDurationInfinity:true});
    hls.loadSource("$src");
    hls.attachMedia(document.getElementById('v'));
  } else {
    const v = document.getElementById('v');
    v.src = "$src";
  }
</script>
</body></html>
''';
}

/* ===================== Category Chip ===================== */

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? kPrimary : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? kPrimary.withOpacity(.0) : Colors.black12,
          ),
          boxShadow: selected
              ? [
            BoxShadow(
              color: kPrimary.withOpacity(.25),
              blurRadius: 16,
              offset: const Offset(0, 6),
            )
          ]
              : [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 16,
              color: selected ? Colors.white : Colors.black45,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
