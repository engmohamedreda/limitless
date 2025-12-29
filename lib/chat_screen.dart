import 'dart:async';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

/* ========== هوية لونية (فاتح/غامق) ========== */
const _kPrimary = Color(0xFF6A0DAD);
const _kPrimary2 = Color(0xFF7B22F0);

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _t = TextEditingController();
  final ScrollController _sc = ScrollController();
  final uid = FirebaseAuth.instance.currentUser?.uid;
  late final String roomId;

  bool _isTyping = false;
  bool _showJump = false;
  bool _isLight = false;

  // presence: مؤشر الكتابة
  Timer? _typingDebounce;

  @override
  void initState() {
    super.initState();
    roomId = uid ?? "guest";

    _t.addListener(() {
      final now = _t.text.trim().isNotEmpty;
      if (now != _isTyping) setState(() => _isTyping = now);
      _setTypingPresence(now);
    });

    _sc.addListener(() {
      if (!_sc.hasClients) return;
      final show = _sc.offset > 300;
      if (show != _showJump) setState(() => _showJump = show);
    });
  }

  @override
  void dispose() {
    _typingDebounce?.cancel();
    _t.dispose();
    _sc.dispose();
    super.dispose();
  }

  /* ================= Presence (typing) ================= */
  Future<void> _setTypingPresence(bool typing) async {
    if (uid == null) return;
    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(milliseconds: 350), () async {
      final doc = FirebaseFirestore.instance
          .collection('chats')
          .doc(roomId)
          .collection('presence')
          .doc('typing');
      await doc.set({
        'uid': uid,
        'typing': typing,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  /* ================= إرسال رسائل ================= */
  Future<void> _send() async {
    final text = _t.text.trim();
    if (text.isEmpty || uid == null) return;
    _t.clear();
    await FirebaseFirestore.instance
        .collection('chats').doc(roomId)
        .collection('messages')
        .add({
      'uid': uid,
      'type': 'text',
      'text': text,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _scrollToBottom();
    _setTypingPresence(false);
  }

  Future<void> _sendMedia({
    required String type, // 'image' | 'file'
    required String url,
    String? filename,
  }) async {
    if (uid == null || url.trim().isEmpty) return;
    final col = FirebaseFirestore.instance
        .collection('chats').doc(roomId).collection('messages');
    final data = <String, dynamic>{
      'uid': uid,
      'type': type,
      'url': url.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (filename != null && filename.trim().isNotEmpty) {
      data['filename'] = filename.trim();
    }
    await col.add(data);
    _scrollToBottom();
  }

  // شرايط "تواصل مع ..."
  Future<void> _requestContact(String who) async {
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل الدخول أولاً')),
      );
      return;
    }
    final col = FirebaseFirestore.instance
        .collection('chats').doc(roomId).collection('messages');

    final userLine =
    who == 'admin' ? 'أرغب بالتواصل مع المسئول' : 'أرغب بالتواصل مع البروكر';
    await col.add({
      'uid': uid,
      'type': 'text',
      'text': '📞 $userLine',
      'createdAt': FieldValue.serverTimestamp(),
    });

    final reply = who == 'admin'
        ? '✅ تم استلام طلبك للتواصل مع المسئول.\nهيتم الرد عليك في أقرب وقت.'
        : '✅ تم استلام طلبك للتواصل مع البروكر.\nهيتم الرد عليك في أقرب وقت.';
    await col.add({
      'uid': 'system',
      'system': true,
      'type': 'text',
      'text': reply,
      'createdAt': FieldValue.serverTimestamp(),
    });

    _scrollToBottom();
  }

  Future<void> _scrollToBottom() async {
    if (_sc.hasClients) {
      await Future.delayed(const Duration(milliseconds: 40));
      _sc.animateTo(
        0, // reverse:true
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  String _formatTime(dynamic ts) {
    DateTime dt;
    if (ts is Timestamp) {
      dt = ts.toDate();
    } else if (ts is DateTime) {
      dt = ts;
    } else {
      return 'الآن';
    }
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'م' : 'ص';
    return '$h:$m $ampm';
  }

  String _formatDateHeader(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final dateOnly = DateTime(d.year, d.month, d.day);
    if (dateOnly == today) return 'اليوم';
    if (dateOnly == yesterday) return 'أمس';
    return '${d.day}/${d.month}/${d.year}';
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /* ================= Build ================= */
  @override
  Widget build(BuildContext context) {
    final stream = FirebaseFirestore.instance
        .collection('chats').doc(roomId)
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .snapshots();

    final presenceStream = FirebaseFirestore.instance
        .collection('chats').doc(roomId)
        .collection('presence')
        .doc('typing')
        .snapshots();

    final colors = _isLight
        ? _LightPalette()
        : _DarkPalette();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: colors.bgMain,
        body: Stack(
          children: [
            _DecorBackground(colors: colors),
            _WaveHeader(
              colors: colors,
              isLight: _isLight,
              onToggleTheme: () => setState(() => _isLight = !_isLight),
            ),

            Column(
              children: [
                const SizedBox(height: 110),
                // الرسائل داخل كارت جلاس
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        decoration: BoxDecoration(
                          color: colors.glassFill,
                          border: Border.all(color: colors.glassBorder),
                          boxShadow: [colors.panelShadow],
                        ),
                        child: StreamBuilder<QuerySnapshot>(
                          stream: stream,
                          builder: (_, s) {
                            if (s.connectionState == ConnectionState.waiting) {
                              return const Center(child: CircularProgressIndicator());
                            }
                            if (s.hasError) {
                              return Center(
                                child: Text('حدث خطأ: ${s.error}',
                                    style: TextStyle(color: colors.textWeak)),
                              );
                            }
                            final docs = s.data?.docs ?? [];
                            if (docs.isEmpty) {
                              return _EmptyView(colors: colors);
                            }

                            DateTime? lastHeader;
                            final items = <Widget>[];
                            for (var i = 0; i < docs.length; i++) {
                              final m = docs[i].data() as Map<String, dynamic>;
                              final ts = m['createdAt'];
                              final dt = ts is Timestamp ? ts.toDate() : DateTime.now();

                              if (lastHeader == null || !_isSameDay(dt, lastHeader!)) {
                                lastHeader = dt;
                                items.add(_DateDivider(text: _formatDateHeader(dt), colors: colors));
                              }

                              final system = (m['system'] == true) || (m['uid'] == 'system');
                              final type = (m['type'] ?? 'text') as String;
                              final mine = m['uid'] == uid;

                              if (system) {
                                items.add(_SystemNote(
                                  text: (m['text'] ?? '').toString(),
                                  time: _formatTime(ts),
                                  colors: colors,
                                ));
                              } else if (type == 'image') {
                                items.add(_ChatRow(
                                  mine: mine,
                                  avatar: mine ? null : _Avatar(colors: colors),
                                  bubble: _ImageBubble(
                                    url: (m['url'] ?? '').toString(),
                                    time: _formatTime(ts),
                                    mine: mine,
                                    colors: colors,
                                  ),
                                ));
                              } else if (type == 'file') {
                                items.add(_ChatRow(
                                  mine: mine,
                                  avatar: mine ? null : _Avatar(colors: colors),
                                  bubble: _FileBubble(
                                    url: (m['url'] ?? '').toString(),
                                    filename: (m['filename'] ?? '').toString(),
                                    time: _formatTime(ts),
                                    mine: mine,
                                    colors: colors,
                                  ),
                                ));
                              } else {
                                items.add(_ChatRow(
                                  mine: mine,
                                  avatar: mine ? null : _Avatar(colors: colors),
                                  bubble: _MessageBubble(
                                    text: (m['text'] ?? '').toString(),
                                    time: _formatTime(ts),
                                    mine: mine,
                                    colors: colors,
                                  ),
                                ));
                              }
                            }

                            return Stack(
                              children: [
                                ListView.builder(
                                  controller: _sc,
                                  reverse: true,
                                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
                                  itemCount: items.length,
                                  itemBuilder: (_, i) => items[i],
                                ),

                                // مؤشر يكتب الآن…
                                Positioned(
                                  left: 12,
                                  bottom: 88,
                                  child: StreamBuilder<DocumentSnapshot>(
                                    stream: presenceStream,
                                    builder: (_, p) {
                                      if (!p.hasData || p.data?.data() == null) return const SizedBox.shrink();
                                      final data = p.data!.data() as Map<String, dynamic>;
                                      final typing = (data['typing'] == true) && (data['uid'] != uid);
                                      if (!typing) return const SizedBox.shrink();
                                      return _TypingDots(colors: colors);
                                    },
                                  ),
                                ),

                                // زر انزل لآخر رسالة
                                if (_showJump)
                                  Positioned(
                                    left: 12,
                                    bottom: 84,
                                    child: _JumpToBottom(onTap: _scrollToBottom, colors: colors),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),

                // شرايط تواصل
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ContactPill(
                          icon: Icons.verified_user_rounded,
                          label: 'التواصل مع المسئول',
                          onTap: () => _requestContact('admin'),
                          color: const Color(0xFF2BD47D),
                          colors: colors,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ContactPill(
                          icon: Icons.support_agent_rounded,
                          label: 'التواصل مع البروكر',
                          onTap: () => _requestContact('broker'),
                          color: const Color(0xFF26A0FE),
                          colors: colors,
                        ),
                      ),
                    ],
                  ),
                ),

                // شريط الإدخال + زر ميديا
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: _GlassInputBar(
                      controller: _t,
                      enabled: uid != null,
                      isTyping: _isTyping,
                      onSend: _send,
                      onAttach: _openAttachSheet,
                      colors: colors,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /* ================= Attach ================= */
  Future<void> _openAttachSheet() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.black87,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36, height: 4,
              margin: const EdgeInsets.only(top: 8, bottom: 12),
              decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(999)),
            ),
            ListTile(
              leading: const Icon(Icons.image_rounded, color: Colors.white),
              title: const Text('إرسال صورة من رابط', style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.pop(context);
                final res = await _promptUrl('image');
                if (res != null) {
                  await _sendMedia(type: 'image', url: res.url, filename: res.name);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded, color: Colors.white),
              title: const Text('إرسال ملف من رابط', style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.pop(context);
                final res = await _promptUrl('file');
                if (res != null) {
                  await _sendMedia(type: 'file', url: res.url, filename: res.name);
                }
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<_UrlResult?> _promptUrl(String type) async {
    final urlCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final isFile = type == 'file';
    return showDialog<_UrlResult>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isFile ? 'إرسال ملف' : 'إرسال صورة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'الرابط (URL)',
                hintText: 'https://example.com/file',
              ),
            ),
            if (isFile) const SizedBox(height: 8),
            if (isFile)
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم الملف (اختياري)',
                  hintText: 'contract.pdf',
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () {
              final url = urlCtrl.text.trim();
              if (url.isEmpty) return;
              Navigator.pop(context, _UrlResult(url: url, name: nameCtrl.text.trim().isEmpty ? null : nameCtrl.text.trim()));
            },
            child: const Text('إرسال'),
          ),
        ],
      ),
    );
  }
}

/* ================= ألوان للثيمين ================= */

abstract class _Palette {
  Color get bgMain;
  Color get bgPanel1;
  Color get bgPanel2;
  Color get textStrong;
  Color get textWeak;
  Color get glassFill;
  Color get glassBorder;
  BoxShadow get panelShadow;
  Color get chipFill;
  Color get chipBorder;
  Color get bubbleOutline;
}

class _DarkPalette extends _Palette {
  @override Color get bgMain => const Color(0xFF0E0F1C);
  @override Color get bgPanel1 => const Color(0xFF0E0F1C);
  @override Color get bgPanel2 => const Color(0xFF171A2A);
  @override Color get textStrong => Colors.white.withOpacity(.92);
  @override Color get textWeak => Colors.white60;
  @override Color get glassFill => Colors.white.withOpacity(.04);
  @override Color get glassBorder => Colors.white.withOpacity(.2);
  @override BoxShadow get panelShadow => BoxShadow(color: Colors.black.withOpacity(.25), blurRadius: 24, offset: const Offset(0, 10));
  @override Color get chipFill => Colors.white.withOpacity(.12);
  @override Color get chipBorder => Colors.white24;
  @override Color get bubbleOutline => Colors.white.withOpacity(.08);
}

class _LightPalette extends _Palette {
  @override Color get bgMain => const Color(0xFFF6F7FB);
  @override Color get bgPanel1 => const Color(0xFFF2F4FF);
  @override Color get bgPanel2 => const Color(0xFFFFFFFF);
  @override Color get textStrong => const Color(0xFF0F1220);
  @override Color get textWeak => const Color(0xFF3D4362);
  @override Color get glassFill => Colors.white.withOpacity(.65);
  @override Color get glassBorder => const Color(0x22000000);
  @override BoxShadow get panelShadow => BoxShadow(color: Colors.black.withOpacity(.08), blurRadius: 20, offset: const Offset(0, 8));
  @override Color get chipFill => const Color(0xFFEFF1FF);
  @override Color get chipBorder => const Color(0xFFDBDFFE);
  @override Color get bubbleOutline => const Color(0xFFE9ECFF);
}

/* ================= خلفيات/هيدر ================= */

class _DecorBackground extends StatelessWidget {
  final _Palette colors;
  const _DecorBackground({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [colors.bgPanel1, colors.bgPanel2],
            ),
          ),
        ),
        // دوائر ضوء
        Positioned(
          top: -80, right: -40,
          child: _GlowCircle(color: _kPrimary.withOpacity(.35), size: 220),
        ),
        Positioned(
          top: 140, left: -60,
          child: _GlowCircle(color: const Color(0xFF00E0FF).withOpacity(.20), size: 260),
        ),
        Positioned(
          bottom: -100, right: -60,
          child: _GlowCircle(color: const Color(0xFFFF6AC1).withOpacity(.18), size: 260),
        ),
      ],
    );
  }
}

class _GlowCircle extends StatelessWidget {
  final Color color;
  final double size;
  const _GlowCircle({required this.color, required this.size});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, Colors.transparent]),
      ),
    );
  }
}

class _WaveHeader extends StatelessWidget {
  final _Palette colors;
  final bool isLight;
  final VoidCallback onToggleTheme;
  const _WaveHeader({required this.colors, required this.isLight, required this.onToggleTheme});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 130,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipPath(
              clipper: _WaveClipper(),
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_kPrimary2, _kPrimary],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 40, right: 16,
            child: Row(
              children: [
                const Text('💬 الدردشة',
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(width: 12),
                _HeaderPill(
                  icon: isLight ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  label: isLight ? 'غامق' : 'فاتح',
                  onTap: onToggleTheme,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _HeaderPill({required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white24,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Icon(icon, color: Colors.white, size: 16),
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),

    );
  }
}

class _WaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    final p = Path()..lineTo(0, s.height - 40);
    p.quadraticBezierTo(s.width * .25, s.height, s.width * .5, s.height - 30);
    p.quadraticBezierTo(s.width * .75, s.height - 60, s.width, s.height - 20);
    p..lineTo(s.width, 0)..close(); // ✅
    return p;
  }
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/* ================= عناصر الرسائل ================= */

class _EmptyView extends StatelessWidget {
  final _Palette colors;
  const _EmptyView({required this.colors});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.forum_rounded, color: colors.textWeak.withOpacity(.6), size: 56),
        const SizedBox(height: 10),
        Text('ابدأ المحادثة الآن', style: TextStyle(color: colors.textWeak)),
      ]),
    );
  }
}

