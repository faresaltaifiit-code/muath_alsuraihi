import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/services/prayer_times_service.dart';
import '../../../core/services/sky_weather.dart';
import '../../../widgets/ramadan_night.dart' show QuietLoop;
import 'sky_clock.dart';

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

  /// The six times of [day]: the prayers, with the sunrise after fajr.
  static List<DateTime?> timesOf(PrayerDay? day) => [
        for (final prayer in PrayerName.values) ...[
          day?.timeFor(prayer),
          if (prayer == PrayerName.fajr) day?.sunrise,
        ],
      ];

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

  /// How far the night has come: none of it at maghrib, and all of it when the
  /// red twilight sets, at [end], or at isha where that is not known. It goes in
  /// steps too small to be seen, so that the sky is not drawn every second.
  static double nightAt(DateTime now, List<DateTime?> times, DateTime? end) {
    if (at(now, times) != maghrib) return at(now, times) == isha ? 1 : 0;
    final from = times[4], to = end ?? times[5];
    if (from == null || to == null) return 0;
    final whole = to.difference(from).inSeconds;
    if (whole <= 0) return 1;
    return ((now.difference(from).inSeconds / whole).clamp(0.0, 1.0) * 200).floor() / 200;
  }

  /// How far the day has come: none of it at the sunrise, and all of it at dhuhr.
  /// It goes in steps too small to be seen, as the night does.
  static double dayAt(DateTime now, List<DateTime?> times) {
    if (at(now, times) != morning) return at(now, times) == dhuhr ? 1 : 0;
    final from = times[1], to = times[2];
    if (from == null || to == null) return 1;
    final whole = to.difference(from).inSeconds;
    if (whole <= 0) return 1;
    return ((now.difference(from).inSeconds / whole).clamp(0.0, 1.0) * 400).floor() / 400;
  }

  /// Maghrib and isha are one evening, whose sky darkens little by little.
  bool get evening => this == maghrib || this == isha;
}

/// The foot of the sky at the head of a page: a curve with a gold edge.
class SkyCurve extends ShapeBorder {
  const SkyCurve();

  static const deep = 26.0;

  Path _path(Rect rect) => Path()
    ..moveTo(rect.left, rect.top)
    ..lineTo(rect.right, rect.top)
    ..lineTo(rect.right, rect.bottom - deep)
    ..quadraticBezierTo(rect.center.dx, rect.bottom + deep, rect.left, rect.bottom - deep)
    ..close();

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) => canvas.drawPath(
      Path()
        ..moveTo(rect.right, rect.bottom - deep)
        ..quadraticBezierTo(rect.center.dx, rect.bottom + deep, rect.left, rect.bottom - deep),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFFD9B765));

  @override
  ShapeBorder scale(double t) => this;
}

/// The glow of the red twilight, and the sky while it is at its strongest.
const _ember = Color(0xFFE08A4A);
const _dusk = [Color(0xFF07201A), Color(0xFF1F3A2A), Color(0xFF7A4A24)];

/// Between maghrib and isha, by way of the twilight.
Color _evening(Color maghrib, Color dusk, Color isha, double night) => night < .5
    ? Color.lerp(maghrib, dusk, night * 2)!
    : Color.lerp(dusk, isha, night * 2 - 1)!;

/// The sky from the sunrise to dhuhr, by how far the day has come: gold at the
/// horizon, then light, then the green of the noon.
const _daylight = <(double, List<Color>)>[
  (0, [Color(0xFF14503F), Color(0xFF4C7A55), Color(0xFFE2A458)]),
  (.11, [Color(0xFF1C6350), Color(0xFF66946A), Color(0xFFEDC27C)]),
  (.30, [Color(0xFF27796A), Color(0xFF5BA188), Color(0xFFDDD9A2)]),
  (.65, [Color(0xFF2C8873), Color(0xFF54A78D), Color(0xFFB4DBB9)]),
  (1, [Color(0xFF2F8F78), Color(0xFF58AE94), Color(0xFFA6D8C0)]),
];

List<Color> _dayColors(double day) {
  for (var i = 1; i < _daylight.length; i++) {
    final (from, before) = _daylight[i - 1];
    final (to, after) = _daylight[i];
    if (day <= to) {
      return [for (var j = 0; j < 3; j++) Color.lerp(before[j], after[j], (day - from) / (to - from))!];
    }
  }
  return _daylight.last.$2;
}

