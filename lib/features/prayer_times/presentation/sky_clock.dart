import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';

const _gold = Color(0xFFD9B765), _pale = Color(0xFFF3DDA2), _cream = Color(0xFFFFF0C9);

/// Where the sun or the moon is on its way at a moment: how far it has gone,
/// from 0 to 1, and how far along the way the adhans are.
typedef SkyWay = ({bool day, double gone, List<double> adhans});

/// The way at [now], from the six [times] of the day, of which the sunrise is
/// the second: the sun goes from the sunrise to maghrib, the moon from maghrib to
/// the next sunrise. Null where the sun does not rise, or no time is known.
SkyWay? skyWayAt(DateTime now, List<DateTime?> times) {
  final [fajr, sunrise, dhuhr, asr, maghrib, isha] = times;
  if (fajr == null || sunrise == null || dhuhr == null || asr == null ||
      maghrib == null || isha == null) {
    return null;
  }
  const day = Duration(days: 1);
  final (from, to, adhans) = now.isBefore(sunrise)
      ? (maghrib.subtract(day), sunrise, [isha.subtract(day), fajr])
      : now.isBefore(maghrib)
          ? (sunrise, maghrib, [dhuhr, asr])
          : (maghrib, sunrise.add(day), [isha, fajr.add(day)]);
  double along(DateTime time) =>
      (time.difference(from).inSeconds / to.difference(from).inSeconds).clamp(0.0, 1.0);
  return (day: from == sunrise, gone: along(now), adhans: [for (final adhan in adhans) along(adhan)]);
}

/// A classic clock in the sky of Home. The sun by day and the moon by night go
/// round it on an arc, from the right to the left as the times under it do, past
/// a star for each adhan.
class SkyClock extends StatelessWidget {
  const SkyClock({super.key, required this.now, required this.times, required this.size});
  final DateTime now;
  final List<DateTime?> times;

  /// Half of its width.
  final double size;

  /// How high it is, in [size]s, with the sun at the top of its way.
  static const tall = 1.74;

  /// How far the rays of the sun go from the middle, in [size]s.
  static const reach = 1.13;

  @override
  Widget build(BuildContext context) {
    final way = skyWayAt(now, times);
    return ExcludeSemantics(
      child: SizedBox(
        width: size * 2,
        height: size * tall,
        child: Stack(fit: StackFit.expand, children: [
          // The sun gives way slowly to the moon.
          RepaintBoundary(child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero : const Duration(milliseconds: 1200),
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: way == null
                ? const SizedBox.shrink()
                : CustomPaint(key: ValueKey(way.day), painter: _WayPainter(way, size)),
          )),
          RepaintBoundary(child: CustomPaint(painter: _FacePainter(size))),
          RepaintBoundary(child: CustomPaint(
              key: const ValueKey('sky-clock-hands'), painter: _HandsPainter(now, size))),
        ]),
      ),
    );
  }
}

/// The middle of the clock, and the radius of its rim and of the arc.
Offset _middle(double size) => Offset(size, size * 1.13);
double _rim(double size) => size * .60;
double _arc(double size) => size * .90;

Path _star(Offset at, double radius) => Path()
  ..addPolygon([
    for (var i = 0; i < 16; i++)
      at + Offset.fromDirection(i * math.pi / 8 - math.pi / 2, radius * (i.isEven ? 1 : .77)),
  ], true);

class _WayPainter extends CustomPainter {
  const _WayPainter(this.way, this.size);
  final SkyWay way;
  final double size;

  @override
  void paint(Canvas canvas, Size box) {
    final middle = _middle(size), radius = _arc(size);
    final arc = Rect.fromCircle(center: middle, radius: radius);
    Offset at(double along) => middle + Offset.fromDirection(-math.pi * along, radius);
    Paint line(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = color;
    canvas.save();
    if (!way.day) {
      // The arc does not pass through the open side of the moon.
      canvas.clipPath(Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & box).inflate(size))
        ..addOval(Rect.fromCircle(center: at(way.gone), radius: size * .17)));
    }
    canvas
      ..drawArc(arc, math.pi, math.pi, false, line(1.1, _gold.withValues(alpha: .45)))
      ..drawArc(arc, -math.pi * way.gone, math.pi * way.gone, false, line(2, _pale));
    for (final along in [0.0, ...way.adhans, 1.0]) {
      canvas.drawPath(_star(at(along), math.max(2.4, size * .055)), Paint()..color = _pale);
    }
    canvas.restore();
    way.day ? _sun(canvas, at(way.gone), size * .125) : _moon(canvas, at(way.gone), size * .15);
  }

  void _glow(Canvas canvas, Offset at, double reach, Color color, double alpha) =>
      canvas.drawCircle(at, reach, Paint()
        ..shader = RadialGradient(colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: at, radius: reach)));

  void _sun(Canvas canvas, Offset at, double radius) {
    _glow(canvas, at, radius * 2.2, const Color(0xFFFFE08A), .5);
    final ray = Paint()
      ..strokeWidth = radius * .17
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFE9A8);
    for (var i = 0; i < 12; i++) {
      final way = Offset.fromDirection(i * math.pi / 6);
      canvas.drawLine(at + way * radius * 1.35, at + way * radius * 1.75, ray);
    }
    canvas.drawCircle(at, radius, Paint()
      ..shader = const RadialGradient(colors: [Color(0xFFFFF9E2), Color(0xFFFFD871), Color(0xFFEFB23E)])
          .createShader(Rect.fromCircle(center: at, radius: radius)));
  }

  void _moon(Canvas canvas, Offset at, double radius) {
    _glow(canvas, at, radius * 2.1, _cream, .28);
    canvas.drawPath(
        Path.combine(
            PathOperation.difference,
            Path()..addOval(Rect.fromCircle(center: at, radius: radius)),
            Path()..addOval(Rect.fromCircle(
                center: at + Offset(radius * .46, -radius * .34), radius: radius * .84))),
        Paint()..color = _cream);
  }

  @override
  bool shouldRepaint(_WayPainter old) =>
      old.size != size || old.way.day != way.day || old.way.gone != way.gone;
}

