// lib/signals_page.dart
// التوصيات: سعر الآن لايف + P/L pips داخل الكارت + تغيير الحالة تلقائي عند لمس TP/SL
// تحديثات الأداء: لكل رمز Lane (ValueListenable) لتحديث الحقول الحيّة فقط.

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/* ===================== ثوابت ===================== */
const _kPrimary = Color(0xFF6A0DAD);
const _kBg = Color(0xFFF6F7FB);
const _kStatuses = ["الكل", "جارية", "حققت ربح", "ضربت وقف"];

/* ===================== Helpers ===================== */
String formatDateHuman(dynamic createdAt) {
  DateTime dt;
  if (createdAt is Timestamp) {
    dt = createdAt.toDate();
  } else if (createdAt is int) {
    dt = DateTime.fromMillisecondsSinceEpoch(createdAt);
  } else if (createdAt is String) {
    dt = DateTime.tryParse(createdAt) ?? DateTime.now();
  } else {
    dt = DateTime.now();
  }
  String two(int n) => n.toString().padLeft(2, '0');
  return "${two(dt.day)}-${two(dt.month)}-${dt.year}  ${two(dt.hour)}:${two(dt.minute)}";
}

double? _toDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim());
}

double? _parseFirstNumber(dynamic any) {
  if (any == null) return null;
  if (any is num) return any.toDouble();
  final s = any.toString();
  final m = RegExp(r'[-+]?\d*\.?\d+(?:[eE][-+]?\d+)?').firstMatch(s);
  if (m == null) return null;
  return double.tryParse(m.group(0)!);
}

String normalizePair(String? s) {
  if (s == null) return '';
  return s.toUpperCase().replaceAll(RegExp(r'[\s_/\\\-]+'), '');
}

double pipSize(String sym) {
  final u = sym.toUpperCase();
  if (u.contains('JPY')) return 0.01;
  if (u == 'XAUUSD') return 0.1;
  if (u == 'USOIL' || u == 'UKOIL') return 0.01;
  if (u == 'US30' || u == 'US100' || u == 'US500' || u == 'DE40') return 1.0;
  return 0.0001;
}

String fmtPrice(String sym, num p) {
  final s = sym.toUpperCase();
  if (s.contains('JPY')) return p.toStringAsFixed(3);
  if (s == 'XAUUSD') return p.toStringAsFixed(2);
  if (s == 'USOIL' || s == 'UKOIL') return p.toStringAsFixed(2);
  if (s == 'US30' || s == 'US100' || s == 'US500' || s == 'DE40') return p.toStringAsFixed(0);
  return p.toStringAsFixed(5);
}

String fmtPips(num v) {
  final sign = v >= 0 ? '+' : '−';
  final abs = v.abs();
  return abs == abs.floorToDouble()
      ? '$sign${abs.toStringAsFixed(0)} pip'
      : '$sign${abs.toStringAsFixed(1)} pip';
}

/* ===================== Yahoo (تحويل/جلب) ===================== */
String? _toYahoo(String sym) {
  final s = normalizePair(sym);
  if (RegExp(r'^[A-Z]{6}$').hasMatch(s)) return '$s=X';
  if (s == 'XAUUSD') return 'XAUUSD=X';
  if (s == 'UKOIL' || s == 'BRENT') return 'BZ=F';
  if (s == 'USOIL' || s == 'WTI' || s == 'CL') return 'CL=F';
  if (s == 'US30') return '^DJI';
  if (s == 'US500') return '^GSPC';
  if (s == 'US100' || s == 'NAS100' || s == 'NDX') return '^NDX';
  if (s == 'DE40' || s == 'DAX' || s == 'GER40') return '^GDAXI';
  return null;
}

String _fromYahoo(String y) {
  switch (y) {
    case '^DJI': return 'US30';
    case '^GSPC': return 'US500';
    case '^NDX': return 'US100';
    case '^GDAXI': return 'DE40';
    case 'BZ=F': return 'UKOIL';
    case 'CL=F': return 'USOIL';
    default: return y.endsWith('=X') ? y.replaceAll('=X', '') : y;
  }
}