/// How much of what belongs to the night is seen: the stars come out late.
double _late(double night) => Curves.easeInOut.transform(((night - .3) / .7).clamp(0.0, 1.0));

/// The sky, which gives way slowly to the next one when its time comes.
class PrayerSkyView extends StatelessWidget {
  const PrayerSkyView({super.key, required this.sky, required this.ground, this.clear = 0, this.place, this.now,
      double? night, double? day})
      : night = night ?? (sky == PrayerSky.isha ? 1 : 0),
        day = day ?? (sky == PrayerSky.dhuhr ? 1 : 0);
  final PrayerSky sky;

  /// How far the night has come since maghrib, from [PrayerSky.nightAt].
  final double night;

  /// How far the day has come since the sunrise, from [PrayerSky.dayAt].
  final double day;

  /// The city whose weather is in the sky at [now]. Without it the sky is clear.
  final ({double latitude, double longitude})? place;
  final DateTime? now;

  /// How far the ground is from the top.
  final double ground;

  /// How much of the night is in the sky: clouds are white by day only.
  double get _darkness => sky == PrayerSky.fajr ? 1 : sky.evening ? math.min(1, .35 + night) : 0;

  /// Where the sky is free of the words of Home, from the top. Without them the
  /// whole of it is.
  final double clear;

  @override
  Widget build(BuildContext context) => place == null ? _view(context, SkyWeather.clear, 0) : ValueListenableBuilder(
      valueListenable: skyWeather,
      builder: (context, report, _) {
        final at = now ?? DateTime.now();
        return _view(context, report?.over(place, at) ?? SkyWeather.clear, report?.windOver(place, at) ?? 0);
      });

  Widget _view(BuildContext context, SkyWeather weather, int wind) => RepaintBoundary(
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero : const Duration(milliseconds: 1200),
          layoutBuilder: (current, previous) =>
              Stack(fit: StackFit.expand, children: [...previous, ?current]),
          child: Stack(key: ValueKey((sky.evening ? PrayerSky.maghrib : sky, weather, wind)), fit: StackFit.expand, children: [
            CustomPaint(painter: PrayerSkyPainter(sky: sky, night: night, day: day, base: ground, clear: clear)),
            // What moves lies between the sky and the mosque, and is drawn alone.
            RepaintBoundary(
              child: QuietLoop(
                period: const Duration(seconds: 24),
                builder: (context, turn) => CustomPaint(
                    key: const ValueKey('sky-life'),
                    painter: weather == SkyWeather.clear
                        ? _LifePainter(turn, sky: sky, night: night, base: ground, clear: clear, wind: wind)
                        : _WeatherPainter(turn, weather: weather, dark: _darkness, base: ground, wind: wind)),
              ),
            ),
            // Nothing hangs still in the air where nothing may move, and dust
            // is a wind already.
            if (wind == 2 && weather != SkyWeather.dust && !MediaQuery.disableAnimationsOf(context))
              RepaintBoundary(
                child: QuietLoop(
                  period: const Duration(seconds: 24),
                  builder: (context, turn) => CustomPaint(
                      key: const ValueKey('sky-wind'),
                      painter: _WindPainter(turn, dark: _darkness, base: ground, clear: clear)),
                ),
              ),
            RepaintBoundary(child: CustomPaint(painter: _MosquePainter(sky: sky, night: night, base: ground, clear: clear))),
          ]),
        ),
      );
}

/// Where the mosque stands, from the left of the card.
const _mosqueAt = .235;

/// The size of the mosque. On Home it leaves the clock its place above it.
double _mosqueSize(double base, double clear) => clear == 0
    ? (base / 118).clamp(.62, 1.1)
    : ((base - clear) / 150).clamp(.4, 1.42);

/// Where the clock of Home stands above the mosque: from the left of a sky that
/// is [width] wide, its top, and the height it has there.
({double x, double top, double height}) skyClockPlace(double width, double base, double clear) {
  final x = width * _mosqueAt;
  final room = math.max(0.0, base - clear - 56 * _mosqueSize(base, clear) - 4);
  // The sun is whole at the left end of its way, at the edge of the screen.
  final height = math.min(room, (x - 4) / SkyClock.reach * SkyClock.tall);
  return (x: x, top: clear + 2 + (room - height) / 2, height: height);
}

/// How far down a [part] of the sky is. On Home it begins beside the name.
double _down(double base, double clear, double part) {
  final from = clear == 0 ? 0 : clear - 53;
  return from + (base - from) * part;
}

