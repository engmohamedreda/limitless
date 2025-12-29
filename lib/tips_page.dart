import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';

class TipsPage extends StatelessWidget {
  const TipsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tipsRef = FirebaseFirestore.instance.collection('tips').orderBy('createdAt', descending: true);
    return Scaffold(
      appBar: AppBar(title: const Text("🎥 نصائح التداول")),
      body: StreamBuilder<QuerySnapshot>(
        stream: tipsRef.snapshots(),
        builder: (_, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final tips = s.data!.docs;
          if (tips.isEmpty) return const Center(child: Text("لا توجد نصائح بعد"));

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: tips.length,
            itemBuilder: (_, i) {
              final t = tips[i].data() as Map<String, dynamic>;
              return Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 3,
                child: Column(
                  children: [
                    ListTile(
                      title: Text(t['title'], style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(t['desc'] ?? ""),
                    ),
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: _Video(url: t['videoUrl']),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _Video extends StatefulWidget {
  final String url;
  const _Video({required this.url});
  @override
  State<_Video> createState() => _VideoState();
}

class _VideoState extends State<_Video> {
  late VideoPlayerController v;
  ChewieController? c;

  @override
  void initState() {
    super.initState();
    v = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        setState(() {
          c = ChewieController(videoPlayerController: v, autoPlay: false, looping: false);
        });
      });
  }

  @override
  Widget build(BuildContext context) {
    if (c == null) return const Center(child: CircularProgressIndicator());
    return Chewie(controller: c!);
  }

  @override
  void dispose() {
    v.dispose();
    c?.dispose();
    super.dispose();
  }
}