class LivePrice {
  final String symbol;
  final double price;
  final DateTime ts;
  LivePrice({required this.symbol, required this.price, required this.ts});
}

class YahooPoller {
  Future<Map<String, LivePrice>> fetch(List<String> symbols) async {
    final mapped = <String>[];
    final back = <String, String>{};
    for (final s in symbols) {
      final m = _toYahoo(s);
      if (m != null) { mapped.add(m); back[m] = normalizePair(s); }
    }
    if (mapped.isEmpty) return {};
    final url = 'https://query1.finance.yahoo.com/v7/finance/quote?symbols=${Uri.encodeComponent(mapped.join(','))}';
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) throw Exception('Yahoo ${res.statusCode}');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (data['quoteResponse']?['result'] as List?) ?? [];
    final now = DateTime.now();
    final out = <String, LivePrice>{};
    for (final it in list) {
      final m = it as Map<String, dynamic>;
      final ysym = (m['symbol'] ?? '').toString();
      final base = back[ysym] ?? _fromYahoo(ysym);
      final price = (m['regularMarketPrice'] ?? m['postMarketPrice']);
      if (price == null) continue;
      out[base] = LivePrice(symbol: base, price: (price as num).toDouble(), ts: now);
    }
    return out;
  }
}

/* ===================== LiveTicker lanes ===================== */
class LiveTicker extends ChangeNotifier {
  LiveTicker(Set<String> symbols) : _symbols = {...symbols} {
    for (final s in _symbols) { _lanes[s] = ValueNotifier<LivePrice?>(null); }
  }

  final _poller = YahooPoller();
  Set<String> _symbols;
  final Map<String, ValueNotifier<LivePrice?>> _lanes = {};
  Timer? _tm;

  void syncSymbols(Set<String> newSet) {
    for (final s in newSet) { _lanes.putIfAbsent(s, () => ValueNotifier<LivePrice?>(null)); }
    for (final s in _symbols.toList()) {
      if (!newSet.contains(s)) { _lanes[s]?.dispose(); _lanes.remove(s); }
    }
    _symbols = {...newSet};
  }

  ValueListenable<LivePrice?> laneFor(String symbol) =>
      _lanes.putIfAbsent(normalizePair(symbol), () => ValueNotifier<LivePrice?>(null));

  Future<void> start() async {
    await _pull();
    _tm?.cancel();
    _tm = Timer.periodic(const Duration(seconds: 6), (_) => _pull());
  }