/// The place and the size of the sun or the moon. On Home they go round the
/// clock, and only their light is in the sky.
(Offset, double) _lightOf(PrayerSky sky, double w, double base, double clear) {
  if (sky == PrayerSky.maghrib) return (Offset(w * _mosqueAt, base - 7), clear > 0 ? 0 : 31);
  if (clear > 0) {
    final (:x, :top, :height) = skyClockPlace(w, base, clear);
    return (Offset(x, top + height * .6), 0);
  }
  final (x, y, radius) = switch (sky) {
    PrayerSky.fajr => (.312, .42, 11.5),
    PrayerSky.morning => (.305, .60, 13.0),
    PrayerSky.dhuhr => (_mosqueAt, .405, 12.0),
    PrayerSky.asr => (.162, .56, 14.0),
    _ => (.16, .42, 12.5),
  };
  return (Offset(w * x, base * y), radius);
}

/// The sky of the hour behind a mosque: where the sun or the moon stands, its
/// light, the stars and the windows are those of the time of the day.
class PrayerSkyPainter extends CustomPainter {
  const PrayerSkyPainter({required this.sky, required this.base, this.clear = 0, this.night = 0, this.day = 0});
  final PrayerSky sky;
  final double night, day;

  /// The height of the ground, and where the sky is free above it.
  final double base, clear;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size, w = size.width;
    final light = sky == PrayerSky.morning || sky == PrayerSky.dhuhr;
    final colors = light ? _dayColors(day) : !sky.evening ? sky.colors : [
      for (var i = 0; i < 3; i++)
        _evening(PrayerSky.maghrib.colors[i], _dusk[i], PrayerSky.isha.colors[i], night),
    ];
    canvas.drawRect(all, Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors, stops: const [0, .55, 1])
          .createShader(Rect.fromLTWH(0, 0, w, base)));
    final x = w * _mosqueAt;
    void glow(Offset center, double reach, double alpha, [Color? color]) => canvas.drawCircle(center, reach, Paint()
      ..shader = RadialGradient(colors: [
        (color ?? sky.light).withValues(alpha: alpha), (color ?? sky.light).withValues(alpha: 0),
      ]).createShader(Rect.fromCircle(center: center, radius: reach)));
    void sun(Offset at, double radius) => canvas.drawCircle(at, radius, Paint()
      ..shader = RadialGradient(colors: sky.evening
          ? const [Color(0xFFFFEDB8), Color(0xFFFFC65A), Color(0xFFE79A35)]
          : const [Color(0xFFFFF9E2), Color(0xFFFFE08A), Color(0xFFF2BC4C)], stops: const [0, .6, 1])
          .createShader(Rect.fromCircle(center: at, radius: radius)));
    void moon(Offset at, double radius, double seen) => canvas.drawPath(Path.combine(PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: at, radius: radius)),
        Path()..addOval(Rect.fromCircle(center: at + Offset(radius * .46, -radius * .34), radius: radius * .84))),
        Paint()..color = (sky.evening ? PrayerSky.isha : sky).light.withValues(alpha: seen));
    if (sky.evening) {
      final late = _late(night);
      // The sun goes down behind the mosque, and its light reddens and leaves.
      final (low, wide) = _lightOf(PrayerSky.maghrib, w, base, clear);
      glow(low, 190 + 40 * math.sin(night * math.pi), .6 * (1 - night) + .20 * math.sin(night * math.pi),
          Color.lerp(PrayerSky.maghrib.light, _ember, math.min(1, night * 2)));
      final sunk = night / .25;
      if (wide > 0 && sunk < 1) {
        canvas..save()..clipRect(Rect.fromLTRB(0, 0, w, base));
        sun(low + Offset(0, (wide + 8) * sunk), wide);
        canvas.restore();
      }
      final (high, small) = _lightOf(PrayerSky.isha, w, base, clear);
      glow(high, 62, .24 * late, PrayerSky.isha.light);
      if (small > 0 && late > 0) moon(high, small, late);
    } else {
      final (at, radius) = _lightOf(sky, w, base, clear);
      // The gold of the sunrise, which leaves the horizon as the day comes.
      if (light && day < 1) glow(Offset(x, base + 10), 230, .75 * (1 - day), const Color(0xFFFFE3A0));
      // The first light, behind the mosque.
      if (sky == PrayerSky.fajr) glow(Offset(x, base + 6), 130, .62);
      glow(at, switch (sky) { PrayerSky.fajr => 40, PrayerSky.dhuhr => 105, _ => 120 },
          switch (sky) { PrayerSky.fajr => .24, PrayerSky.dhuhr => .5, _ => .6 });
      if (radius == 0) {
        // Drawn with the clock.
      } else if (sky == PrayerSky.fajr) {
        moon(at, radius, 1);
      } else {
        sun(at, radius);
      }
    }
    // A little darker behind the words, and further by day, when the sky is light.
    canvas.drawRect(all, Paint()
      ..shader = LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft,
          colors: [const Color(0x66051A14), Color(light ? 0x52051A14 : 0x40051A14), const Color(0x00051A14)],
          stops: light ? const [0, .48, .74] : const [0, .42, .62]).createShader(all));
  }

  @override
  bool shouldRepaint(PrayerSkyPainter old) =>
      old.sky != sky || old.night != night || old.day != day || old.base != base || old.clear != clear;
}

