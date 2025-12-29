import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class WebVideoFallback extends StatelessWidget {
  final String url;
  final String title;
  final String? reason;

  const WebVideoFallback({
    super.key,
    required this.url,
    required this.title,
    this.reason,
  });

  bool get _isHls => url.toLowerCase().endsWith('.m3u8');

  @override
  Widget build(BuildContext context) {
    final html = _isHls ? _hlsHtml(url) : _mp4Html(url);
    final dataUrl = Uri.dataFromString(
      html,
      mimeType: 'text/html',
      encoding: utf8, // ✅
    );

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(dataUrl);

    return Scaffold(
      appBar: AppBar(
        title: Text("$title (بديل)"),
        bottom: reason == null
            ? null
            : PreferredSize(
          preferredSize: const Size.fromHeight(28),
          child: Container(
            width: double.infinity,
            color: Colors.black12,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              "Fallback: ${reason!}",
              style: const TextStyle(fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
      body: WebViewWidget(controller: controller),
    );
  }

  String _mp4Html(String src) => '''
<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
<style>html,body{margin:0;padding:0;height:100%}video{width:100%;height:100%;background:#000}</style>
</head><body>
<video controls autoplay playsinline src="$src"></video>
</body></html>
''';

  String _hlsHtml(String src) => '''
<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
<script src="https://cdn.jsdelivr.net/npm/hls.js@latest"></script>
<style>html,body{margin:0;padding:0;height:100%}video{width:100%;height:100%;background:#000}</style>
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