  Future<void> _pull() async {
    if (_symbols.isEmpty) return;
    try {
      final res = await _poller.fetch(_symbols.toList());
      if (res.isEmpty) return;
      for (final s in _symbols) {
        final newPrice = res[s];
        final notifier = _lanes[s];
        if (newPrice != null && notifier != null) {
          final old = notifier.value;
          if (old == null || old.price != newPrice.price) notifier.value = newPrice;
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _tm?.cancel();
    for (final v in _lanes.values) { v.dispose(); }
    super.dispose();
  }
}

/* ===================== Signals Page ===================== */
class SignalsPage extends StatefulWidget {
  const SignalsPage({super.key});
  @override
  State<SignalsPage> createState() => _SignalsPageState();
}

class _SignalsPageState extends State<SignalsPage> {
  String filter = "الكل";
  LiveTicker? _ticker;
  Set<String> _lastSyms = {};

  Color _statusColor(String? s) {
    switch (s) {
      case "جارية": return const Color(0xFFFFA000);
      case "حققت ربح": return const Color(0xFF2E7D32);
      case "ضربت وقف": return const Color(0xFFC62828);
      default: return Colors.grey;
    }
  }
  IconData _statusIcon(String? s) {
    switch (s) {
      case "جارية": return Icons.hourglass_top_rounded;
      case "حققت ربح": return Icons.trending_up_rounded;
      case "ضربت وقف": return Icons.trending_down_rounded;
      default: return Icons.info_rounded;
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final coll = FirebaseFirestore.instance.collection('signals');
    final Stream<QuerySnapshot> stream = (filter == "الكل")
        ? coll.orderBy('createdAt', descending: true).snapshots()
        : coll.where('status', isEqualTo: filter).snapshots();

    return Scaffold(
      backgroundColor: _kBg,
      appBar: const _ModernAppBar(title: "💹 التوصيات"),
      body: LayoutBuilder(
        builder: (context, cons) {
          final w = cons.maxWidth;
          final isGrid = w >= 900;
          final cols = w >= 1400 ? 3 : (w >= 900 ? 2 : 1);
          const maxContentWidth = 1200.0;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxContentWidth),
              child: Column(
                children: [
                  _FilterBar(
                    selected: filter,
                    onSelect: (s) => setState(() => filter = s),
                    colorOf: (s) => _statusColor(s == "الكل" ? "" : s),
                    iconOf: _statusIcon,
                  ),
                  Expanded(
                    child: StreamBuilder<QuerySnapshot>(
                      stream: stream,
                      builder: (_, snap) {
                        if (snap.connectionState == ConnectionState.waiting) return const _SkeletonList();
                        if (snap.hasError) return _ErrorState(message: "حدث خطأ: ${snap.error}");

                        final docs = (snap.data?.docs.toList() ?? []);
                        if (filter != "الكل") {
                          docs.sort((a, b) {
                            int ta = 0, tb = 0;
                            final va = a.get('createdAt'); final vb = b.get('createdAt');
                            if (va is Timestamp) ta = va.millisecondsSinceEpoch; else if (va is int) ta = va;
                            if (vb is Timestamp) tb = vb.millisecondsSinceEpoch; else if (vb is int) tb = vb;
                            return tb.compareTo(ta);
                          });
                        }
                        if (docs.isEmpty) return const _EmptyState();

                        // جهّز الرموز لتيكر الأسعار:
                        final syms = <String>{};
                        for (final d in docs) {
                          final m = d.data();
                          if (m is! Map<String, dynamic>) continue;
                          final pair = normalizePair((m['pair'] ?? m['symbol'] ?? '').toString());
                          if (pair.isNotEmpty) syms.add(pair);
                        }

                        // شغّل/حدّث التيكر
                        if (syms.isNotEmpty) {
                          if (_ticker == null) {
                            _ticker = LiveTicker(syms)..start();
                            _lastSyms = syms;
                          } else if (syms.length != _lastSyms.length || !syms.containsAll(_lastSyms)) {
                            _ticker!.syncSymbols(syms);
                            _lastSyms = syms;
                          }
                        }

                        Widget item(int i) => _safeSignalCard(
                          docs[i],
                          lane: _ticker?.laneFor(
                            normalizePair((docs[i].get('pair') ?? docs[i].get('symbol') ?? '').toString()),
                          ),
                        );

                        final list = isGrid
                            ? GridView.builder(
                          padding: const EdgeInsets.all(12),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            mainAxisExtent: 220,
                          ),
                          itemCount: docs.length,
                          itemBuilder: (_, i) => item(i),
                        )
                            : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 22),
                          itemCount: docs.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) => item(i),
                        );

                        return Column(
                          children: [
                            const _LiveHeader(
                              isLive: true,
                              count: 0,
                              sourceLabel: 'تغذية الأسعار',
                              sourceIcon: Icons.show_chart_rounded,
                            ),
                            const Divider(height: 1, color: Color(0xFFECECF3)),
                            Expanded(
                              child: ScrollConfiguration(
                                behavior: const _NoGlowBehavior(),
                                child: Scrollbar(thumbVisibility: kIsWeb, child: list),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _safeSignalCard(
      QueryDocumentSnapshot doc, {
        ValueListenable<LivePrice?>? lane,
      }) {
    try {
      final m = (doc.data() as Map<String, dynamic>?);
      if (m == null) return const SizedBox.shrink();
      return RepaintBoundary(
        child: _SignalCard(
          ref: doc.reference,
          data: m,
          lane: lane,
          statusColor: _statusColor,
          statusIcon: _statusIcon,
        ),
      );
    } catch (e, st) {
      debugPrint('SignalCard build error: $e\n$st');
      return const SizedBox.shrink();
    }
  }
}

/* ===================== AppBar ===================== */
class _ModernAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  const _ModernAppBar({required this.title});
  @override
  Size get preferredSize => const Size.fromHeight(64);
  @override
  Widget build(BuildContext context) {
    return AppBar(
      elevation: 0, centerTitle: true,
      backgroundColor: Colors.white, foregroundColor: Colors.black87,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
      bottom: const PreferredSize(preferredSize: Size.fromHeight(8), child: _AppBarGradientLine()),
    );
  }
}
class _AppBarGradientLine extends StatelessWidget {
  const _AppBarGradientLine();
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 8,
      child: const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEEE7FF), Color(0xFFD7C8FF)],
            begin: Alignment.centerLeft, end: Alignment.centerRight,
          ),
        ),
      ),
    );
  }
}

/* ===================== Filter Bar ===================== */
class _FilterBar extends StatelessWidget {
  final String selected;
  final void Function(String) onSelect;
  final Color Function(String?) colorOf;
  final IconData Function(String?) iconOf;
  const _FilterBar({required this.selected, required this.onSelect, required this.colorOf, required this.iconOf});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(bottom: BorderSide(color: Color(0xFFECECF3))),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 12, offset: const Offset(0, 8))],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _kStatuses.map((s) {
            final isSelected = s == selected;
            final c = colorOf(s == "الكل" ? "" : s);
            return Padding(
              padding: const EdgeInsetsDirectional.only(end: 8.0),
              child: ChoiceChip(
                label: Text(s),
                selected: isSelected,
                avatar: s == "الكل"
                    ? const Icon(Icons.filter_alt_outlined, size: 18)
                    : Icon(iconOf(s), size: 18, color: isSelected ? Colors.white : c),
                selectedColor: c,
                backgroundColor: Colors.grey.shade100,
                labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.black87, fontWeight: FontWeight.w700),
                onSelected: (_) => onSelect(s),
                side: BorderSide(color: isSelected ? c : Colors.grey.shade300),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

/* ===================== Header بسيط ===================== */
class _LiveHeader extends StatelessWidget {
  final bool isLive;
  final int count;
  final String sourceLabel;
  final IconData sourceIcon;
  const _LiveHeader({
    required this.isLive,
    required this.count,
    this.sourceLabel = 'تغذية الأسعار',
    this.sourceIcon = Icons.show_chart_rounded,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38, padding: const EdgeInsets.symmetric(horizontal: 12),
      color: Colors.white,
      child: Row(
        children: [
          _BlinkDot(color: isLive ? Colors.green : Colors.orange),
          const SizedBox(width: 6),
          Text(isLive ? 'LIVE Prices' : 'FAST',
              style: TextStyle(color: isLive ? const Color(0xFF0A7A2A) : Colors.orange.shade700, fontWeight: FontWeight.w900)),
          const SizedBox(width: 10),
          const Icon(Icons.sync_rounded, size: 16, color: Colors.black45),
          const SizedBox(width: 6),
          Text('$count رموز', style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w600)),
          const Spacer(),
          Icon(sourceIcon, size: 16, color: Colors.black38),
          const SizedBox(width: 6),
          Text(sourceLabel, style: const TextStyle(color: Colors.black45, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
class _BlinkDot extends StatefulWidget {
  final Color color;
  const _BlinkDot({required this.color});
  @override
  State<_BlinkDot> createState() => _BlinkDotState();
}
class _BlinkDotState extends State<_BlinkDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() { super.initState(); _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true); }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        width: 8, height: 8,
        decoration: BoxDecoration(color: widget.color.withOpacity(.5 + .5 * _c.value), shape: BoxShape.circle),
      ),
    );
  }
}

/* ===================== Signal Card ===================== */
class _SignalCard extends StatefulWidget {
  final DocumentReference ref;
  final Map<String, dynamic> data;
  final ValueListenable<LivePrice?>? lane;
  final Color Function(String?) statusColor;
  final IconData Function(String?) statusIcon;

  const _SignalCard({
    required this.ref,
    required this.data,
    required this.lane,
    required this.statusColor,
    required this.statusIcon,
  });

  @override
  State<_SignalCard> createState() => _SignalCardState();
}

class _SignalCardState extends State<_SignalCard> {
  bool _hover = false;
  bool _updating = false;
  Timer? _debounce;
  String? _autoMarked;

  @override
  void dispose() { _debounce?.cancel(); super.dispose(); }

  void _scheduleAutoUpdate(String targetStatus, double cur) {
    if (_updating) return;
    if (_autoMarked == targetStatus) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (_updating) return;
      setState(() => _updating = true);
      try {
        await widget.ref.update({
          'status': targetStatus,
          'closePrice': cur,
          'closedAt': FieldValue.serverTimestamp(),
          'autoClosed': true,
        });
        _autoMarked = targetStatus;
      } catch (e) {
        debugPrint('Auto status update failed: $e');
      } finally {
        if (mounted) setState(() => _updating = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = (widget.data['status'] ?? '') as String?;
    final pairRaw = (widget.data['pair'] ?? widget.data['symbol'] ?? '-').toString();
    final pair = normalizePair(pairRaw);
    final type = (widget.data['type'] ?? '-').toString();

    final entry = _toDouble(widget.data['entry']) ?? _toDouble(widget.data['from']);
    final toStr = (widget.data['to'] ?? '').toString();
    final slStrRaw = (widget.data['sl'] ?? '').toString();
    final tpStrRaw = (widget.data['tp'] ?? '').toString();
    final createdAt = widget.data['createdAt'];

    final sl = _parseFirstNumber(slStrRaw);
    final tp = _parseFirstNumber(tpStrRaw);

    final sideRaw = (widget.data['side'] ?? widget.data['type'] ?? '').toString().toLowerCase();
    final isBuy = sideRaw.contains('buy') || sideRaw.contains('شراء');
    final isSell = sideRaw.contains('sell') || sideRaw.contains('بيع');

    final sColor = widget.statusColor(status);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        transform: _hover ? (Matrix4.identity()..translate(0.0, -2.0)) : Matrix4.identity(),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFFE9DEFF), Color(0xFFD2C6FF)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
        child: Container(
          margin: const EdgeInsets.all(1),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17), boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(_hover ? .07 : .05), blurRadius: _hover ? 18 : 12, offset: const Offset(0, 10)),
          ]),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // العنوان + الحالة
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _PairBadge(symbol: pairRaw.toUpperCase()),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text("$pairRaw • $type", maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 2),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.calendar_today_rounded, size: 14),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              formatDateHuman(createdAt),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ]),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    FittedBox(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: sColor.withOpacity(.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: sColor),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (_updating)
                            const SizedBox(height: 14, width: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          else
                            Icon(widget.statusIcon(status), color: sColor, size: 16),
                          const SizedBox(width: 6),
                          Text(status ?? "غير معروف", style: TextStyle(color: sColor, fontWeight: FontWeight.bold)),
                          if ((status == "حققت ربح" || status == "ضربت وقف") && _autoMarked != null)
                            const Padding(
                              padding: EdgeInsetsDirectional.only(start: 6),
                              child: Icon(Icons.bolt_rounded, size: 16, color: Colors.amber),
                            ),
                        ]),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // تفاصيل الأسعار (Entry / Now لايف / نطاق)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (entry != null) _chip(icon: Icons.login_rounded, label: 'Entry ${fmtPrice(pair, entry)}'),
                          // ---- Now (لايف) Chip داخل الكارت ----
                          _LiveNowChip(
                            lane: widget.lane,
                            symbol: pair,
                            builder: (price) => 'Now ${price == null ? '—' : fmtPrice(pair, price)}',
                          ),
                          if (toStr.isNotEmpty) _chip(icon: Icons.swap_horiz_rounded, label: 'نطاق: ${widget.data['from']} → $toStr'),
                        ],
                      ),
                    ),

