import 'dart:math' as math;
import 'dart:ui' show ClipOp;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/app_signs.dart';

const emerald = Color(0xff2f8f78);
const deep = Color(0xff14503f);
const deepest = Color(0xff0d3a2e);
const gold = Color(0xffb98a2e);
const softGold = Color(0xffe9d7b1);
const ivory = Color(0xfff4efe3);
const night = Color(0xff08150f);
const logoPath = 'assets/images/app-icon.png';

/// The picture of what the app has, at the very first opening alone. Every
/// other opening goes from the launch screen straight into the app.
class OpeningSplash extends StatefulWidget {
  const OpeningSplash({
    super.key,
    required this.child,
    required this.first,
    this.skip = false,
  });
  final Widget child;

  /// Whether the app is opened for the first time; null until that is known.
  final bool? first;

  /// A tapped notification leads to its own place at once.
  final bool skip;
  @override
  State<OpeningSplash> createState() => _OpeningSplashState();
}

class _OpeningSplashState extends State<OpeningSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller;
  bool visible = true;

  /// What the first known answer was; the welcome pages change it later.
  bool? first;

  @override
  void initState() {
    super.initState();
    controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 4500))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) setState(() => visible = false);
      });
    _begin();
  }

  @override
  void didUpdateWidget(OpeningSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _begin();
  }

  void _begin() {
    if (first != null || widget.first == null) return;
    first = widget.first;
    // Later openings only fade out of the green of the launch screen.
    if (first == false) controller.duration = const Duration(milliseconds: 220);
    controller.forward();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
    widget.child,
    // White clock and battery: the splash is dark green in both themes.
    if (visible && !widget.skip) Positioned.fill(child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, child: Material(
      type: MaterialType.transparency,
      child: Stack(fit: StackFit.expand, children: [
        if (first == true)
          _SplashArt(animation: controller)
        else
          FadeTransition(opacity: ReverseAnimation(controller),
              child: const ColoredBox(color: deep)),
      ])))),
  ]);
}

const _ground = BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.16), radius: .85,
    colors: [emerald, deep, deepest], stops: [0, .66, 1]));

class _SplashArt extends StatelessWidget {
  const _SplashArt({required this.animation});
  final Animation<double> animation;

  double ease(double time, double start, double end) => Curves.easeOutCubic
      .transform(((time - start) / (end - start)).clamp(0.0, 1.0).toDouble());