/// What lives in the sky: stars that glitter and one that falls, clouds, birds
/// and the rays of the sun. A round of it ends where it began.
class _LifePainter extends CustomPainter {
  _LifePainter(this.turn, {required this.sky, required this.night, required this.base, required this.clear,
      required this.wind}) : super(repaint: turn);
  final Animation<double> turn;
  final PrayerSky sky;
  final double night, base, clear;
  final int wind;

  /// A wave that goes [times] whole times through a round.
  double _wave(int times, [double from = 0]) =>
      math.sin((turn.value * times + from) * 2 * math.pi);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    canvas.clipRect(Rect.fromLTRB(0, 0, w, base));
    final (at, radius) = _lightOf(sky, w, base, clear);
    switch (sky) {
      case PrayerSky.fajr:
        _breath(canvas, Offset(w * _mosqueAt, base + 4), 120, .20);
        _stars(canvas, w, 40, .8);
        _falling(canvas, .22, Offset(w * .60, _down(base, clear, .04)), Offset(w * .36, _down(base, clear, .42)), .8);
        _birds(canvas, w, .56, .30, 3);
      case PrayerSky.morning:
        _rays(canvas, at, radius);
        _dayClouds(canvas, w);
        _birds(canvas, w, .02, .32, 5);
        _birds(canvas, w, .52, .46, 3);
      case PrayerSky.dhuhr:
        _breath(canvas, at, 70, .22);
        _rays(canvas, at, radius);
        _dayClouds(canvas, w);
      case PrayerSky.asr:
        _breath(canvas, at, 80, .22);
        _clouds(canvas, w, .22);
        _birds(canvas, w, .12, .34, 4);
        _motes(canvas, w);
      case PrayerSky.maghrib || PrayerSky.isha:
        final late = _late(night);
        if (night < 1) {
          _breath(canvas, _lightOf(PrayerSky.maghrib, w, base, clear).$1, 120, .26 * (1 - night), PrayerSky.maghrib.light);
          _clouds(canvas, w, .22 * (1 - night));
          _motes(canvas, w, 1 - night);
        }
        // The birds are home before the dark.
        if (night < .4) {
          _birds(canvas, w, .02, .30, 6, 1 - night / .4);
          _birds(canvas, w, .50, .42, 4, 1 - night / .4);
        }
        if (late > 0) {
          _breath(canvas, _lightOf(PrayerSky.isha, w, base, clear).$1, 46, .16 * late, PrayerSky.isha.light);
          _stars(canvas, w, 120, 1.1 * late);
          // Two in the clear part of the sky, one far and faint.
          _falling(canvas, .10, Offset(w * .60, _down(base, clear, .04)), Offset(w * .33, _down(base, clear, .50)), late);
          _falling(canvas, .43, Offset(w * .40, _down(base, clear, .02)), Offset(w * .06, _down(base, clear, .34)), .85 * late);
          _falling(canvas, .74, Offset(w * .92, _down(base, clear, .03)), Offset(w * .66, _down(base, clear, .30)), .55 * late);
        }
    }
  }

  void _breath(Canvas canvas, Offset at, double reach, double alpha, [Color? color]) {
    final strong = alpha * (.5 + .5 * _wave(5));
    canvas.drawCircle(at, reach, Paint()
      ..shader = RadialGradient(colors: [
        (color ?? sky.light).withValues(alpha: strong), (color ?? sky.light).withValues(alpha: 0),
      ]).createShader(Rect.fromCircle(center: at, radius: reach)));
  }

  /// Fainter behind the words, which stand on the right.
  double _clear(double x, double w, [double faint = .45]) => 1 - faint * ((x / w - .36) / .20).clamp(0.0, 1.0);

  void _stars(Canvas canvas, double w, int count, double strong) {
    final random = math.Random(9);
    for (var i = 0; i < count; i++) {
      final star = Offset(random.nextDouble() * w, random.nextDouble() * _down(base, clear, .86));
      final radius = .45 + random.nextDouble() * .95, light = .30 + random.nextDouble() * .60;
      final glitter = .60 + .40 * _wave(3 + random.nextInt(9), random.nextDouble());
      final color = const Color(0xFFFFF0C9)
          .withValues(alpha: math.min(1, light * glitter * strong) * _clear(star.dx, w));
      canvas.drawCircle(star, radius, Paint()..color = color);
      // The brightest throw four rays when they glitter.
      if (i % 7 == 0 && star.dx < w * .56 && star.dy > _down(base, clear, .28)) {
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
    if (radius == 0) return;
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
      final x = ((from + turn.value * (1 + wind)) % 1) * (w + 160) - 80;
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

  /// White clouds, lit from above, for the light of the day.
  void _dayClouds(Canvas canvas, double w) {
    for (final (from, y, wide) in const [(.10, .38, 74.0), (.46, .30, 60.0), (.80, .20, 52.0)]) {
      final x = ((from + turn.value * (1 + wind)) % 1) * (w + 200) - 100, foot = base * y, high = wide * .20;
      final alpha = .85 * _clear(x, w, .78);
      canvas.drawPath(
          Path()
            ..addRRect(RRect.fromLTRBR(x - wide / 2, foot - high, x + wide / 2, foot, Radius.circular(high / 2)))
            ..addOval(Rect.fromCircle(center: Offset(x - wide * .14, foot - high * .95), radius: wide * .17))
            ..addOval(Rect.fromCircle(center: Offset(x + wide * .12, foot - high * 1.25), radius: wide * .21))
            ..addOval(Rect.fromCircle(center: Offset(x + wide * .31, foot - high * .6), radius: wide * .11)),
          Paint()
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6)
            ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
              const Color(0xFFFFFDF3).withValues(alpha: alpha), const Color(0xFFFFFDF3).withValues(alpha: alpha * .35),
            ]).createShader(Rect.fromLTRB(x - wide / 2, foot - wide * .5, x + wide / 2, foot)));
    }
  }

  /// A few birds that cross the sky together, from the right to the left.
  void _birds(Canvas canvas, double w, double when, double high, int count, [double seen = 1]) {
    final go = ((turn.value - when) % 1) / .46;
    if (go >= 1) return;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF051A14).withValues(alpha: (sky == PrayerSky.fajr ? .55 : .70) * seen);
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

  void _motes(Canvas canvas, double w, [double seen = 1]) {
    final random = math.Random(5);
    for (var i = 0; i < 16; i++) {
      final life = (turn.value * (2 + random.nextInt(3)) + random.nextDouble()) % 1;
      final x = random.nextDouble() * w * .56 + 5 * _wave(2, i / 16);
      canvas.drawCircle(Offset(x, base * (1 - life * .8)), .6 + random.nextDouble() * .8,
          Paint()..color = sky.light.withValues(alpha: .6 * seen * math.sin(life * math.pi)));
    }
  }

  @override
  bool shouldRepaint(_LifePainter old) =>
      old.turn != turn || old.sky != sky || old.night != night || old.base != base || old.clear != clear ||
      old.wind != wind;
}

