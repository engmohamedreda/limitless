import 'dart:math' as math;
import 'package:flutter/material.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController(); int _i = 0;

  @override
  Widget build(BuildContext context) {
    final brand = const Color(0xFF6A00FF);
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _page,
                onPageChanged: (v) => setState(() => _i = v),
                children: const [_Candles(), _Breakout(), _Growth()],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(3, (k) {
                final on = _i == k;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  height: 8, width: on ? 28 : 8,
                  decoration: BoxDecoration(
                    color: on ? brand : brand.withOpacity(.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                );
              }),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pushReplacementNamed(context, '/login'),
                    child: const Text('تخطي', style: TextStyle(color: Colors.black)),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: brand,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    ),
                    onPressed: () {
                      if (_i < 2) {
                        _page.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
                      } else {
                        Navigator.pushReplacementNamed(context, '/login');
                      }
                    },
                    child: Text(_i == 2 ? 'ابدأ' : 'التالي'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

/* ------ Slide 1: شموع ------- */
class _Candles extends StatefulWidget { const _Candles({super.key}); @override State<_Candles> createState() => _CandlesState(); }
class _CandlesState extends State<_Candles> with SingleTickerProviderStateMixin {
  late final AnimationController _c; @override void initState(){super.initState(); _c=AnimationController(vsync:this,duration:const Duration(milliseconds:2000))..repeat();}
  @override void dispose(){_c.dispose(); super.dispose();}
  @override Widget build(BuildContext context){
    return _Tpl(
      title:'نبض السوق', desc:'راقب الشموع لحظة بلحظة وادخل عند الإشارة الأقوى.',
      child: AnimatedBuilder(animation:_c, builder:(_,__)=>CustomPaint(painter:_CandlesPainter(_c.value), size: const Size(double.infinity, 280))),
    );
  }
}
class _CandlesPainter extends CustomPainter{
  final double t; _CandlesPainter(this.t);
  @override void paint(Canvas c, Size s){
    final bg = Paint()..color=const Color(0xFFF7F7FA);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(16,16,s.width-32,s.height-32), const Radius.circular(16)), bg);
    final grid = Paint()..color=Colors.black12..strokeWidth=1;
    for(int i=0;i<=6;i++){ final y=32+(s.height-64)*i/6; c.drawLine(Offset(24,y), Offset(s.width-24,y), grid); }

    final cols=[Colors.red.shade600, Colors.green.shade700];
    const w=14.0, gap=14.0; final left=40.0;
    final visible=((s.width-80)/(w+gap)).floor();
    for(int i=0;i<visible;i++){
      final ix=(i+(t*visible)).toInt();
      final x=left+i*(w+gap);
      final up=ix%2==0; final color=cols[up?1:0];
      final bh=20+(ix%6)*22.0; final baseY=s.height*.58+math.sin(ix*.7)*22;
      final top=up?baseY-bh:baseY;
      final wick=Paint()..color=color..strokeWidth=3;
      c.drawLine(Offset(x+w/2, top-16), Offset(x+w/2, top+bh+16), wick);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, top, w, bh), const Radius.circular(4)), Paint()..color=color);
    }
    final line=Path(); final lp=Paint()..color=const Color(0xFF6A00FF)..style=PaintingStyle.stroke..strokeWidth=3;
    final r=Rect.fromLTWH(24,24,s.width-48,s.height-48);
    for(int i=0;i<=40;i++){ final xx=r.left+r.width*(i/40); final yy=r.bottom-r.height*(.35+.15*math.sin(i*.4+t*6)+i/80); if(i==0)line.moveTo(xx,yy); else line.lineTo(xx,yy); }
    c.drawPath(line, lp);
  }
  @override bool shouldRepaint(covariant _CandlesPainter o)=>o.t!=t;
}