/// The gold rim, and the green face with the star of the app in it.
class _FacePainter extends CustomPainter {
  const _FacePainter(this.size);
  final double size;

  @override
  void paint(Canvas canvas, Size box) {
    final middle = _middle(size), rim = _rim(size), face = rim * .91;
    canvas
      ..drawCircle(middle + const Offset(0, 2), rim + 1, Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5))
      ..drawCircle(middle, rim, Paint()
        ..shader = const SweepGradient(colors: [
          Color(0xFFFBEFCB), _gold, Color(0xFFB07F2B), Color(0xFFE9CF8E), Color(0xFFFBEFCB),
        ]).createShader(Rect.fromCircle(center: middle, radius: rim)))
      ..drawCircle(middle, rim * .935, Paint()..color = const Color(0xFF8A6A24))
      ..drawCircle(middle, face, Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.2, -.3),
          colors: [Color(0xFF2B8570), AppColors.forestGreen, Color(0xFF0A3024)],
          stops: [0, .6, 1],
        ).createShader(Rect.fromCircle(center: middle, radius: face)));
    for (final (part, alpha) in const [(.80, .5), (.52, .4), (.28, .4)]) {
      canvas.drawPath(_star(middle, face * part), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .6
        ..color = _gold.withValues(alpha: alpha));
    }
    for (var hour = 1; hour <= 12; hour++) {
      final way = Offset.fromDirection(hour * math.pi / 6 - math.pi / 2);
      canvas.drawPath(_star(middle + way * face * .88, face * (hour % 3 == 0 ? .055 : .035)),
          Paint()..color = _pale);
      if (hour % 3 != 0) continue;
      final number = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(text: '$hour', style: TextStyle(fontFamily: AppFonts.title, height: 1,
            fontSize: face * .31, fontWeight: FontWeight.w700, color: _cream)),
      )..layout();
      number.paint(canvas, middle + way * face * .64 - Offset(number.width / 2, number.height / 2));
      number.dispose();
    }
  }

  @override
  bool shouldRepaint(_FacePainter old) => old.size != size;
}

class _HandsPainter extends CustomPainter {
  const _HandsPainter(this.now, this.size);
  final DateTime now;
  final double size;

  @override
  void paint(Canvas canvas, Size box) {
    final middle = _middle(size), face = _rim(size) * .91;
    void hand(double turn, double long, double wide) {
      final shape = Path()
        ..moveTo(-wide * .5, face * .13)
        ..lineTo(-wide * .5, 0)
        ..quadraticBezierTo(-wide * 1.2, -long * .55, 0, -long)
        ..quadraticBezierTo(wide * 1.2, -long * .55, wide * .5, 0)
        ..lineTo(wide * .5, face * .13)
        ..close();
      canvas
        ..save()
        ..translate(middle.dx, middle.dy)
        ..rotate(turn * 2 * math.pi)
        ..drawPath(shape.shift(const Offset(.6, 1)), Paint()
          ..color = const Color(0x55000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1))
        ..drawPath(shape, Paint()..color = const Color(0xFFFFF3CF))
        ..restore();
    }

    final minutes = now.minute + now.second / 60;
    hand((now.hour % 12 + minutes / 60) / 12, face * .50, face * .085);
    hand(minutes / 60, face * .78, face * .06);
    final second = Offset.fromDirection(now.second * math.pi / 30 - math.pi / 2);
    canvas
      ..drawLine(middle - second * face * .2, middle + second * face * .82, Paint()
        ..strokeWidth = .9
        ..color = const Color(0xFFE8B24C))
      ..drawCircle(middle, face * .075, Paint()..color = _gold)
      ..drawCircle(middle, face * .03, Paint()..color = AppColors.forestGreen);
  }

  @override
  bool shouldRepaint(_HandsPainter old) =>
      old.size != size || old.now.second != now.second || old.now.minute != now.minute || old.now.hour != now.hour;
}
