import 'dart:math' as math;
import 'package:flutter/material.dart';

const emerald = Color(0xff2f8f78);
const deep = Color(0xff14503f);
const deepest = Color(0xff0d3a2e);
const gold = Color(0xffb98a2e);
const softGold = Color(0xffe9d7b1);
const ivory = Color(0xfff4efe3);
const night = Color(0xff08150f);
const logoPath = 'assets/images/app-icon.png';
const names = ['تلاوات القارئ معاذ السريحي', 'تلاوات معاذ السريحي', ''];

class OpeningSplash extends StatefulWidget {
  const OpeningSplash({super.key, required this.child});
  final Widget child;
  @override
  State<OpeningSplash> createState() => _OpeningSplashState();
}

class _OpeningSplashState extends State<OpeningSplash>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController controller;
  bool visible = true;
  bool wasBackgrounded = false;
  bool skipping = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 4500))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) setState(() => visible = false);
      })..forward();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      wasBackgrounded = true;
    } else if (state == AppLifecycleState.resumed && wasBackgrounded) {
      wasBackgrounded = false;
      setState(() { visible = true; skipping = false; });
      controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
    widget.child,
    if (visible) Positioned.fill(child: Material(
      type: MaterialType.transparency,
      child: Stack(fit: StackFit.expand, children: [
        _SplashArt(animation: controller, name: 'تلاوات القارئ معاذ السريحي'),
        if (!skipping) SafeArea(child: Align(alignment: Alignment.topLeft,
          child: TextButton(onPressed: () {
            setState(() => skipping = true);
            controller.forward(from: .9);
          }, child: const Text('تخطي', style: TextStyle(color: softGold))))),
      ]))),
  ]);
}

class _SplashArt extends StatelessWidget {
  const _SplashArt({required this.animation, required this.name});
  final Animation<double> animation;
  final String name;

  double ease(double time, double start, double end) => Curves.easeOutCubic
      .transform(((time - start) / (end - start)).clamp(0.0, 1.0).toDouble());

  Widget reveal(double p, Widget child, {double travel = 10}) => Opacity(
    opacity: p, child: Transform.translate(offset: Offset(0, (1-p)*travel), child: child));

  Widget word(String value, double time, int index) => reveal(
    ease(time, .65 + index * .28, 1.15 + index * .28),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(value,
      textDirection: TextDirection.rtl, style: const TextStyle(fontFamily: 'Amiri',
      fontWeight: FontWeight.w700, fontSize: 28, height: 1.8, color: ivory))));

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: animation, builder: (context, child) {
    final t = animation.value * 3.6;
    final fade = 1 - ease(t, 3.0, 3.6);
    final logo = ease(t, .08, .65);
    final line = ease(t, 2.35, 2.8);
    return FittedBox(fit: BoxFit.fill,
      child: SizedBox(width: 390, height: 844, child: Stack(fit: StackFit.expand, children: [
        if (fade > 0) Opacity(opacity: fade, child: DecoratedBox(
          decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.16), radius: .85,
            colors: [emerald, deep, deepest], stops: [0, .66, 1])),
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            Positioned(top: -70, right: -70, child: _Corner(angle: t*2*math.pi/60)),
            Positioned(bottom: -80, left: -80, child: _Corner(angle: -t*2*math.pi/60)),
            Positioned(top: 177, left: 155, width: 80, height: 80,
              child: Opacity(opacity: logo, child: Transform.scale(scale: .85+.15*logo,
                child: ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.asset(logoPath, fit: BoxFit.contain))))),
            Positioned(top: 346, left: 10, right: 10, child: Column(children: [
              FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisAlignment: MainAxisAlignment.center, textDirection: TextDirection.rtl, children: [
                word('﴿لِتَقْرَأَهُ', t, 0), word('عَلَى', t, 1), word('النَّاسِ', t, 2),
                word('عَلَىٰ', t, 3), word('مُكْثٍ﴾', t, 4)])),
              const SizedBox(height: 10), reveal(ease(t, 2.0, 2.45), const Text(
                'سورة الإسراء · \u2066١٠٦\u2069', textDirection: TextDirection.rtl,
                style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w500, color: softGold, fontSize: 18))),
              const SizedBox(height: 22), SizedBox(width: 84*line, height: 1, child: const ColoredBox(color: gold)),
              const SizedBox(height: 14), reveal(ease(t, 2.5, 2.92), Text(name,
                textDirection: TextDirection.rtl, style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700,
                  color: softGold, fontSize: 18))),
            ])),
          ]),
        )),
      ])));
  });
}

class _Corner extends StatelessWidget {
  const _Corner({required this.angle});
  final double angle;
  @override
  Widget build(BuildContext context) => Opacity(opacity: .17, child: Transform.rotate(angle: angle,
    child: const SizedBox(width: 210, height: 210, child: CustomPaint(painter: _Star()))));
}
class _Star extends CustomPainter {
  const _Star();
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()..color = softGold..style = PaintingStyle.stroke..strokeWidth = 1.5;
    for (final side in [115.0, 63.0]) {
      final rect = Rect.fromCenter(center: center, width: side, height: side);
      canvas.drawRect(rect, paint);
      canvas.save(); canvas.translate(center.dx, center.dy); canvas.rotate(math.pi/4);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: side, height: side), paint); canvas.restore();
    }
  }
  @override
  bool shouldRepaint(covariant _Star oldDelegate) => false;
}
