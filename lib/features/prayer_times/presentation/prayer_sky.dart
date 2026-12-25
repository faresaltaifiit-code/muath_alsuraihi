import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../widgets/ramadan_night.dart' show QuietLoop;

/// The six stretches of the day, each with a sky of its own.
enum PrayerSky {
  fajr([Color(0xFF07211B), Color(0xFF0F4336), Color(0xFF2B6A55)], Color(0xFFF0C878)),
  morning([Color(0xFF14503F), Color(0xFF1F6E59), Color(0xFF3A8A6C)], Color(0xFFFFE08A)),
  dhuhr([Color(0xFF1D7561), Color(0xFF27826C), Color(0xFF2F8F78)], Color(0xFFFFF0C0)),
  asr([Color(0xFF1B5A44), Color(0xFF55692F), Color(0xFF94762B)], Color(0xFFFFDC8C)),
  maghrib([Color(0xFF123A30), Color(0xFF6A5422), Color(0xFFAE8029)], Color(0xFFFFC96B)),
  isha([Color(0xFF04120E), Color(0xFF082720), Color(0xFF0E3B2F)], Color(0xFFFFF0C9));

  const PrayerSky(this.colors, this.light);
  final List<Color> colors;
  final Color light;

  /// The sky at [now], from the six [times] of the day: the sunrise is second,
  /// and is unknown where the sun does not rise.
  static PrayerSky at(DateTime now, List<DateTime?> times) {
    if (times.first == null) return dhuhr;
    var sky = isha;
    for (final (index, time) in times.indexed) {
      if (time != null && !now.isBefore(time)) sky = values[index];
    }
    return sky;
  }
}

/// The sky, which gives way slowly to the next one when its time comes.
class PrayerSkyView extends StatelessWidget {
  const PrayerSkyView({super.key, required this.sky, required this.ground});
  final PrayerSky sky;

  /// How far the ground is from the top.
  final double ground;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero : const Duration(milliseconds: 1200),
          layoutBuilder: (current, previous) =>
              Stack(fit: StackFit.expand, children: [...previous, ?current]),
          child: Stack(key: ValueKey(sky), fit: StackFit.expand, children: [
            CustomPaint(painter: PrayerSkyPainter(sky: sky, base: ground)),
            // What moves lies between the sky and the mosque, and is drawn alone.
            RepaintBoundary(
              child: QuietLoop(
                period: const Duration(seconds: 24),
                builder: (context, turn) => CustomPaint(
                    key: const ValueKey('sky-life'),
                    painter: _LifePainter(turn, sky: sky, base: ground)),
              ),
            ),
            RepaintBoundary(child: CustomPaint(painter: _MosquePainter(sky: sky, base: ground))),
          ]),
        ),
      );
}

/// Where the mosque stands, from the left of the card.
const _mosqueAt = .235;

/// The place and the size of the sun or the moon.
(Offset, double) _lightOf(PrayerSky sky, double w, double base) => switch (sky) {
      PrayerSky.fajr => (Offset(w * .312, base * .42), 11.5),
      PrayerSky.morning => (Offset(w * .305, base * .60), 13.0),
      PrayerSky.dhuhr => (Offset(w * _mosqueAt, base * .405), 12.0),
      PrayerSky.asr => (Offset(w * .162, base * .56), 14.0),
      PrayerSky.maghrib => (Offset(w * _mosqueAt, base - 7), 31.0),
      PrayerSky.isha => (Offset(w * .16, base * .42), 12.5),
    };

/// The sky of the hour behind a mosque: where the sun or the moon stands, its
/// light, the stars and the windows are those of the time of the day.
class PrayerSkyPainter extends CustomPainter {
  const PrayerSkyPainter({required this.sky, required this.base});
  final PrayerSky sky;