                    // صندوق P/L pips لايف
                    ValueListenableBuilder<LivePrice?>(
                      valueListenable: widget.lane ?? ValueNotifier<LivePrice?>(null),
                      builder: (_, live, __) {
                        final cur = live?.price;
                        // حساب P/L
                        double? pips;
                        if (entry != null && cur != null && (isBuy || isSell)) {
                          final pip = pipSize(pair);
                          final diff = isBuy ? (cur - entry) : (entry - cur);
                          pips = diff / pip;
                        }

                        // لمس TP/SL => تحديث الحالة تلقائي
                        if (cur != null && (isBuy || isSell) && status != "حققت ربح" && status != "ضربت وقف") {
                          bool hitTp = false, hitSl = false;
                          if (tp != null) hitTp = (isBuy && cur >= tp) || (isSell && cur <= tp);
                          if (sl != null) hitSl = (isBuy && cur <= sl) || (isSell && cur >= sl);
                          if (hitTp) _scheduleAutoUpdate("حققت ربح", cur);
                          else if (hitSl) _scheduleAutoUpdate("ضربت وقف", cur);
                        }

                        final up = (pips ?? 0) >= 0;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: (up ? Colors.green : Colors.red).withOpacity(.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: (up ? Colors.green : Colors.red).withOpacity(.2)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                pips == null ? '—' : fmtPips(pips),
                                style: TextStyle(
                                  color: up ? const Color(0xFF0A7A2A) : Colors.red.shade700,
                                  fontWeight: FontWeight.w900, fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                cur == null ? '—' : fmtPrice(pair, cur),
                                style: const TextStyle(
                                  fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 12, color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // SL / TP
                Wrap(
                  spacing: 8, runSpacing: 8,
                  children: [
                    if (slStrRaw.isNotEmpty) _chip(icon: Icons.shield_moon_outlined, label: 'SL: $slStrRaw'),
                    if (tpStrRaw.isNotEmpty) _chip(icon: Icons.flag_rounded, label: 'TP: $tpStrRaw'),
                  ],
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip({required IconData icon, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.black12),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: Colors.black87),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
      ]),
    );
  }
}

/* ==== Chip يعرض السعر الآن لايف ==== */
class _LiveNowChip extends StatelessWidget {
  final ValueListenable<LivePrice?>? lane;
  final String symbol;
  final String Function(double?) builder;
  const _LiveNowChip({required this.lane, required this.symbol, required this.builder});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LivePrice?>(
      valueListenable: lane ?? ValueNotifier<LivePrice?>(null),
      builder: (_, live, __) {
        final price = live?.price;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(.04),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black12),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.price_change_rounded, size: 14, color: Colors.black87),
            const SizedBox(width: 6),
            Text(builder(price), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
          ]),
        );
      },
    );
  }
}