/// The weather of the city over the sky of the hour: clouds, rain, thunder and
/// dust. All of it is slow, and a round ends where it began.
class _WeatherPainter extends CustomPainter {
  _WeatherPainter(this.turn, {required this.weather, required this.dark, required this.base, required this.wind}) : super(repaint: turn);
  final Animation<double> turn;
  final SkyWeather weather;
  final double dark, base;
  final int wind;

  static const _far = <(double, double, double)>[(.02, .30, 126), (.34, .38, 110), (.60, .25, 130), (.84, .40, 110)];
  static const _near = <(double, double, double)>[(.17, .46, 96), (.44, .21, 104), (.70, .47, 88), (.94, .24, 100)];
  static const _heavyFar = <(double, double, double)>[(.02, .28, 136), (.30, .36, 122), (.55, .24, 146), (.82, .37, 128)];
  static const _heavyNear = <(double, double, double)>[(.15, .22, 116), (.43, .36, 104), (.68, .34, 110), (.93, .21, 116)];

  Color _of(int day, int night) => Color.lerp(Color(day), Color(night), dark)!;

  /// Fainter behind the words, which stand on the right.
  double _soft(double part) => part < .48 ? 1 : part > .62 ? .42 : 1 - .58 * (part - .48) / .14;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, all = Rect.fromLTRB(0, 0, w, base);
    canvas.clipRect(all);
    void tint(Color top, Color foot) => canvas.drawRect(all, Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, foot])
          .createShader(all));
    switch (weather) {
      case SkyWeather.clear:
        break;
      case SkyWeather.cloud:
        tint(_of(0x662B4B44, 0x6617332C), _of(0x667FA096, 0x553A5C52));
        _stars(canvas, w, 26);
        _clouds(canvas, w, _far, _of(0xB3E4EEE8, 0x997C9A90));
        _clouds(canvas, w, _near, _of(0xE6FFFFFF, 0xB3A9C2B8));
      case SkyWeather.rain || SkyWeather.storm:
        tint(_of(0xAA203A3A, 0x99060E14), _of(0x99507570, 0x88223C40));
        if (weather == SkyWeather.storm) _lightning(canvas, w);
        _clouds(canvas, w, _heavyFar, _of(0xCC8FAAA1, 0xB354706C));
        _clouds(canvas, w, _heavyNear, _of(0xD9BACDC5, 0xCC7E9A95));
        _rain(canvas, w, weather == SkyWeather.storm ? 130 : 100);
      case SkyWeather.dust:
        tint(_of(0xB3857546, 0xAA3A2F18), _of(0xC9CFB072, 0xB3796335));
        _stars(canvas, w, 10);
        _dust(canvas, w);
        // Darker behind the words: dust by day is as light as they are.
        canvas.drawRect(all, Paint()
          ..shader = LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, stops: const [0, .46, .72],
              colors: [_of(0x8A3A2C10, 0x403A2C10), _of(0x6E3A2C10, 0x303A2C10), const Color(0x003A2C10)]).createShader(all));
    }
  }

  void _clouds(Canvas canvas, double w, List<(double, double, double)> clouds, Color color) {
    for (final (from, y, wide) in clouds) {
      final x = ((from + turn.value * (1 + wind)) % 1) * (w + 200) - 100, foot = base * y, high = wide * .20;
      final alpha = color.a * _soft(x / w);
      canvas.drawPath(
          Path()
            ..addRRect(RRect.fromLTRBR(x - wide / 2, foot - high, x + wide / 2, foot, Radius.circular(high / 2)))
            ..addOval(Rect.fromCircle(center: Offset(x - wide * .14, foot - high * .95), radius: wide * .17))
            ..addOval(Rect.fromCircle(center: Offset(x + wide * .12, foot - high * 1.25), radius: wide * .21))
            ..addOval(Rect.fromCircle(center: Offset(x + wide * .31, foot - high * .6), radius: wide * .11)),
          Paint()
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6)
            ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: [color.withValues(alpha: alpha), color.withValues(alpha: alpha * .35)])
                .createShader(Rect.fromLTRB(x - wide / 2, foot - wide * .5, x + wide / 2, foot)));
    }
  }

  void _stars(Canvas canvas, double w, int count) {
    if (dark == 0) return;
    final random = math.Random(9);
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
          Offset(random.nextDouble() * w, random.nextDouble() * base * .8), .5 + random.nextDouble() * .9,
          Paint()..color = const Color(0xFFFFF0C9).withValues(alpha: (.25 + random.nextDouble() * .4) * dark));
    }
  }

  void _rain(Canvas canvas, double w, int drops) {
    // A wind carries it the way the clouds go.
    final (lean, aside) = wind == 2 ? (52.0, 46.0) : (-26.0, 0.0);
    final random = math.Random(4);
    final pen = Paint()
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < drops; i++) {
      final x = random.nextDouble() * (w + 40) - aside;
      final go = (turn.value * (20 + random.nextInt(9)) + random.nextDouble()) % 1;
      final long = 10 + random.nextDouble() * 10, top = Offset(x + go * lean, base * (.24 + go * .78));
      canvas.drawLine(top, top + Offset(long * lean / 118, long),
          pen..color = const Color(0xFFDDF0EA).withValues(alpha: .66 * _soft(x / w)));
    }
  }

  /// A bolt that comes and goes slowly, twice in a round: it never flashes.
  void _lightning(Canvas canvas, double w) {
    final away = (turn.value * 2 + .5) % 1 - .5;
    final seen = math.pow(math.cos((away / .11).clamp(-1.0, 1.0) * math.pi / 2), 2).toDouble();
    if (seen < .01) return;
    // On a narrow phone the name of the app reaches further in.
    final aside = w < 360 ? w * .115 : 0.0;
    final heart = Offset(w * .55 - aside, base * .36);
    canvas.drawCircle(heart, 190, Paint()
      ..shader = RadialGradient(colors: [
        const Color(0xFFE9F4FF).withValues(alpha: .5 * seen), const Color(0x00E9F4FF),
      ]).createShader(Rect.fromCircle(center: heart, radius: 190)));
    final bolt = Path()..addPolygon([
      for (final (x, y) in const [(.530, .34), (.487, .50), (.520, .50), (.470, .70), (.560, .47), (.525, .47), (.565, .34)])
        Offset(w * x - aside, base * y),
    ], true);
    canvas
      ..drawPath(bolt, Paint()
        ..color = const Color(0xFFFFE9A8).withValues(alpha: .66 * seen)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9))
      ..drawPath(bolt, Paint()..color = const Color(0xFFFFF4CF).withValues(alpha: seen));
  }

  void _dust(Canvas canvas, double w) {
    for (var i = 0; i < 5; i++) {
      final y = base * (.30 + i * .15), wide = 46 + i * 5.0;
      final top = Path(), foot = <Offset>[];
      for (var x = -12.0; x <= w + 12; x += 12) {
        final at = y + 9 * math.sin(x / 58 + i * 1.7 + turn.value * 2 * math.pi * (i.isEven ? 1 : 2));
        x < 0 ? top.moveTo(x, at - wide / 2) : top.lineTo(x, at - wide / 2);
        foot.add(Offset(x, at + wide / 2));
      }
      for (final point in foot.reversed) {
        top.lineTo(point.dx, point.dy);
      }
      // Soft at both sides without a blur, which would be worked out every frame.
      final color = const Color(0xFFF0D9A4).withValues(alpha: .2 - .07 * dark);
      canvas.drawPath(top..close(), Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0), color, color.withValues(alpha: 0)])
            .createShader(Rect.fromLTRB(0, y - wide / 2 - 5, w, y + wide / 2 + 5)));
    }
    final random = math.Random(8);
    for (var i = 0; i < 80; i++) {
      final part = (random.nextDouble() + turn.value * (2 + random.nextInt(3))) % 1;
      canvas.drawCircle(Offset(part * w, base * (.2 + random.nextDouble() * .8)), .6 + random.nextDouble(),
          Paint()..color = const Color(0xFFFFEFC6).withValues(alpha: .55 * _soft(part)));
    }
  }

  @override
  bool shouldRepaint(_WeatherPainter old) =>
      old.turn != turn || old.weather != weather || old.dark != dark || old.base != base || old.wind != wind;
}

