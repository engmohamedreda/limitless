// live_trading_page_fix.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// ===== 1) الأزواج اللي حدّدتها (مع تصحيح تلقائي) =====
const List<String> kPairsRaw = [
  'xauusd',
  'ut100',        // -> US100
  'dex40',        // -> DE40
  'us500',
  'ukoilbrent',   // -> UKOIL (Brent)
  'nzdusd',
  'eurgbp',
  'eurjpy',
  'gbpjpy_usdjpy',// سنفكها لزوجين
  'audusd',
  'usdchf',
  'usdcad',
  'gpbusd',       // -> GBPUSD
  'eurusd',
  'xauusd',
];

/// ===== 2) تحويل الاسم الخام لرمز TradingView =====
String toTradingViewSymbol(String raw) {
  String s = raw.toLowerCase().replaceAll(RegExp(r'[\s_\-]+'), '');

  if (s == 'ut100' || s == 'us100' || s == 'nas100') return 'TVC:US100';
  if (s == 'dex40' || s == 'de40' || s == 'ger40' || s == 'dax') return 'TVC:DE40';
  if (s == 'us30' || s == 'dji' || s == 'dowjones') return 'TVC:US30';
  if (s == 'us500' || s == 'sp500' || s == 'spx') return 'TVC:US500';
  if (s == 'ukoilbrent' || s == 'brent' || s == 'ukoil') return 'TVC:UKOIL';
  if (s == 'wti' || s == 'usoil' || s == 'xtiusd') return 'TVC:USOIL';
  if (s == 'xauusd' || s == 'gold') return 'OANDA:XAUUSD';

  if (s == 'gpbusd') s = 'gbpusd'; // تصحيح شائع

  final fxPairs = <String>{
    'eurusd','eurgbp','eurjpy','gbpusd','gbpjpy','usdjpy',
    'nzdusd','audusd','usdchf','usdcad'
  };
  if (fxPairs.contains(s)) return 'FX:${s.toUpperCase()}';

  if (RegExp(r'^[a-z]{6}$').hasMatch(s)) return 'FX:${s.toUpperCase()}';

  return s.toUpperCase(); // fallback
}

List<String> expandPossiblyCombined(String raw) {
  final parts = raw.split(RegExp(r'[\s_\-]+')).where((e) => e.trim().isNotEmpty).toList();
  if (parts.length <= 1) return [raw];
  return parts;
}

/// ===== 3) صفحة التداول المباشر (نسخة ثابتة وموثوقة) =====
class LiveTradingPage extends StatefulWidget {
  const LiveTradingPage({super.key});
  @override
  State<LiveTradingPage> createState() => _LiveTradingPageState();
}

class _LiveTradingPageState extends State<LiveTradingPage> {
  late final WebViewController _web;
  late final List<String> _labels;
  late final List<String> _symbols;
  String? _selectedSymbol;
  String _interval = '15';   // 1, 5, 15, 60, 240, D
  bool _dark = true;         // ثيم

  final _frames = const [
    ('M1', '1'),
    ('M5', '5'),
    ('M15', '15'),
    ('H1', '60'),
    ('H4', '240'),
    ('D1', 'D'),
  ];