  Widget reveal(double p, Widget child, {double travel = 10}) => Opacity(
    opacity: p, child: Transform.translate(offset: Offset(0, (1-p)*travel), child: child));

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: animation, builder: (context, child) {
    final t = animation.value * 3.6;
    final fade = 1 - ease(t, 3.0, 3.6);
    final logo = ease(t, .05, .55);
    final ring = ease(t, .35, 1.7);
    final line = ease(t, 1.35, 1.8);
    if (fade <= 0) return const SizedBox.shrink();
    return Opacity(opacity: fade, child: DecoratedBox(
      decoration: _ground,
      child: Stack(fit: StackFit.expand, clipBehavior: Clip.hardEdge, children: [
        Positioned(top: -70, right: -70, child: _Corner(angle: t*2*math.pi/60)),
        Positioned(bottom: -80, left: -80, child: _Corner(angle: -t*2*math.pi/60)),
        // Shrinks as a whole on a small screen, so the circle stays a circle.
        MediaQuery.withNoTextScaling(child: FittedBox(child: SizedBox(width: 390, height: 844, child: Stack(children: [
          Positioned(top: 115, left: 15, width: 360, height: 360, child: Stack(alignment: Alignment.center, children: [
            CustomPaint(size: const Size.square(_radius * 2), painter: _Ring(ring)),
            Opacity(opacity: logo, child: Transform.scale(scale: .85+.15*logo,
              child: ClipRRect(borderRadius: BorderRadius.circular(28),
                child: Image.asset(logoPath, width: 104, height: 104, fit: BoxFit.contain)))),
            for (final (i, (icon, label)) in _services.indexed)
              _service(ease(t, .45 + .16 * i, .85 + .16 * i), i, icon, label),
          ])),
          Positioned(top: 535, left: 24, right: 24, child: Column(children: [
            reveal(ease(t, .75, 1.4), const AppNameText(style: TextStyle(fontFamily: AppFonts.title,
                fontWeight: FontWeight.w700, fontSize: 52, height: 1.5, color: ivory))),
            const SizedBox(height: 10), SizedBox(width: 84*line, height: 1, child: const ColoredBox(color: gold)),
            const SizedBox(height: 16), reveal(ease(t, 1.5, 2.0), const Text('رفيقك في الطاعة',
              textDirection: TextDirection.rtl, style: TextStyle(fontFamily: AppFonts.text,
                fontWeight: FontWeight.w500, color: softGold, fontSize: 22))),
          ])),
        ])))),
      ]),
    ));
  });

  static const _radius = 127.0;

  /// What the app has, clockwise from the top.
  static const _services = [
    (AppSign.quran, 'مصحف'),
    (AppSign.chat, 'تفسير'),
    (AppSign.listen, 'تلاوات'),
    (AppSign.dusk, 'أذكار'),
    (AppSign.ruqyahQuran, 'رقية'),
    (AppSign.recite, 'تسميع'),
    (AppSign.khatma, 'ختمتي'),
    (AppSign.adhan, 'أذان'),
  ];

  /// Where a star sits, from the middle of the circle.
  static Offset _place(int index) => Offset.fromDirection(
      2 * math.pi / _services.length * index - math.pi / 2, _radius);

  /// One star of the circle: the star itself sits on the ring, its name under it.
  Widget _service(double p, int index, AppSign icon, String label) {
    return Transform.translate(
      offset: _place(index) + const Offset(0, 14),
      child: Opacity(opacity: p, child: Transform.scale(scale: .7+.3*p, child: Column(
        mainAxisSize: MainAxisSize.min, children: [
          SizedBox.square(dimension: 62, child: CustomPaint(painter: const _ServiceStar(),
            child: Center(child: Theme(data: ThemeData.dark(), child: AppSignView(icon, color: AppColors.goldAccent, size: 32))))),
          const SizedBox(height: 4),
          SizedBox(height: 24, child: Text(label, textDirection: TextDirection.rtl, style: const TextStyle(
            fontFamily: AppFonts.text, fontWeight: FontWeight.w500, color: ivory, fontSize: 17, height: 1.4))),
        ]))),
    );
  }
}

/// The gold circle, drawn clockwise from the top as the stars light up.
class _Ring extends CustomPainter {
  const _Ring(this.part);
  final double part;
  @override
  void paint(Canvas canvas, Size size) {
    // It stops beside the names it would run through, 47 below their stars.
    for (var i = 0; i < _SplashArt._services.length; i++) {
      canvas.clipRect(Rect.fromCenter(center: size.center(_SplashArt._place(i) + const Offset(0, 47)),
        width: 62, height: 30), clipOp: ClipOp.difference);
    }
    canvas.drawArc(Offset.zero & size, -math.pi/2, 2*math.pi*part, false,
      Paint()..color = gold.withValues(alpha: .75)..style = PaintingStyle.stroke..strokeWidth = 1.2);
  }
  @override
  bool shouldRepaint(_Ring old) => old.part != part;
}

class _ServiceStar extends CustomPainter {
  const _ServiceStar();
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final path = Path()..addPolygon([
      for (var i = 0; i < 16; i++)
        center + Offset.fromDirection(i*math.pi/8 - math.pi/2, size.width/2 * (i.isEven ? 1 : .82)),
    ], true);
    canvas.drawPath(path, Paint()..color = const Color(0xff114738));
    canvas.drawPath(path, Paint()..color = softGold..style = PaintingStyle.stroke..strokeWidth = 1.2);
  }
  @override
  bool shouldRepaint(covariant _ServiceStar old) => false;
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