class _DateDivider extends StatelessWidget {
  final String text;
  final _Palette colors;
  const _DateDivider({required this.text, required this.colors});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(child: Divider(color: colors.textWeak.withOpacity(.2))),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: colors.chipFill,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.chipBorder),
            ),
            child: Text(
              text,
              style: TextStyle(color: _kPrimary, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          Expanded(child: Divider(color: colors.textWeak.withOpacity(.2))),
        ],
      ),
    );
  }
}

class _SystemNote extends StatelessWidget {
  final String text;
  final String time;
  final _Palette colors;
  const _SystemNote({required this.text, required this.time, required this.colors});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.chipFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.chipBorder),
            ),
            child: Text(text, textAlign: TextAlign.center,
                style: TextStyle(color: colors.textStrong, fontSize: 13, height: 1.4)),
          ),
          const SizedBox(height: 4),
          Text(time, style: TextStyle(color: colors.textWeak, fontSize: 11)),
        ],
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  final bool mine;
  final Widget? avatar;
  final Widget bubble;
  const _ChatRow({required this.mine, required this.bubble, this.avatar});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: mine ? 60 : 8,
        end: mine ? 8 : 60,
        top: 4,
        bottom: 4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!mine) avatar ?? const SizedBox(width: 34, height: 34),
          if (!mine) const SizedBox(width: 8),
          Flexible(child: bubble),
          if (mine) const SizedBox(width: 8),
          if (mine) const _MineTick(),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final _Palette colors;
  const _Avatar({required this.colors});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34, height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: colors.textWeak.withOpacity(.25)),
        gradient: LinearGradient(
          colors: [colors.bgPanel2, colors.bgPanel1],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
      ),
      child: Icon(Icons.person, size: 18, color: colors.textWeak),
    );
  }
}