  @override
  void initState() {
    super.initState();

    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..setNavigationDelegate(NavigationDelegate(
        onWebResourceError: (err) {
          // لو في جهاز حظره — جرّب لاحقًا نسخة tv.js أو افتح من متصفح خارجي
          debugPrint('Web error: ${err.errorCode} ${err.description}');
        },
      ));

    // 1) فك العناصر المدموجة
    final expanded = <String>[];
    for (final r in kPairsRaw) {
      expanded.addAll(expandPossiblyCombined(r));
    }

    // 2) إزالة التكرارات
    final seen = <String>{};
    final normalized = <String>[];
    for (final x in expanded) {
      final key = x.toLowerCase().replaceAll(RegExp(r'[\s_\-]+'), '');
      if (seen.add(key)) normalized.add(x);
    }

    // 3) labels + symbols
    _labels = normalized.map((e) {
      final u = e.toUpperCase().replaceAll(RegExp(r'[_\s\-]+'), '');
      if (RegExp(r'^[A-Z]{6}$').hasMatch(u)) {
        return '${u.substring(0, 3)}/${u.substring(3)}';
      }
      return u;
    }).toList();
    _symbols = normalized.map(toTradingViewSymbol).toList();

    if (_symbols.isNotEmpty) _selectedSymbol = _symbols.first;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_selectedSymbol != null) _loadEmbed(_selectedSymbol!, _interval, _dark);
    });
  }

  // ==== 4) HTML Embed موثوق (Ticker + Advanced Chart) ====
  Future<void> _loadEmbed(String symbol, String interval, bool dark) async {
    final theme = dark ? 'dark' : 'light';
    final tapeList = [
      symbol,
      'TVC:US100','TVC:US500','TVC:US30',
      'FX:EURUSD','FX:GBPUSD','FX:USDJPY',
      'TVC:UKOIL','TVC:USOIL','OANDA:XAUUSD',
    ].toSet().toList();

    final html = '''
<!DOCTYPE html><html lang="ar">
<head>
<meta charset="UTF-8" /><meta name="viewport" content="width=device-width,initial-scale=1" />
<title>Live Trading</title>
<style>
  html,body{height:100%;margin:0;background:transparent}
  #wrap{position:absolute;inset:0;display:flex;flex-direction:column;gap:8px}
  .glass{background:rgba(255,255,255,0.08);border:1px solid rgba(255,255,255,0.16);border-radius:14px;overflow:hidden}
  #ticker{height:42px}
  #chart{flex:1;min-height:0}
</style>
</head>
<body>
<div id="wrap">
  <div id="ticker" class="glass"></div>
  <div id="chart" class="glass"></div>
</div>

<!-- Ticker Tape -->
<script src="https://s3.tradingview.com/external-embedding/embed-widget-ticker-tape.js" async>
${jsonEncode({
      "symbols": tapeList.map((s) => {"proName": s, "title": s}).toList(),
      "showSymbolLogo": false,
      "colorTheme": theme,
      "isTransparent": true,
      "displayMode": "adaptive",
      "locale": "ar"
    })}
</script>

<!-- Advanced Chart -->
<script src="https://s3.tradingview.com/external-embedding/embed-widget-advanced-chart.js" async>
${jsonEncode({
      "symbol": symbol,
      "interval": interval,
      "timezone": "Etc/UTC",
      "theme": theme,
      "style": "1",
      "locale": "ar",
      "withdateranges": true,
      "hide_side_toolbar": false,
      "allow_symbol_change": true
    })}
</script>
</body></html>
''';

    final data = Uri.dataFromString(html, mimeType: 'text/html', encoding: utf8);
    await _web.loadRequest(data);
  }

  void _apply() {
    final s = _selectedSymbol;
    if (s == null) return;
    _loadEmbed(s, _interval, _dark);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final items = List.generate(_symbols.length, (i) => DropdownMenuItem(
      value: _symbols[i],
      child: Text(_labels[i], maxLines: 1, overflow: TextOverflow.ellipsis),
    ));

    return Scaffold(
      backgroundColor: const Color(0xFF0E0F17),
      body: Column(
        children: [
          // ====== هيدر فخم: Dropdown + أطر زمنية + تبديل ثيم ======
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(
                    colors: [Color(0x44222233), Color(0x33222233)],
                    begin: Alignment.topLeft, end: Alignment.bottomRight,
                  ),
                  border: Border.all(color: Colors.white10),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, 10))],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.show_chart, color: Colors.white),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text("📈 تداول مباشر",
                            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ),
                        IconButton(
                          tooltip: _dark ? 'وضع فاتح' : 'وضع داكن',
                          onPressed: () { _dark = !_dark; _apply(); },
                          icon: Icon(_dark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined, color: Colors.white),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        // الأزواج
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _selectedSymbol,
                            items: items,
                            dropdownColor: const Color(0xFF1A1C27),
                            onChanged: (v) => setState(() => _selectedSymbol = v),
                            onSaved: (_) => _apply(),
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              labelText: 'الزوج / الأصل',
                              labelStyle: const TextStyle(color: Colors.white70),
                              filled: true,
                              fillColor: const Color(0xFF151723),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Colors.white24),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Colors.white24),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFF6A0DAD), width: 2),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // أطر زمنية (Scrollable يمنع Overflow)
                        Flexible(
                          child: SizedBox(
                            height: 44,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _frames.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 8),
                              itemBuilder: (_, i) {
                                final (label, val) = _frames[i];
                                final sel = _interval == val;
                                return ChoiceChip(
                                  label: Text(label, style: TextStyle(
                                    color: sel ? Colors.white : Colors.white70,
                                    fontWeight: FontWeight.w800,
                                  )),
                                  selected: sel,
                                  onSelected: (_) { _interval = val; _apply(); },
                                  selectedColor: const Color(0xFF6A0DAD),
                                  backgroundColor: const Color(0xFF151723),
                                  shape: RoundedRectangleBorder(
                                    side: BorderSide(color: sel ? const Color(0xFF6A0DAD) : Colors.white24),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton.icon(
                        onPressed: _apply,
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('تطبيق'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6A0DAD),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ====== WebView (Ticker + Chart) ======
          const SizedBox(height: 4),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
                boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 20, offset: Offset(0, 12))],
                gradient: const LinearGradient(
                  colors: [Color(0x20232A44), Color(0x10232A44)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: WebViewWidget(controller: _web),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
