// lecture_player_custom.dart
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'web_video_fallback.dart';

const _kPrimary = Color(0xFF6A0DAD);
const _kBgTop = Color(0xFF0F1220);
const _kBgBottom = Color(0xFF1B1F36);

class LecturePlayer extends StatefulWidget {
  final String url;
  final String title;

  const LecturePlayer({
    super.key,
    required this.url,
    required this.title,
  });

  @override
  State<LecturePlayer> createState() => _LecturePlayerState();
}

class _LecturePlayerState extends State<LecturePlayer> with WidgetsBindingObserver {
  VideoPlayerController? _v;
  ChewieController? _c;
  String? _error;
  bool _fallbackOpened = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _openFallback([String? reason]) async {
    if (_fallbackOpened || !mounted) return;
    _fallbackOpened = true;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => WebVideoFallback(url: widget.url, title: widget.title, reason: reason),
      ),
    );
  }

  Future<void> _init() async {
    setState(() { _error = null; _loading = true; });

    try {
      final v = VideoPlayerController.networkUrl(
        Uri.parse(widget.url),
        videoPlayerOptions:  VideoPlayerOptions(mixWithOthers: true),
      );
      await v.initialize();
      if (!mounted) { await v.dispose(); return; }

      v.addListener(() {
        final val = v.value;
        if (!mounted || _fallbackOpened) return;
        if (val.hasError) {
          final msg = val.errorDescription ?? '';
          if (msg.toLowerCase().contains('mediacodec') ||
              msg.toLowerCase().contains('illegalstateexception') ||
              msg.toLowerCase().contains('decoder')) {
            _openFallback('VideoPlayer error: $msg');
          } else {
            setState(() => _error = msg.isEmpty ? 'تعذّر تشغيل الفيديو.' : msg);
          }
        }
      });

      final c = ChewieController(
        videoPlayerController: v,
        autoPlay: true,
        looping: false,
        allowFullScreen: true,
        showControls: false, // ← هنستخدم الكنترولز بتاعتنا
        allowMuting: true,
        allowPlaybackSpeedChanging: true,
        materialProgressColors:  ChewieProgressColors(
          playedColor: _kPrimary,
          handleColor: _kPrimary,
          bufferedColor: Colors.white24,
          backgroundColor: Colors.white10,
        ),
      );

      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);

      setState(() {
        _v = v;
        _c = c;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = "تعذر تشغيل الفيديو: $e"; _loading = false; });
      await _openFallback('init exception: $e');
    }
  }

  Future<void> _disposePlayers() async {
    final c = _c; final v = _v;
    _c = null; _v = null;

    try { c?.dispose(); } catch (_) {}
    try { await v?.pause(); } catch (_) {}
    try { await v?.dispose(); } catch (_) {}
  }

  void _retry() async {
    await _disposePlayers();
    _init();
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
    _disposePlayers();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _c != null && _v != null && _v!.value.isInitialized;
    final ratio = (_v?.value.aspectRatio ?? 0) == 0 ? 16 / 9 : _v!.value.aspectRatio;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.black,
      ),
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: _GlassAppBar(
          title: widget.title,
          onOpenInWeb: () => _openFallback('manual'),
          onCopyLink: () async {
            await Clipboard.setData(ClipboardData(text: widget.url));
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم نسخ رابط الفيديو')),
            );
          },
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [_kBgTop, _kBgBottom],
            ),
          ),
          child: SafeArea(
            top: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, kToolbarHeight + 18, 12, 12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: _fallbackOpened
                      ? const SizedBox.shrink()
                      : (_error != null)
                      ? _ErrorView(
                    title: 'حدث خطأ',
                    message: _error!,
                    onRetry: _retry,
                    onOpenWeb: () => _openFallback(_error),
                  )
                      : _PlayerCard(
                    ratio: ratio,
                    title: widget.title,
                    onOpenInWeb: () => _openFallback('manual'),
                    child: ready
                        ? Stack(
                      children: [
                        // المشغّل
                        Positioned.fill(child: Chewie(controller: _c!)),
                        // فينييت + كنترولزنا
                        const Positioned.fill(child: _VignetteOverlay()),
                        if (_v != null && _c != null)
                          Positioned.fill(
                            child: _NeonControls(
                              video: _v!,
                              chewie: _c!,
                            ),
                          ),
                      ],
                    )
                        : const _FancyLoader(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ===================== Controls Overlay ===================== */

class _NeonControls extends StatefulWidget {
  final VideoPlayerController video;
  final ChewieController chewie;
  const _NeonControls({required this.video, required this.chewie});

  @override
  State<_NeonControls> createState() => _NeonControlsState();
}

class _NeonControlsState extends State<_NeonControls> with SingleTickerProviderStateMixin {
  bool _visible = true;
  Timer? _hideTimer;
  double _flashLeft = 0, _flashRight = 0;
  Timer? _flashTimer;
  late final AnimationController _borderCtrl;

  @override
  void initState() {
    super.initState();
    _borderCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();
    widget.video.addListener(_tick);
    _kickAutoHide();
  }

  void _tick() {
    if (!mounted) return;
    setState(() {}); // حدّث الحالة (الزمن/البلاي/الميوت)
  }

  void _kickAutoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _visible = false);
    });
  }

  void _toggleVisible() {
    setState(() => _visible = !_visible);
    if (_visible) _kickAutoHide();
  }

  Future<void> _playPause() async {
    final v = widget.video;
    if (v.value.isPlaying) {
      await v.pause();
    } else {
      await v.play();
    }
    _kickAutoHide();
  }

  Future<void> _seek(bool forward) async {
    final v = widget.video;
    final pos = await v.position ?? Duration.zero;
    final target = pos + Duration(seconds: forward ? 10 : -10);
    await v.seekTo(target < Duration.zero ? Duration.zero : target);
    HapticFeedback.selectionClick();
    _triggerFlash(forward);
    _kickAutoHide();
  }

  void _triggerFlash(bool right) {
    _flashTimer?.cancel();
    setState(() { _flashLeft = right ? 0 : 1; _flashRight = right ? 1 : 0; });
    _flashTimer = Timer.periodic(const Duration(milliseconds: 16), (t) {
      setState(() {
        _flashLeft = (_flashLeft - 0.05).clamp(0.0, 1.0);
        _flashRight = (_flashRight - 0.05).clamp(0.0, 1.0);
        if (_flashLeft == 0 && _flashRight == 0) t.cancel();
      });
    });
  }

  Future<void> _toggleMute() async {
    final v = widget.video;
    final muted = v.value.volume == 0;
    await v.setVolume(muted ? 1.0 : 0.0);
    _kickAutoHide();
  }

  Future<void> _chooseSpeed() async {
    final v = widget.video;
    final speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    final chosen = await showModalBottomSheet<double>(
      context: context,
      backgroundColor: const Color(0xFF111425),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(999))),
            const SizedBox(height: 12),
            const Text('سرعة التشغيل', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10, runSpacing: 10,
              children: [
                for (final s in speeds)
                  ChoiceChip(
                    label: Text('${s}x', style: const TextStyle(color: Colors.white)),
                    selected: (v.value.playbackSpeed - s).abs() < 0.01,
                    onSelected: (_) => Navigator.pop(context, s),
                    selectedColor: _kPrimary,
                    backgroundColor: const Color(0xFF1A1E36),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (chosen != null) {
      await v.setPlaybackSpeed(chosen);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('السرعة: ${chosen}x')));
      _kickAutoHide();
    }
  }

  void _fullscreen() {
    if (widget.chewie.isFullScreen) {
      widget.chewie.exitFullScreen();
    } else {
      widget.chewie.enterFullScreen();
    }
    _kickAutoHide();
  }

  String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return h > 0 ? '${h}:${two(m)}:${two(s)}' : '${m}:${two(s)}';
  }

  @override
  void dispose() {
    widget.video.removeListener(_tick);
    _hideTimer?.cancel();
    _flashTimer?.cancel();
    _borderCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.video.value;
    final isPlaying = v.isPlaying;
    final dur = v.duration;
    final pos = v.position;

    return Stack(
      children: [
        // مناطق الدبل-تاب يمين/يسار + الضغط المطوّل (Boost 1.75x)
        Positioned.fill(
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _toggleVisible,
                  onDoubleTap: () => _seek(false),
                  onLongPressStart: (_) async { await widget.video.setPlaybackSpeed(1.75); },
                  onLongPressEnd: (_) async { await widget.video.setPlaybackSpeed(1.0); },
                  child: _SeekFlash(show: _flashLeft, right: false),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _toggleVisible,
                  onDoubleTap: () => _seek(true),
                  onLongPressStart: (_) async { await widget.video.setPlaybackSpeed(1.75); },
                  onLongPressEnd: (_) async { await widget.video.setPlaybackSpeed(1.0); },
                  child: _SeekFlash(show: _flashRight, right: true),
                ),
              ),
            ],
          ),
        ),

        // زرار Play/Pause كبير في النص (يظهر مع الكنترولز)
        Center(
          child: AnimatedOpacity(
            opacity: _visible ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: InkWell(
              onTap: _playPause,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                width: 74, height: 74,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(.45),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                  boxShadow: const [BoxShadow(color: Color(0x556A0DAD), blurRadius: 18)],
                ),
                child: Icon(isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 40),
              ),
            ),
          ),
        ),

        // بوردر نيوني متحرك
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _borderCtrl,
              builder: (_, __) => CustomPaint(painter: _NeonBorderPainter(progress: _borderCtrl.value)),
            ),
          ),
        ),

        // شريط سفلي بزجاج وكنترولز كاملة
        Positioned(
          left: 0, right: 0, bottom: 0,
          child: AnimatedOpacity(
            opacity: _visible ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  decoration: BoxDecoration(color: Colors.black.withOpacity(.30)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Progress
                      VideoProgressIndicator(
                        widget.video,
                        allowScrubbing: true,
                        colors: const VideoProgressColors(
                          playedColor: _kPrimary,
                          bufferedColor: Colors.white54,
                          backgroundColor: Colors.white24,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 4),
                      ),
                      const SizedBox(height: 6),
                      // Controls Row
                      Row(
                        children: [
                          // time
                          Text('${_fmt(pos)} / ${_fmt(dur)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          const Spacer(),
                          _ctrlBtn(icon: Icons.replay_10_rounded, onTap: () => _seek(false)),
                          const SizedBox(width: 6),
                          _ctrlBtn(
                            icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            onTap: _playPause,
                            isPrimary: true,
                          ),
                          const SizedBox(width: 6),
                          _ctrlBtn(icon: Icons.forward_10_rounded, onTap: () => _seek(true)),
                          const SizedBox(width: 10),
                          _ctrlBtn(
                            icon: (v.volume == 0) ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                            onTap: _toggleMute,
                          ),
                          const SizedBox(width: 6),
                          _ctrlBtn(
                            icon: Icons.speed_rounded,
                            onTap: _chooseSpeed,
                            label: '${v.playbackSpeed.toStringAsFixed(2)}x',
                          ),
                          const SizedBox(width: 6),
                          _ctrlBtn(
                            icon: widget.chewie.isFullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                            onTap: _fullscreen,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _ctrlBtn({required IconData icon, required VoidCallback onTap, bool isPrimary = false, String? label}) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: Colors.white),
        if (label != null) ...[
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ]
      ],
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isPrimary ? _kPrimary : Colors.white.withOpacity(.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white24),
        ),
        child: child,
      ),
    );
  }
}