/// A wind over the city: breaths that run through the free part of the sky and
/// curl, and leaves that it carries. They go before they reach the words.
class _WindPainter extends CustomPainter {
  _WindPainter(this.turn, {required this.dark, required this.base, required this.clear}) : super(repaint: turn);
  final Animation<double> turn;
  final double dark, base, clear;

  /// When each begins in a round, how high it is, where it ends and its curl.
  static const _breaths = <(double, double, double, double)>[
    (.00, .455, .70, 18), (.10, .40, .52, 15), (.20, .16, .48, 15), (.30, .36, .46, 0), (.40, .11, .72, 0),
    (.50, .39, .50, 17), (.60, .15, .55, 16), (.70, .41, .76, 0), (.80, .12, .66, 0), (.90, .37, .48, 14),
  ];

  static const _colors = [Color(0xFFE9C36A), Color(0xFFD9A441), Color(0xFFBFD9A0), Color(0xFFF0DDA6)];

  /// Each leaf: how many times it crosses in a round, where it begins, how high
  /// it is and its size.
  static final _leaves = () {
    final random = math.Random(21);
    return [
      for (var i = 0; i < 15; i++)
        (3 + random.nextInt(3), random.nextDouble(), .24 + random.nextDouble() * .56, 4.8 + random.nextDouble() * 3.4),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    canvas.clipRect(Rect.fromLTRB(0, 0, w, base));
    // Where there is no clock the words take most of the height.
    final right = clear == 0 ? .42 : 1.0;
    final ink = Color.lerp(Colors.white, const Color(0xFFCFE3DB), dark)!;
    for (final (begins, high, end, curl) in _breaths) {
      final go = ((turn.value - begins) % 1) / .20;
      if (go >= 1) continue;
      final y = base * high;
      // One beside the name ends before it, however small the phone is.
      final beside = y - curl * 1.8 < clear && y + 8 > clear - 53;
      _breath(canvas, w, go, y, w * math.min(end, beside ? .42 : right), curl, ink);
    }
    for (final (index, (times, begins, high, big)) in _leaves.indexed) {
      final part = (begins + turn.value * times) % 1, x = part * (w + 60) - 30, round = part * 2 * math.pi;
      final y = base * high + 15 * math.sin(round * 1.5 + index) + 5 * math.sin(round * 4 + index * 2);
      final edge = math.min(right, y > base * .40 ? .50 : .56);
      final seen = .95 * (1 - ((x / w - edge + .08) / .08).clamp(0.0, 1.0)) * (1 - .15 * dark);
      if (seen > 0) _leaf(canvas, Offset(x, y), round * (index.isEven ? 2 : -2) + index, big, _colors[index % 4], seen);
    }
  }

  void _breath(Canvas canvas, double w, double go, double y, double stop, double curl, Color ink) {
    final path = Path()
      ..moveTo(-60, y + 6)
      ..cubicTo(stop * .25, y - 12, stop * .55, y + 13, stop, y);
    if (curl > 0) {
      path
        ..arcToPoint(Offset(stop + curl * .55, y - curl * 1.25), radius: Radius.circular(curl * .78), clockwise: false)
        ..arcToPoint(Offset(stop - curl * .35, y - curl * .75), radius: Radius.circular(curl * .56), clockwise: false);
    }
    final way = path.computeMetrics().first, long = way.length * .46;
    final tail = Curves.easeInOutSine.transform(go) * (way.length + long) - long;
    const parts = 18;
    for (var i = 0; i < parts; i++) {
      final from = tail + long * i / parts, to = tail + long * (i + 1) / parts;
      if (to <= 0 || from >= way.length) continue;
      // Thin and faint at both of its ends.
      final body = math.sin((i + .5) / parts * math.pi);
      final at = way.getTangentForOffset(from.clamp(0, way.length))!.position.dx / w;
      canvas.drawPath(way.extractPath(math.max(0, from), math.min(way.length, to + .15)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8 + 1.9 * body
        ..color = ink.withValues(alpha: .6 * body * (1 - .55 * ((at - .6) / .4).clamp(0.0, 1.0))));
    }
  }

  void _leaf(Canvas canvas, Offset at, double spin, double big, Color color, double seen) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(spin)
      // It turns over as it flies.
      ..scale(1, .45 + .55 * math.cos(spin * 1.5).abs())
      ..drawPath(
          Path()
            ..moveTo(-big, 0)
            ..quadraticBezierTo(-big * .1, -big * .95, big, 0)
            ..quadraticBezierTo(-big * .1, big * .95, -big, 0),
          Paint()..color = color.withValues(alpha: seen))
      ..drawLine(Offset(-big * 1.35, 0), Offset(big * .6, 0), Paint()
        ..strokeWidth = .6
        ..color = const Color(0xFF5E4717).withValues(alpha: .6 * seen))
      ..restore();
  }

  @override
  bool shouldRepaint(_WindPainter old) =>
      old.turn != turn || old.dark != dark || old.base != base || old.clear != clear;
}

/// The mosque and the roofs, in front of all that moves.
class _MosquePainter extends CustomPainter {
  const _MosquePainter({required this.sky, required this.night, required this.base, required this.clear});
  final PrayerSky sky;
  final double night, base, clear;

  @override
  void paint(Canvas canvas, Size size) => _mosque(canvas, size, size.width * _mosqueAt);

  void _mosque(Canvas canvas, Size size, double x) {
    final u = _mosqueSize(base, clear);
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
    Color wall(PrayerSky sky) =>
        Color.lerp(sky.colors.first, const Color(0xFF051A14), sky == PrayerSky.isha ? .3 : .62)!;
    final dark = sky.evening ? Color.lerp(wall(PrayerSky.maghrib), wall(PrayerSky.isha), night)! : wall(sky);
    canvas.drawPath(near, Paint()..color = dark);
    // Lit from inside while the sun is down.
    final lit = sky.evening || sky == PrayerSky.fajr;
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
  bool shouldRepaint(_MosquePainter old) =>
      old.sky != sky || old.night != night || old.base != base || old.clear != clear;
}