/* ===================== أجزاء UI مساعدة ===================== */
class _PairBadge extends StatelessWidget {
  final String symbol;
  const _PairBadge({required this.symbol});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34, height: 34,
      decoration: BoxDecoration(
        color: _kPrimary.withOpacity(.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kPrimary.withOpacity(.3)),
      ),
      alignment: Alignment.center,
      child: Text(symbol.length > 6 ? symbol.substring(0, 6) : symbol, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
    );
  }
}

class _SkeletonList extends StatelessWidget {
  const _SkeletonList();
  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => const _SkeletonCard(),
    );
  }
}
class _SkeletonCard extends StatefulWidget {
  const _SkeletonCard();
  @override
  State<_SkeletonCard> createState() => _SkeletonCardState();
}
class _SkeletonCardState extends State<_SkeletonCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() { super.initState(); _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true); }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final base = Colors.grey.shade300; final highlight = Colors.grey.shade100;
        Color lerp(Color a, Color b, double t) => Color.lerp(a, b, t)!;
        return Container(
          height: 210,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(colors: [lerp(base, highlight, _c.value), base]),
          ),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.inbox_rounded, size: 48, color: Colors.black26),
        SizedBox(height: 10),
        Text("لا توجد توصيات", style: TextStyle(fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  const _ErrorState({required this.message});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xFFFFE9E9), borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFFC1C1))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFC62828)),
          const SizedBox(width: 10),
          Flexible(child: Text(message, style: const TextStyle(color: Color(0xFF7A1F1F), fontWeight: FontWeight.w700))),
        ]),
      ),
    );
  }
}

class _NoGlowBehavior extends ScrollBehavior {
  const _NoGlowBehavior();
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}