  /// The height of the ground.
  final double base;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size, w = size.width;
    canvas.drawRect(all, Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: sky.colors, stops: const [0, .55, 1])
          .createShader(Rect.fromLTWH(0, 0, w, base)));
    final (at, radius) = _lightOf(sky, w, base);
    final x = w * _mosqueAt;
    final moon = sky == PrayerSky.fajr || sky == PrayerSky.isha;
    void glow(Offset center, double reach, double alpha) => canvas.drawCircle(center, reach, Paint()
      ..shader = RadialGradient(colors: [sky.light.withValues(alpha: alpha), sky.light.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: center, radius: reach)));
    // The first light, behind the mosque.
    if (sky == PrayerSky.fajr) glow(Offset(x, base + 6), 130, .62);
    glow(at, switch (sky) { PrayerSky.maghrib => 190, PrayerSky.isha => 62, PrayerSky.fajr => 40, PrayerSky.dhuhr => 105, _ => 120 },
        switch (sky) { PrayerSky.isha || PrayerSky.fajr => .24, PrayerSky.dhuhr => .5, _ => .6 });
    final disc = Rect.fromCircle(center: at, radius: radius);
    if (moon) {
      canvas.drawPath(Path.combine(PathOperation.difference, Path()..addOval(disc),
          Path()..addOval(Rect.fromCircle(center: at + Offset(radius * .46, -radius * .34), radius: radius * .84))), Paint()..color = sky.light);
    } else {
      canvas.drawCircle(at, radius, Paint()
        ..shader = RadialGradient(colors: sky == PrayerSky.maghrib
            ? const [Color(0xFFFFEDB8), Color(0xFFFFC65A), Color(0xFFE79A35)]
            : const [Color(0xFFFFF9E2), Color(0xFFFFE08A), Color(0xFFF2BC4C)], stops: const [0, .6, 1]).createShader(disc));
    }
    // A little darker behind the words.
    canvas.drawRect(all, Paint()
      ..shader = const LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft,
          colors: [Color(0x66051A14), Color(0x40051A14), Color(0x00051A14)], stops: [0, .42, .62]).createShader(all));
  }

  @override
  bool shouldRepaint(PrayerSkyPainter old) => old.sky != sky || old.base != base;
}

/// What lives in the sky: stars that glitter and one that falls, clouds, birds
/// and the rays of the sun. A round of it ends where it began.
class _LifePainter extends CustomPainter {
  _LifePainter(this.turn, {required this.sky, required this.base}) : super(repaint: turn);
  final Animation<double> turn;
  final PrayerSky sky;
  final double base;