class _MineTick extends StatelessWidget {
  const _MineTick();
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white12),
      ),
      child: const Icon(Icons.check_rounded, size: 14, color: Colors.white70),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final String text;
  final String time;
  final bool mine;
  final _Palette colors;
  const _MessageBubble({required this.text, required this.time, required this.mine, required this.colors});

  @override
  Widget build(BuildContext context) {
    final gradient = mine
        ? const LinearGradient(colors: [_kPrimary2, _kPrimary],
        begin: Alignment.topRight, end: Alignment.bottomLeft)
        : LinearGradient(colors: [colors.bgPanel2.withOpacity(.7), colors.bgPanel1.withOpacity(.6)],
        begin: Alignment.topLeft, end: Alignment.bottomRight);
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: mine ? const Radius.circular(16) : const Radius.circular(6),
      bottomRight: mine ? const Radius.circular(6) : const Radius.circular(16),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: gradient,
        border: mine ? null : Border.all(color: colors.bubbleOutline),
        boxShadow: [
          if (mine)
            BoxShadow(color: _kPrimary.withOpacity(.25), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onLongPress: () {
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('تم نسخ الرسالة'), duration: Duration(seconds: 1),
              ));
            },
            child: Text(
              text,
              textAlign: mine ? TextAlign.right : TextAlign.left,
              style: TextStyle(
                color: mine ? Colors.white : colors.textStrong,
                fontSize: 15, height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.access_time, size: 12, color: mine ? Colors.white70 : colors.textWeak),
              const SizedBox(width: 4),
              Text(time, style: TextStyle(color: mine ? Colors.white70 : colors.textWeak, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

/* ================== صورة / ملف ================== */

class _ImageBubble extends StatelessWidget {
  final String url;
  final String time;
  final bool mine;
  final _Palette colors;
  const _ImageBubble({required this.url, required this.time, required this.mine, required this.colors});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ImageViewer(url: url))),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              children: [
                Container(
                  constraints: const BoxConstraints(maxWidth: 280, minWidth: 120, minHeight: 120),
                  color: colors.bgPanel1.withOpacity(.4),
                  child: Image.network(
                    url,
                    fit: BoxFit.cover,
                    loadingBuilder: (_, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return SizedBox(
                        height: 180, width: 260,
                        child: Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation(_kPrimary))),
                      );
                    },
                    errorBuilder: (_, __, ___) => SizedBox(
                      height: 180, width: 260,
                      child: Center(child: Icon(Icons.broken_image_rounded, color: colors.textWeak)),
                    ),
                  ),
                ),
                Positioned(
                  right: 8, bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black54, borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      children: const [
                        Icon(Icons.zoom_in_rounded, size: 14, color: Colors.white),
                        SizedBox(width: 4),
                        Text('عرض', style: TextStyle(color: Colors.white, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.access_time, size: 12, color: colors.textWeak),
            const SizedBox(width: 4),
            Text(time, style: TextStyle(color: colors.textWeak, fontSize: 11)),
          ],
        ),
      ],
    );
  }
}

