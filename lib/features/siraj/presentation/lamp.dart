import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// The lamp of «قنديل الراحلين» as a small sign.
class LampSign extends StatelessWidget {
  const LampSign({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: 36, child: CustomPaint(painter: _LampSignPainter(color)));
}

class _LampSignPainter extends CustomPainter {
  const _LampSignPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 36);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final body = Path()
      ..addPolygon(const [Offset(11, 13), Offset(25, 13), Offset(28, 22), Offset(23, 30), Offset(13, 30), Offset(8, 22)], true);
    canvas
      ..drawPath(body, Paint()..color = const Color(0x33E9B84A))
      ..drawPath(body, line)
      ..drawPath(Path()..moveTo(12, 13)..quadraticBezierTo(18, 4, 24, 13), line)
      ..drawLine(const Offset(18, 2), const Offset(18, 7), line)
      ..drawLine(const Offset(14, 33.5), const Offset(22, 33.5), line)
      ..drawPath(
          Path()..moveTo(18, 16)..quadraticBezierTo(24, 23, 18, 26.5)..quadraticBezierTo(12, 23, 18, 16),
          Paint()..color = const Color(0xFFD79A2B));
  }

  @override
  bool shouldRepaint(_LampSignPainter old) => old.color != color;
}

/// A lamp hanging on [rope], from dim at 0 to lit at 1. It is as wide as its
/// box and 1.2 times as high below the rope.
class HangingLamp extends StatelessWidget {
  const HangingLamp({super.key, required this.lit, required this.width, this.rope = 0});
  final bool lit;
  final double width, rope;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: rope + width * 1.2,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: lit ? 1 : 0),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 1400),
          curve: Curves.easeOut,
          builder: (_, light, _) => CustomPaint(painter: _LampPainter(light, rope)),
        ),
      );
}

class _LampPainter extends CustomPainter {
  const _LampPainter(this.lit, this.rope);
  final double lit, rope;

  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width, u = wide / 60;
    canvas.drawLine(Offset(wide / 2, 0), Offset(wide / 2, rope + 6 * u), Paint()
      ..color = AppColors.softGold.withValues(alpha: .55)
      ..strokeWidth = 1.2);
    canvas.translate(0, rope);
    final heart = Offset(wide / 2, 40 * u), glow = 40 * u * (.7 + .5 * lit);
    canvas.drawCircle(heart, glow, Paint()
      ..shader = RadialGradient(colors: [Color.fromRGBO(255, 208, 110, .10 + .55 * lit), const Color(0x00FFD06E)])
          .createShader(Rect.fromCircle(center: heart, radius: glow)));
    final bright = Color.lerp(const Color(0xFF8C8468), const Color(0xFFE9C46F), lit)!;
    final deep = Color.lerp(const Color(0xFF6A654F), AppColors.goldAccent, lit)!;
    Path shape(List<Offset> points) => Path()..addPolygon([for (final point in points) point * u], true);

    canvas
      ..drawCircle(Offset(30 * u, 9 * u), 3 * u, Paint()
        ..color = bright
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8 * u)
      ..drawPath(
          Path()
            ..moveTo(17 * u, 24 * u)
            ..quadraticBezierTo(20 * u, 14 * u, 30 * u, 12 * u)
            ..quadraticBezierTo(40 * u, 14 * u, 43 * u, 24 * u)
            ..close(),
          Paint()
            ..shader = LinearGradient(colors: [deep, bright, deep])
                .createShader(Rect.fromLTWH(17 * u, 12 * u, 26 * u, 12 * u)));
    final glass = shape(const [Offset(18, 25), Offset(42, 25), Offset(47, 41), Offset(38, 57), Offset(22, 57), Offset(13, 41)]);
    canvas.drawPath(glass, Paint()
      ..shader = RadialGradient(colors: [
        Color.lerp(const Color(0xFF6C7082), const Color(0xFFFFF6D6), lit)!,
        Color.lerp(const Color(0xFF3C4A69), const Color(0xFFFFCF6B), lit)!,
        Color.lerp(const Color(0xFF2A3A5A), const Color(0xFFD98E22), lit)!,
      ]).createShader(Rect.fromCircle(center: heart, radius: 20 * u)));
    final line = Paint()
      ..color = deep
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(glass, line..strokeWidth = 1.5 * u)
      ..drawPath(
          Path()
            ..moveTo(25 * u, 25 * u)..lineTo(23 * u, 41 * u)..lineTo(27 * u, 57 * u)
            ..moveTo(35 * u, 25 * u)..lineTo(37 * u, 41 * u)..lineTo(33 * u, 57 * u),
          line..strokeWidth = u)
      ..drawPath(shape(const [Offset(20, 57), Offset(40, 57), Offset(36, 63), Offset(24, 63)]), Paint()..color = deep)
      ..drawCircle(Offset(30 * u, 67 * u), 2 * u, Paint()..color = bright);
  }

  @override
  bool shouldRepaint(_LampPainter old) => old.lit != lit || old.rope != rope;
}