  /// A wave that goes [times] whole times through a round.
  double _wave(int times, [double from = 0]) =>
      math.sin((turn.value * times + from) * 2 * math.pi);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    canvas.clipRect(Rect.fromLTRB(0, 0, w, base));
    final (at, radius) = _lightOf(sky, w, base);
    switch (sky) {
      case PrayerSky.isha:
        _breath(canvas, at, 46, .16);
        _stars(canvas, w, 120, 1.1);
        // Two in the clear part of the sky, one far and faint.
        _falling(canvas, .10, Offset(w * .60, base * .04), Offset(w * .33, base * .50), 1);
        _falling(canvas, .43, Offset(w * .40, base * .02), Offset(w * .06, base * .34), .85);
        _falling(canvas, .74, Offset(w * .92, base * .03), Offset(w * .66, base * .30), .55);
      case PrayerSky.fajr:
        _breath(canvas, Offset(w * _mosqueAt, base + 4), 120, .20);
        _stars(canvas, w, 40, .8);
        _falling(canvas, .22, Offset(w * .60, base * .04), Offset(w * .36, base * .42), .8);
        _birds(canvas, w, .56, .30, 3);
      case PrayerSky.morning:
        _rays(canvas, at, radius);
        _clouds(canvas, w, .20);
        _birds(canvas, w, .02, .32, 5);
        _birds(canvas, w, .52, .46, 3);
      case PrayerSky.dhuhr:
        _breath(canvas, at, 70, .22);
        _rays(canvas, at, radius);
        _clouds(canvas, w, .26);
      case PrayerSky.asr:
        _breath(canvas, at, 80, .22);
        _clouds(canvas, w, .22);
        _birds(canvas, w, .12, .34, 4);
        _motes(canvas, w);
      case PrayerSky.maghrib:
        _breath(canvas, at, 120, .26);
        _clouds(canvas, w, .22);
        _birds(canvas, w, .02, .30, 6);
        _birds(canvas, w, .50, .42, 4);
        _motes(canvas, w);
    }
  }

  void _breath(Canvas canvas, Offset at, double reach, double alpha) {
    final strong = alpha * (.5 + .5 * _wave(5));
    canvas.drawCircle(at, reach, Paint()
      ..shader = RadialGradient(colors: [
        sky.light.withValues(alpha: strong), sky.light.withValues(alpha: 0),
      ]).createShader(Rect.fromCircle(center: at, radius: reach)));
  }

  /// Fainter behind the words, which stand on the right.
  double _clear(double x, double w) => 1 - .45 * ((x / w - .36) / .20).clamp(0.0, 1.0);

  void _stars(Canvas canvas, double w, int count, double strong) {
    final random = math.Random(9);
    for (var i = 0; i < count; i++) {
      final star = Offset(random.nextDouble() * w, random.nextDouble() * base * .86);
      final radius = .45 + random.nextDouble() * .95, light = .30 + random.nextDouble() * .60;
      final glitter = .60 + .40 * _wave(3 + random.nextInt(9), random.nextDouble());
      final color = const Color(0xFFFFF0C9)
          .withValues(alpha: math.min(1, light * glitter * strong) * _clear(star.dx, w));
      canvas.drawCircle(star, radius, Paint()..color = color);
      // The brightest throw four rays when they glitter.
      if (i % 7 == 0 && star.dx < w * .56 && star.dy > base * .28) {
        final reach = 4.4 * math.max(0, glitter - .55) / .45;
        final line = Paint()
          ..color = color
          ..strokeWidth = .7
          ..strokeCap = StrokeCap.round;
        canvas
          ..drawLine(star - Offset(reach, 0), star + Offset(reach, 0), line)
          ..drawLine(star - Offset(0, reach), star + Offset(0, reach), line);
      }
    }
  }

  /// A star that falls between two points, once in a round.
  void _falling(Canvas canvas, double when, Offset from, Offset to, double strong) {
    final go = (turn.value - when) / .042;
    if (go <= 0 || go >= 1) return;
    final head = Offset.lerp(from, to, Curves.easeIn.transform(go))!;
    final way = (to - from) / (to - from).distance;
    final long = 62 * math.sin(go * math.pi).clamp(.0, 1.0) + 8;
    final light = strong * math.sin(go * math.pi);
    final tail = head - way * long, side = Offset(-way.dy, way.dx) * 1.25;
    canvas
      ..drawPath(
          Path()
            ..moveTo(tail.dx, tail.dy)
            ..lineTo(head.dx + side.dx, head.dy + side.dy)
            ..lineTo(head.dx - side.dx, head.dy - side.dy)
            ..close(),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment(way.dx > 0 ? -1 : 1, -1),
              end: Alignment(way.dx > 0 ? 1 : -1, 1),
              colors: [const Color(0x00FFF6DC), const Color(0xFFFFF6DC).withValues(alpha: light)],
            ).createShader(Rect.fromPoints(tail, head)))
      ..drawCircle(head, 7, Paint()
        ..shader = RadialGradient(colors: [
          Colors.white.withValues(alpha: light), const Color(0xFFFFE9B0).withValues(alpha: light * .35),
          const Color(0x00FFE9B0),
        ], stops: const [0, .3, 1]).createShader(Rect.fromCircle(center: head, radius: 7)));
  }

  void _rays(Canvas canvas, Offset at, double radius) {
    final ray = Paint()
      ..color = sky.light.withValues(alpha: .75)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      // A twelfth of a circle in a round, after which each ray is the next one.
      final way = Offset.fromDirection((i + .3 + turn.value * 2) * math.pi / 6);
      final reach = 9 + 1.4 * _wave(6, i.isEven ? 0 : .5);
      canvas.drawLine(at + way * (radius + 4.5), at + way * (radius + reach), ray);
    }
  }

  void _clouds(Canvas canvas, double w, double strong) {
    for (final (from, y, wide) in const [(.05, .30, 62.0), (.42, .18, 44.0), (.74, .44, 52.0)]) {
      final x = ((from + turn.value) % 1) * (w + 160) - 80;
      final paint = Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5)
        ..color = Colors.white.withValues(alpha: strong * _clear(x, w));
      final foot = base * y + 10, high = wide * .20;
      canvas.drawPath(
          Path()
            ..addRRect(RRect.fromLTRBR(x - wide / 2, foot - high, x + wide / 2, foot, Radius.circular(high / 2)))
            ..addOval(Rect.fromCircle(center: Offset(x - wide * .12, foot - high * .9), radius: wide * .17))
            ..addOval(Rect.fromCircle(center: Offset(x + wide * .14, foot - high * .8), radius: wide * .13)),
          paint);
    }
  }

  /// A few birds that cross the sky together, from the right to the left.
  void _birds(Canvas canvas, double w, double when, double high, int count) {
    final go = ((turn.value - when) % 1) / .46;
    if (go >= 1) return;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF051A14).withValues(alpha: sky == PrayerSky.fajr ? .55 : .70);
    for (var i = 0; i < count; i++) {
      final row = (i + 1) ~/ 2, wing = i.isEven ? 1 : -1;
      final x = w + 30 - go * (w + 110) + row * 11;
      final y = base * high + wing * row * 5 + 3 * math.sin(go * 9 + i);
      final flap = 2.6 * math.sin(go * 95 + i * 1.3), z = 4.6 - row * .5;
      canvas.drawPath(
          Path()
            ..moveTo(x - z, y - flap)
            ..quadraticBezierTo(x - z * .4, y - 1.6 - flap * .2, x, y)
            ..quadraticBezierTo(x + z * .4, y - 1.6 - flap * .2, x + z, y - flap),
          pen);
    }
  }

  void _motes(Canvas canvas, double w) {
    final random = math.Random(5);
    for (var i = 0; i < 16; i++) {
      final life = (turn.value * (2 + random.nextInt(3)) + random.nextDouble()) % 1;
      final x = random.nextDouble() * w * .56 + 5 * _wave(2, i / 16);
      canvas.drawCircle(Offset(x, base * (1 - life * .8)), .6 + random.nextDouble() * .8,
          Paint()..color = sky.light.withValues(alpha: .6 * math.sin(life * math.pi)));
    }
  }

  @override
  bool shouldRepaint(_LifePainter old) => old.turn != turn || old.sky != sky || old.base != base;
}