class _FileBubble extends StatelessWidget {
  final String url;
  final String filename;
  final String time;
  final bool mine;
  final _Palette colors;
  const _FileBubble({
    required this.url,
    required this.filename,
    required this.time,
    required this.mine,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final name = filename.isEmpty ? Uri.parse(url).pathSegments.last : filename;
    return Container(
      decoration: BoxDecoration(
        color: colors.chipFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.chipBorder),
      ),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      child: Column(
        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.insert_drive_file_rounded, size: 18, color: _kPrimary),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, color: colors.textStrong)),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'فتح',
                onPressed: () async {
                  final u = Uri.parse(url);
                  if (await canLaunchUrl(u)) {
                    await launchUrl(u, mode: LaunchMode.externalApplication);
                  } else {
                    Clipboard.setData(ClipboardData(text: url));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الرابط')));
                  }
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.access_time, size: 12, color: colors.textWeak),
              const SizedBox(width: 4),
              Text(time, style: TextStyle(color: colors.textWeak, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

/* ================= عارض الصور ================= */

class _ImageViewer extends StatelessWidget {
  final String url;
  const _ImageViewer({required this.url});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.transparent, iconTheme: const IconThemeData(color: Colors.white)),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5, maxScale: 5,
          child: Image.network(url, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

/* ================= شريط الإدخال ================= */

class _GlassInputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool enabled;
  final bool isTyping;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final _Palette colors;

  const _GlassInputBar({
    required this.controller,
    required this.enabled,
    required this.isTyping,
    required this.onSend,
    required this.onAttach,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          decoration: BoxDecoration(
            color: colors.glassFill,
            border: Border.all(color: colors.glassBorder),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                onPressed: enabled ? onAttach : null,
                icon: const Icon(Icons.attach_file_rounded),
                color: enabled ? _kPrimary : Colors.grey,
                tooltip: 'إرفاق',
              ),
              const SizedBox(width: 4),
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  style: TextStyle(color: colors.textStrong),
                  cursorColor: _kPrimary,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  maxLines: 4,
                  minLines: 1,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: enabled ? 'اكتب رسالتك...' : 'سجّل دخولك لبدء الدردشة',
                    hintStyle: TextStyle(color: colors.textWeak),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 46, width: 46,
                child: ElevatedButton(
                  onPressed: enabled && isTyping ? onSend : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    disabledBackgroundColor: _kPrimary.withOpacity(.35),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: EdgeInsets.zero, elevation: 0,
                  ),
                  child: const Icon(Icons.send_rounded, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ================= كبسولات الاتصال ================= */

class _ContactPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final _Palette colors;

  const _ContactPill({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.color,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withOpacity(.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(.45)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ================= زر “انزل لآخر رسالة” ================= */

class _JumpToBottom extends StatelessWidget {
  final VoidCallback onTap;
  final _Palette colors;
  const _JumpToBottom({required this.onTap, required this.colors});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: colors.chipFill,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.keyboard_arrow_down_rounded, color: _kPrimary, size: 18),
              const SizedBox(width: 4),
              Text('آخر رسالة', style: TextStyle(color: _kPrimary, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

/* ================= مؤشر “يكتب الآن…” ================= */

class _TypingDots extends StatefulWidget {
  final _Palette colors;
  const _TypingDots({required this.colors});
  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  }
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.chipFill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.chipBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          return AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final t = (_c.value + i / 3) % 1.0;
              final scale = 0.6 + 0.4 * (1 - ((t * 2 - 1).abs()));
              final opacity = 0.5 + 0.5 * (1 - ((t * 2 - 1).abs()));
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    scale: scale,
                    child: const _Dot(),
                  ),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot();
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6, height: 6,
      decoration: const BoxDecoration(
        color: _kPrimary, shape: BoxShape.circle,
      ),
    );
  }
}

/* ================= Helpers ================= */

class _UrlResult {
  final String url;
  final String? name;
  _UrlResult({required this.url, this.name});
}