/* ===================== Shell & Visuals ===================== */

class _PlayerCard extends StatelessWidget {
  final double ratio;
  final Widget child;
  final String title;
  final VoidCallback onOpenInWeb;

  const _PlayerCard({
    required this.ratio,
    required this.child,
    required this.title,
    required this.onOpenInWeb,
  });

  @override
  Widget build(BuildContext context) {
    return PhysicalModel(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      elevation: 22,
      shadowColor: Colors.black.withOpacity(.45),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0x221A1F39), Color(0x33111A3A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: AspectRatio(aspectRatio: ratio, child: child),
          ),
          // شِب علوي + عنوان
          Positioned(
            top: 10, left: 10, right: 10,
            child: Row(
              children: [
                _chip(icon: Icons.play_circle_fill_rounded, label: 'تشغيل'),
                const SizedBox(width: 8),
                Expanded(child: _chip(icon: Icons.movie_rounded, label: title, maxWidth: double.infinity)),
              ],
            ),
          ),
          // زر فتح في الويب (اختصار)
          Positioned(
            bottom: 10, left: 10,
            child: _roundBtn(icon: Icons.open_in_browser_rounded, tooltip: 'فتح في الويب', onTap: onOpenInWeb),
          ),
        ],
      ),
    );
  }

  Widget _roundBtn({required IconData icon, required String tooltip, required VoidCallback onTap}) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          width: 42, height: 42,
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(.45),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white24),
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }

  Widget _chip({required IconData icon, required String label, double? maxWidth}) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Colors.white),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );

    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth ?? 220),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(.45),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white24),
      ),
      child: child,
    );
  }
}

