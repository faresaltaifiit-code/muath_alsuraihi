import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/ramadan_night.dart' show QuietLoop;

const sirajCream = Color(0xFFFFF0C9), sirajNavy = Color(0xFF1B3763);

/// The lit golden tree of «سِراج الودّ». Its light breathes, its leaves stir
/// and sparks rise from it, unless the phone asks for less motion.
class GoldTreeView extends StatelessWidget {
  const GoldTreeView({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox.square(
            dimension: size,
            child: QuietLoop(
              period: const Duration(seconds: 6),
              builder: (_, turn) => CustomPaint(painter: _GoldTreePainter(turn)),
            ),
          ),
        ),
      );
}

class _GoldTreePainter extends CustomPainter {
  _GoldTreePainter(this.turn) : super(repaint: turn);
  final Animation<double> turn;

  static const _gold = [Color(0xFFFFE9AE), Color(0xFFF2C961), Color(0xFFDDA93C)];

  double _wave(double from) => math.sin(2 * math.pi * (turn.value + from));

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 100, middle = size.width / 2, foot = size.height * .93;
    final heart = Offset(middle, size.height * .40);
    canvas.drawCircle(heart, 50 * u, Paint()
      ..shader = RadialGradient(stops: const [0, .5, 1], colors: [
        Color.fromRGBO(255, 215, 122, .46 + .12 * _wave(0)),
        Color.fromRGBO(233, 184, 74, .18 + .05 * _wave(0)),
        const Color(0x00E9B84A),
      ]).createShader(Rect.fromCircle(center: heart, radius: 50 * u)));

    final wood = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..shader = const LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Color(0xFFF6DC98), AppColors.goldAccent],
      ).createShader(Offset.zero & size);
    for (final side in const [-1.0, 1.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(middle, foot - 9 * u)
            ..quadraticBezierTo(middle + side * 3 * u, foot - u, middle + side * 14 * u, foot),
          wood..strokeWidth = 3 * u);
    }
    final tips = <(Offset, double)>[];
    void grow(Offset from, double way, double long, double wide, int left) {
      final to = from + Offset.fromDirection(way, long);
      final bend = (from + to) / 2 + Offset(0, (math.cos(way) * long * .16).abs());
      canvas.drawPath(
          Path()..moveTo(from.dx, from.dy)..quadraticBezierTo(bend.dx, bend.dy, to.dx, to.dy),
          wood..strokeWidth = wide);
      if (left <= 2) tips.add((to, way));
      if (left <= 1) tips.add((bend, way));
      if (left == 0) return;
      for (final turn in left == 3 ? const [-.82, -.28, .28, .82] : const [-.48, .48]) {
        grow(to, way + turn, long * (left == 3 ? .66 : .68), wide * .58, left - 1);
      }
    }
    grow(Offset(middle, foot), -math.pi / 2, 33 * u, 6.5 * u, 3);

    final random = math.Random(7);
    for (final (index, (at, way)) in tips.indexed) {
      for (var leaf = 0; leaf < 3; leaf++) {
        final turned = way + (leaf - 1) * .95 + (random.nextDouble() - .5) * .4 +
            .13 * _wave(at.dx / size.width * .5 + leaf * .12);
        drawLeaf(canvas, at, turned, (7.5 + random.nextDouble() * 3.5) * u, _gold[(index + leaf) % 3]);
      }
    }
    for (var spark = 0; spark < 6; spark++) {
      final life = (turn.value + spark / 6) % 1;
      canvas.drawCircle(
          Offset(middle + (math.sin(spark * 2.4) * 30 + 2.5 * math.sin(2 * math.pi * (life + spark * .3))) * u,
              size.height * (.50 - .48 * life)),
          1.15 * u,
          Paint()..color = sirajCream.withValues(alpha: .85 * math.sin(math.pi * life)));
    }
  }

  @override
  bool shouldRepaint(_GoldTreePainter old) => false;
}

/// One leaf from [at], [long] along [way].
void drawLeaf(Canvas canvas, Offset at, double way, double long, Color color, {bool veined = false}) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(way);
  canvas.drawPath(
      Path()
        ..quadraticBezierTo(long * .45, -long * .42, long, 0)
        ..quadraticBezierTo(long * .45, long * .42, 0, 0),
      Paint()..color = color);
  if (veined) {
    canvas.drawLine(Offset(long * .12, 0), Offset(long * .82, 0), Paint()
      ..color = Colors.white.withValues(alpha: .22)
      ..strokeWidth = .8);
  }
  canvas.restore();
}

/// A navy night with a few stars, behind the golden tree and the lamps.
class NavyNight extends StatelessWidget {
  const NavyNight({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Ink(
        decoration: const BoxDecoration(gradient: LinearGradient(
            begin: Alignment.centerRight, end: Alignment.centerLeft,
            colors: [sirajNavy, Color(0xFF0A1730)])),
        child: CustomPaint(painter: const _StarsPainter(), child: child),
      );
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(21);
    for (var star = 0; star < 16; star++) {
      canvas.drawCircle(
          Offset(random.nextDouble() * size.width, random.nextDouble() * size.height),
          .6 + random.nextDouble() * .8,
          Paint()..color = AppColors.softGold.withValues(alpha: .25 + random.nextDouble() * .4));
    }
  }

  @override
  bool shouldRepaint(_StarsPainter old) => false;
}