/* ------ Slide 2: كسر ترند ------- */
class _Breakout extends StatefulWidget{ const _Breakout({super.key}); @override State<_Breakout> createState()=>_BreakoutState();}
class _BreakoutState extends State<_Breakout> with SingleTickerProviderStateMixin{
  late final AnimationController _c; @override void initState(){super.initState(); _c=AnimationController(vsync:this,duration:const Duration(milliseconds:1600))..repeat(reverse:true);}
  @override void dispose(){_c.dispose(); super.dispose();}
  @override Widget build(BuildContext context){
    return _Tpl(
      title:'كسر الترند', desc:'التوقيت ملك. التقط الاختراق الأول بثقة.',
      child: AnimatedBuilder(animation:_c, builder:(_,__)=>CustomPaint(painter:_BreakoutPainter(_c.value), size: const Size(double.infinity, 280))),
    );
  }
}
class _BreakoutPainter extends CustomPainter{
  final double t; _BreakoutPainter(this.t);
  @override void paint(Canvas c, Size s){
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(16,16,s.width-32,s.height-32), const Radius.circular(16)), Paint()..color=const Color(0xFFF7F7FA));
    final trend=Path()..moveTo(32, s.height*.28)..lineTo(s.width-32, s.height*.62);
    c.drawPath(trend, Paint()..color=Colors.black87..style=PaintingStyle.stroke..strokeWidth=2);
    final y=s.height*.50;
    c.drawLine(Offset(28,y), Offset(s.width-28,y), Paint()..color=Colors.black12..strokeWidth=1.5);
    final base=Offset(s.width*.35, y-8);
    final head=Offset(s.width*(.35+.28+.04*math.sin(t*6.283)), y-70-10*math.sin(t*6.283));
    final p=Paint()..color=const Color(0xFF6A00FF)..strokeWidth=6..style=PaintingStyle.stroke..strokeCap=StrokeCap.round;
    c.drawLine(base, head, p);
    final dir=(head-base); final ang=math.atan2(dir.dy, dir.dx); const len=16.0;
    final a1=Offset(head.dx-len*math.cos(ang-.6), head.dy-len*math.sin(ang-.6));
    final a2=Offset(head.dx-len*math.cos(ang+.6), head.dy-len*math.sin(ang+.6));
    c.drawLine(head, a1, p); c.drawLine(head, a2, p);
  }
  @override bool shouldRepaint(covariant _BreakoutPainter o)=>o.t!=t;
}

/* ------ Slide 3: نمو ------- */
class _Growth extends StatefulWidget{ const _Growth({super.key}); @override State<_Growth> createState()=>_GrowthState();}
class _GrowthState extends State<_Growth> with TickerProviderStateMixin{
  late final AnimationController _curve; late final AnimationController _kpi;
  @override void initState(){super.initState(); _curve=AnimationController(vsync:this,duration:const Duration(milliseconds:1800))..repeat(reverse:true); _kpi=AnimationController(vsync:this,duration:const Duration(milliseconds:1500))..forward();}
  @override void dispose(){_curve.dispose(); _kpi.dispose(); super.dispose();}
  @override Widget build(BuildContext context){
    return _Tpl(
      title:'نمّ المحفظة', desc:'خطتك + إدارة المخاطر = منحنى صاعد.',
      child: Column(mainAxisSize: MainAxisSize.min, children:[
        AnimatedBuilder(animation:_curve, builder:(_,__)=>CustomPaint(painter:_GrowthPainter(_curve.value), size: const Size(double.infinity, 220))),
        const SizedBox(height: 12),
        AnimatedBuilder(animation:_kpi, builder:(_,__){
          final v=(12.8*Curves.easeOut.transform(_kpi.value)).toStringAsFixed(1);
          return Text('+$v%', style: const TextStyle(fontSize:28,fontWeight:FontWeight.w800,color:Color(0xFF0A7A2A)));
        })
      ]),
    );
  }
}
class _GrowthPainter extends CustomPainter{
  final double t; _GrowthPainter(this.t);
  @override void paint(Canvas c, Size s){
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(16,16,s.width-32,s.height-32), const Radius.circular(16)), Paint()..color=const Color(0xFFF7F7FA));
    final path=Path(); final p=Paint()..color=const Color(0xFF6A00FF)..style=PaintingStyle.stroke..strokeWidth=4;
    final r=Rect.fromLTWH(24,24,s.width-48,s.height-48);
    for(int i=0;i<=40;i++){ final xx=r.left+r.width*(i/40); final u=i/40; final yy=r.bottom-r.height*(.15+.6*u+.06*math.sin(u*12+t*6.283)); if(i==0)path.moveTo(xx,yy); else path.lineTo(xx,yy); }
    c.drawPath(path,p);
    final dx=r.left+r.width*.72; final dy=r.bottom-r.height*(.15+.6*.72+.06*math.sin(.72*12+t*6.283));
    c.drawCircle(Offset(dx,dy), 6+2*math.sin(t*6.283), Paint()..color=Colors.green.shade700);
  }
  @override bool shouldRepaint(covariant _GrowthPainter o)=>o.t!=t;
}

/* ------ قالب العنوان/النص ------ */
class _Tpl extends StatelessWidget{
  final String title, desc; final Widget child;
  const _Tpl({required this.title, required this.desc, required this.child});
  @override Widget build(BuildContext context){
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      child: Column(children:[
        SizedBox(height: 300, child: child),
        const SizedBox(height: 22),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize:24,fontWeight:FontWeight.w800,color:Colors.black87)),
        const SizedBox(height: 8),
        Text(desc, textAlign: TextAlign.center, style: TextStyle(fontSize:15,height:1.5,color:Colors.black.withOpacity(.7))),
      ]),
    );
  }
}
