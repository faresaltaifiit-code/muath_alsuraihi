import 'dart:math' as math;

import 'package:flutter/material.dart';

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
          child: CustomPaint(
            key: ValueKey(sky),
            painter: PrayerSkyPainter(sky: sky, base: ground),
          ),
        ),
      );
}

/// The sky of the hour over a mosque: where the sun or the moon stands, its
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
    final x = w * .235;
    final (at, radius) = switch (sky) {
      PrayerSky.fajr => (Offset(w * .312, base * .42), 11.5),
      PrayerSky.morning => (Offset(w * .305, base * .60), 13.0),
      PrayerSky.dhuhr => (Offset(x, base * .405), 12.0),
      PrayerSky.asr => (Offset(w * .162, base * .56), 14.0),
      PrayerSky.maghrib => (Offset(x, base - 7), 31.0),
      PrayerSky.isha => (Offset(w * .16, base * .42), 12.5),
    };
    final moon = sky == PrayerSky.fajr || sky == PrayerSky.isha;
    void glow(Offset center, double reach, double alpha) => canvas.drawCircle(center, reach, Paint()
      ..shader = RadialGradient(colors: [sky.light.withValues(alpha: alpha), sky.light.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: center, radius: reach)));
    if (moon) {
      final random = math.Random(9);
      for (var i = 0; i < (sky == PrayerSky.isha ? 46 : 14); i++) {
        final star = Offset(random.nextDouble() * w, random.nextDouble() * base * .8);
        canvas.drawCircle(star, .5 + random.nextDouble() * .9,
            Paint()..color = const Color(0xFFFFF0C9).withValues(alpha: .18 + random.nextDouble() * .5));
      }
    }
    // The first light, behind the mosque.
    if (sky == PrayerSky.fajr) glow(Offset(x, base + 6), 130, .62);
    glow(at, switch (sky) { PrayerSky.maghrib => 190, PrayerSky.isha => 62, PrayerSky.fajr => 40, PrayerSky.dhuhr => 105, _ => 120 },
        switch (sky) { PrayerSky.isha || PrayerSky.fajr => .24, PrayerSky.dhuhr => .5, _ => .6 });
    if (sky == PrayerSky.dhuhr || sky == PrayerSky.morning) {
      final ray = Paint()..color = sky.light.withValues(alpha: .75)..strokeWidth = 2..strokeCap = StrokeCap.round;
      for (var i = 0; i < 12; i++) {
        final way = Offset.fromDirection(i * math.pi / 6);
        canvas.drawLine(at + way * (radius + 4.5), at + way * (radius + (i.isEven ? 10 : 8)), ray);
      }
    }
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
    _mosque(canvas, size, x);
  }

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
  bool shouldRepaint(PrayerSkyPainter old) => old.sky != sky || old.base != base;
}