/// The mosque and the roofs, in front of all that moves.
class _MosquePainter extends CustomPainter {
  const _MosquePainter({required this.sky, required this.base});
  final PrayerSky sky;
  final double base;

  @override
  void paint(Canvas canvas, Size size) => _mosque(canvas, size, size.width * _mosqueAt);

  void _mosque(Canvas canvas, Size size, double x) {
    final u = (base / 118).clamp(.62, 1.1);
    final far = Path(), near = Path()..addRect(Rect.fromLTRB(0, base, size.width, size.height));
    void dome(Path path, double at, double r, double wall) {
      r *= u;
      final foot = base - wall * u;
      path..moveTo(at - r, base)..lineTo(at - r, foot)
        ..cubicTo(at - r * 1.08, foot - r * .75, at - r * .3, foot - r * 1.0, at, foot - r * 1.42)
        ..cubicTo(at + r * .3, foot - r * 1.0, at + r * 1.08, foot - r * .75, at + r, foot)
        ..lineTo(at + r, base)..close();
      path.addRect(Rect.fromLTRB(at - .7 * u, foot - r * 1.42 - 6 * u, at + .7 * u, foot - r * 1.38));
    }
    void minaret(Path path, double at, double h, double t) {
      h *= u;
      t *= u;
      path..addRect(Rect.fromLTRB(at - t, base - h, at + t, base))
        ..addRect(Rect.fromLTRB(at - t * 1.8, base - h * .74, at + t * 1.8, base - h * .74 + 3 * u))
        ..addRect(Rect.fromLTRB(at - t * 1.5, base - h, at + t * 1.5, base - h + 2.4 * u))
        ..moveTo(at - t * 1.1, base - h)..lineTo(at, base - h - t * 4)..lineTo(at + t * 1.1, base - h)..close();
    }
    // Low roofs along the whole horizon.
    final random = math.Random(3);
    for (var at = 0.0; at < size.width; ) {
      final wide = 14 + random.nextDouble() * 20;
      far.addRect(Rect.fromLTRB(at, base - (4 + random.nextDouble() * 9) * u, at + wide, base));
      at += wide;
    }
    dome(far, size.width * .66, 9, 6); minaret(far, size.width * .71, 27, 1.6); dome(far, size.width * .90, 7, 6);
    canvas.drawPath(far, Paint()..color = const Color(0xFF06201A).withValues(alpha: .28));
    dome(near, x, 23, 17); dome(near, x - 31 * u, 10, 12); dome(near, x + 31 * u, 10, 12);
    minaret(near, x - 49 * u, 62, 2.7); minaret(near, x + 49 * u, 62, 2.7);
    near.addRect(Rect.fromLTRB(x - 43 * u, base - 12 * u, x + 43 * u, base));
    final dark = Color.lerp(sky.colors.first, const Color(0xFF051A14), sky == PrayerSky.isha ? .3 : .62)!;
    canvas.drawPath(near, Paint()..color = dark);
    // Lit from inside while the sun is down.
    final lit = sky == PrayerSky.isha || sky == PrayerSky.fajr || sky == PrayerSky.maghrib;
    final window = Paint()..color = lit ? const Color(0xFFFFD36B) : Colors.white.withValues(alpha: .14);
    for (final (dx, h) in const [(-34.0, 7.0), (-22.0, 7.0), (0.0, 13.0), (22.0, 7.0), (34.0, 7.0)]) {
      final half = (h > 8 ? 3.6 : 2.0) * u, foot = base - (h > 8 ? 0 : 2) * u;
      canvas.drawPath(Path()
        ..moveTo(x + dx * u - half, foot)..lineTo(x + dx * u - half, foot - h * .55 * u)
        ..quadraticBezierTo(x + dx * u - half, foot - h * .9 * u, x + dx * u, foot - h * u)
        ..quadraticBezierTo(x + dx * u + half, foot - h * .9 * u, x + dx * u + half, foot - h * .55 * u)
        ..lineTo(x + dx * u + half, foot)..close(), window);
    }
  }

  @override
  bool shouldRepaint(_MosquePainter old) => old.sky != sky || old.base != base;
}