class _VignetteOverlay extends StatelessWidget {
  const _VignetteOverlay();
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          colors: [Colors.transparent, Colors.black.withOpacity(0.22)],
          radius: 1.1,
        ),
      ),
    );
  }
}

class _NeonBorderPainter extends CustomPainter {
  final double progress;
  _NeonBorderPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18));
    final stroke = 2.0;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);

    final sweep = SweepGradient(
      colors: const [Color(0xFF6A0DAD), Color(0xFFB084FF), Color(0xFF6A0DAD)],
      stops: const [0.0, 0.5, 1.0],
      transform: GradientRotation(progress * 2 * math.pi),
    ).createShader(rect);

    final glow = Paint()
      ..shader = sweep
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.outer, 12);

    final line = Paint()
      ..shader = sweep
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    canvas.drawRRect(r, glow);
    canvas.drawRRect(r, line);
  }

  @override
  bool shouldRepaint(covariant _NeonBorderPainter old) => old.progress != progress;
}

class _SeekFlash extends StatelessWidget {
  final double show; // 0..1
  final bool right;
  const _SeekFlash({required this.show, required this.right});

  @override
  Widget build(BuildContext context) {
    if (show <= 0) return const SizedBox.shrink();
    final opacity = CurvedAnimation(parent: AlwaysStoppedAnimation(show), curve: Curves.easeOutQuad).value;
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: opacity,
        duration: const Duration(milliseconds: 80),
        child: Align(
          alignment: right ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Container(
              width: 86, height: 86,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(.35 * opacity),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24),
              ),
              child: Icon(
                right ? Icons.forward_10_rounded : Icons.replay_10_rounded,
                color: Colors.white,
                size: 38,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FancyLoader extends StatefulWidget {
  const _FancyLoader();
  @override
  State<_FancyLoader> createState() => _FancyLoaderState();
}

class _FancyLoaderState extends State<_FancyLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
  }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0x22000000), Color(0x11000000)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
      ),
      child: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            return Transform.rotate(
              angle: _c.value * 6.28318,
              child: Container(
                width: 48, height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24, width: 2),
                  boxShadow: const [BoxShadow(color: Color(0x556A0DAD), blurRadius: 16)],
                ),
                child: const Padding(
                  padding: EdgeInsets.all(6.0),
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: _kPrimary),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final VoidCallback onOpenInWeb;
  final VoidCallback onCopyLink;

  const _GlassAppBar({
    required this.title,
    required this.onOpenInWeb,
    required this.onCopyLink,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 6);

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: AppBar(
          elevation: 0,
          backgroundColor: Colors.black.withOpacity(0.25),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          actions: [
            IconButton(
              tooltip: 'فتح في الويب',
              onPressed: onOpenInWeb,
              icon: const Icon(Icons.open_in_browser_rounded),
            ),
            IconButton(
              tooltip: 'نسخ الرابط',
              onPressed: onCopyLink,
              icon: const Icon(Icons.link_rounded),
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onOpenWeb;

  const _ErrorView({
    required this.title,
    required this.message,
    required this.onRetry,
    required this.onOpenWeb,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Spacer(),
        const Icon(Icons.report_gmailerrorred_rounded, color: Colors.amber, size: 56),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          children: [
            ElevatedButton.icon(
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة المحاولة'),
              style: ElevatedButton.styleFrom(backgroundColor: _kPrimary),
              onPressed: onRetry,
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_browser_rounded),
              label: const Text('فتح في الويب'),
              onPressed: onOpenWeb,
            ),
          ],
        ),
        const Spacer(),
      ],
    );
  }
}
