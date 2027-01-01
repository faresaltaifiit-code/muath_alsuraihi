import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../widgets/ramadan_night.dart';
import 'duas_screen.dart';
import 'fasting_screen.dart';
import 'khatma_journey_screen.dart';
import 'ramadan_alerts_screen.dart';
import 'umrah_screen.dart';
import 'zakat_screen.dart';

const _cream = Color(0xFFFFF0C9);

/// A section of the page and where its lantern hangs: across the page, down the
/// room under the ceiling, how large it is, and its page.
typedef _Lamp = ({IconData icon, String title, double x, double y, double size, Widget Function() page});

const _lamps = <_Lamp>[
  (icon: Icons.menu_book_rounded, title: khatmaJourneyTitle, x: .50, y: .335, size: 1.22, page: KhatmaJourneyScreen.new),
  (icon: Icons.volunteer_activism_rounded, title: duasTitle, x: .172, y: .175, size: .95, page: DuasScreen.new),
  (icon: Icons.mosque_rounded, title: umrahTitle, x: .828, y: .175, size: .95, page: UmrahScreen.new),
  (icon: Icons.question_mark_rounded, title: fastingTitle, x: .338, y: .640, size: .95, page: FastingScreen.new),
  (icon: Icons.grain_rounded, title: zakatTitle, x: .662, y: .640, size: .95, page: ZakatScreen.new),
  (icon: Icons.notifications_rounded, title: ramadanAlertsTitle, x: .50, y: .835, size: .95, page: RamadanAlertsScreen.new),
];

/// «مِشكاة رمضان»: lanterns that come down from a carved ceiling, one for each
/// section. It is night here whatever the look of the app.
class MishkatScreen extends StatefulWidget {
  const MishkatScreen({super.key});

  @override
  State<MishkatScreen> createState() => _MishkatScreenState();
}

class _MishkatScreenState extends State<MishkatScreen> with SingleTickerProviderStateMixin {
  static const _seconds = 2.4;

  /// The lanterns come down and are lit, once.
  late final _enter = AnimationController(
      vsync: this, duration: Duration(milliseconds: (_seconds * 1000).round()));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _enter.value = 1;
    } else if (_enter.isDismissed) {
      _enter.forward();
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final ceiling = insets.top + 82;
    final still = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFF08150F),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        toolbarHeight: 60,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _cream,
        iconTheme: const IconThemeData(color: _cream),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        centerTitle: true,
        title: const Text('مِشكاة رمضان', style: TextStyle(
            fontFamily: AppFonts.title, fontSize: 26, height: 1.6,
            fontWeight: FontWeight.w700, color: _cream)),
      ),
      body: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        // The lowest name already leaves room for a thin bar of the phone.
        final h = box.maxHeight - math.max(0, insets.bottom - 30);
        final room = h - ceiling, unit = math.min(w * .247, h * .114);
        return Stack(children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: QuietLoop(
                period: const Duration(seconds: 44),
                builder: (context, turn) => CustomPaint(
                  key: const ValueKey('mishkat-lanterns'),
                  painter: _LanternsPainter(turn, _enter,
                      ceiling: ceiling, room: room, unit: unit, still: still),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0, right: 0, top: 0, height: ceiling + 24,
            child: RepaintBoundary(child: CustomPaint(painter: _CeilingPainter(ceiling))),
          ),
          Positioned(
            left: 0, right: 0, top: 0, height: ceiling,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: QuietLoop(
                  period: const Duration(seconds: 6),
                  builder: (context, turn) => CustomPaint(painter: _GleamPainter(turn)),
                ),
              ),
            ),
          ),
          for (final (i, lamp) in _lamps.indexed)
            Positioned(
              // Between the chains on either side.
              left: w * lamp.x - w * (i == 0 ? .125 : .15),
              width: w * (i == 0 ? .25 : .30),
              top: ceiling + room * lamp.y - unit * lamp.size * .62,
              child: _name(context, i, lamp, unit * lamp.size, small: h < 600),
            ),
        ]);
      }),
    );
  }

  /// The name under a lantern. The whole of the lantern can be touched.
  Widget _name(BuildContext context, int i, _Lamp lamp, double size, {required bool small}) {
    final from = .8 + i * .15;
    final main = i == 0;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => lamp.page())),
        child: Padding(
          padding: EdgeInsets.only(top: size * .99 + 2),
          child: FadeTransition(
            opacity: CurvedAnimation(parent: _enter,
                curve: Interval(from / _seconds, (from + .6) / _seconds)),
            // The names have their place under the lanterns and grow within it.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: Column(children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(lamp.title, softWrap: false, style: TextStyle(
                      fontFamily: AppFonts.title, height: 1.35, fontWeight: FontWeight.w700,
                      fontSize: small ? (main ? 18 : 16) : (main ? 21 : 18.5), color: _cream)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The night, and the lanterns that sway in it. A round ends where it began.
class _LanternsPainter extends CustomPainter {
  _LanternsPainter(this.turn, this.enter, {required this.ceiling, required this.room,
      required this.unit, required this.still}) : super(repaint: Listenable.merge([turn, enter]));
  final Animation<double> turn, enter;
  final double ceiling, room, unit;
  final bool still;

  static const _light = Color(0xFFFFE3A6);

  late final _icons = [
    for (final lamp in _lamps)
      TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(text: String.fromCharCode(lamp.icon.codePoint), style: TextStyle(
            fontFamily: lamp.icon.fontFamily, package: lamp.icon.fontPackage,
            fontSize: 25, color: AppColors.forestGreen)),
      )..layout(),
  ];

  /// A wave that goes [times] whole times through a round.
  double _wave(int times, double from) => math.sin(turn.value * times * 2 * math.pi + from);

  @override
  void paint(Canvas canvas, Size size) {
    final now = enter.value * _MishkatScreenState._seconds;
    canvas.drawRect(Offset.zero & size, Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Color(0xFF0E2C21), Color(0xFF08150F), Color(0xFF050D09)],
      ).createShader(Offset.zero & size));
    final random = math.Random(8);
    for (var k = 0; k < 60; k++) {
      canvas.drawCircle(
          Offset(random.nextDouble() * size.width, ceiling + random.nextDouble() * room),
          .5 + random.nextDouble() * .8,
          Paint()..color = _cream.withValues(
              alpha: (.12 + random.nextDouble() * .3) * (.7 + .3 * _wave(8 + k % 5, k * 1.0))));
    }

    _garlands(canvas, size.width, now);

    final sway = [for (var i = 0; i < _lamps.length; i++)
      still ? 0.0 : _wave(10, i * 1.2) * (i == 5 ? .035 : .045)];
    final at = [for (final (i, lamp) in _lamps.indexed) _hang(size.width, i, lamp, sway[i], now)];
    final lit = [for (var i = 0; i < _lamps.length; i++)
      Curves.easeOut.transform(((now - .5 - i * .22) / .7).clamp(0.0, 1.0))];

    for (final (i, lamp) in _lamps.indexed) {
      _shine(canvas, at[i], lamp.size * unit, lit[i], i);
    }
    // The dust in the light.
    for (var k = 0; k < 22; k++) {
      final life = (turn.value * (4 + random.nextInt(4)) + random.nextDouble()) % 1;
      canvas.drawCircle(
          Offset(random.nextDouble() * size.width + 5 * _wave(7, k * 1.0),
              ceiling + room * (1 - life)),
          .7 + random.nextDouble(),
          Paint()..color = _cream.withValues(alpha: .5 * math.sin(life * math.pi)));
    }
    // Chains first, so that none passes over a lantern.
    for (final (i, lamp) in _lamps.indexed) {
      final large = lamp.size * unit;
      final ring = at[i] + Offset(math.sin(sway[i]) * large * .56, -large * .56);
      // The last one hangs from under the name of the first.
      _chain(canvas, i == 5
          ? at[0] + Offset(0, _lamps[0].size * unit * .37 + math.max(54, unit * .60))
          : Offset(size.width * lamp.x, ceiling - 10), ring);
    }
    for (final (i, lamp) in _lamps.indexed) {
      _lantern(canvas, at[i], lamp.size * unit, sway[i], lit[i], _icons[i]);
    }
  }

  /// Strings of small lights: three under the ceiling, and two that cross the
  /// room behind the lanterns. For each its ends, how deep it falls, how strong
  /// its light is and how large the bulbs are.
  static const _strings = [
    (from: Offset(-.02, -.02), to: Offset(.333, -.02), dip: .062, light: .9, bulb: 1.7),
    (from: Offset(.333, -.02), to: Offset(.667, -.02), dip: .062, light: .9, bulb: 1.7),
    (from: Offset(.667, -.02), to: Offset(1.02, -.02), dip: .062, light: .9, bulb: 1.7),
    (from: Offset(-.04, .375), to: Offset(1.04, .375), dip: .155, light: .8, bulb: 1.6),
    (from: Offset(-.04, .70), to: Offset(1.04, .70), dip: .15, light: .7, bulb: 1.5),
  ];

  /// Where the bulbs are along each string while it hangs still, from 0 to 1.
  List<List<double>>? _bulbs;

  static final _glow = Paint()
    ..shader = const RadialGradient(colors: [Color(0x57FFCF73), Color(0x00FFCF73)])
        .createShader(Rect.fromCircle(center: Offset.zero, radius: 1));

  Path _wire(Offset a, Offset b, double deep) => Path()
    ..moveTo(a.dx, a.dy)
    ..quadraticBezierTo((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 + deep, b.dx, b.dy);

  void _garlands(Canvas canvas, double width, double now) {
    final show = ((now - .3) / 1.2).clamp(0.0, 1.0);
    if (show == 0) return;
    Offset at(Offset place) => Offset(width * place.dx, ceiling + room * place.dy);
    final bulbs = _bulbs ??= [
      for (final (:from, :to, :dip, light: _, bulb: _) in _strings)
        () {
          final a = at(from), b = at(to);
          final way = _wire(a, b, room * dip * 2).computeMetrics().first;
          final count = (way.length / 21).round();
          return [
            for (var i = 1; i < count; i++)
              (way.getTangentForOffset(way.length * i / count)!.position.dx - a.dx) / (b.dx - a.dx),
          ];
        }(),
    ];
    var k = 0;
    for (final (i, (:from, :to, :dip, :light, :bulb)) in _strings.indexed) {
      final a = at(from), b = at(to);
      final deep = room * dip * 2 + (still ? 0 : 1.6 * _wave(5, k * 1.0));
      canvas.drawPath(_wire(a, b, deep), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = const Color(0xFFD9B765).withValues(alpha: .34 * light * show));
      for (final t in bulbs[i]) {
        final place = Offset.lerp(a, b, t)! + Offset(0, 2 * t * (1 - t) * deep + 2.4);
        // Each breathes slowly, in its own time.
        final lit = light * show * (still ? .8 : .72 + .28 * _wave(6 + k * 7 % 4, k * 2.4));
        canvas
          ..save()
          ..translate(place.dx, place.dy)
          ..scale(bulb * 4.6)
          ..drawCircle(Offset.zero, 1, _glow..color = Colors.white.withValues(alpha: lit))
          ..restore()
          ..drawCircle(place, bulb,
              Paint()..color = const Color(0xFFFFE9B0).withValues(alpha: .9 * lit));
        k++;
      }
    }
  }

  Offset _hang(double width, int i, _Lamp lamp, double sway, double now) {
    final go = ((now - .05 - i * .10) / 1.1).clamp(0.0, 1.0);
    final down = room * lamp.y *
        (go == 1 ? 1 : 1 - math.pow(1 - go, 3) * math.cos(go * 5.5));
    return Offset(width * lamp.x - math.sin(sway) * down, ceiling + math.cos(sway) * down);
  }

  void _shine(Canvas canvas, Offset at, double large, double lit, int i) {
    final strong = .46 * lit * (.925 + .075 * _wave(12, i * 1.7));
    final glow = Rect.fromCircle(center: at, radius: large * 1.55);
    canvas.drawCircle(at, large * 1.55, Paint()
      ..shader = RadialGradient(colors: [
        const Color(0xFFFFCF73).withValues(alpha: strong),
        const Color(0xFFFFC766).withValues(alpha: strong * .3),
        const Color(0x00FFC766),
      ], stops: const [0, .45, 1]).createShader(glow));
    final reach = large * 1.35;
    final ray = Path()
      ..moveTo(0, 0)
      ..lineTo(-large * .13, -reach)
      ..lineTo(large * .13, -reach)
      ..close();
    final paint = Paint()
      ..shader = RadialGradient(colors: [
        _light.withValues(alpha: .13 * lit), _light.withValues(alpha: 0),
      ]).createShader(Rect.fromCircle(center: Offset.zero, radius: reach));
    canvas.save();
    canvas.translate(at.dx, at.dy);
    // Six eighths of a circle, after which each ray stands where another stood.
    canvas.rotate(turn.value * 1.5 * math.pi + i);
    for (var k = 0; k < 8; k++) {
      canvas.rotate(math.pi / 4);
      canvas.drawPath(ray, paint);
    }
    canvas.restore();
  }

  void _chain(Canvas canvas, Offset from, Offset to) {
    final way = to - from, count = math.max(1, (way.distance / 7).round());
    final link = way.distance / count;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..color = const Color(0xD9D9B765);
    canvas.save();
    canvas.translate(from.dx, from.dy);
    canvas.rotate(way.direction - math.pi / 2);
    for (var k = 0; k < count; k++) {
      canvas.drawOval(Rect.fromCenter(center: Offset(0, link * (k + .5)),
          width: k.isEven ? 3.4 : 1.2, height: link + 1), pen);
    }
    canvas.restore();
  }

  void _lantern(Canvas canvas, Offset at, double large, double sway, double lit, TextPainter icon) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(sway);
    canvas.translate(-large / 2, -large * .62);
    canvas.scale(large / 100);
    // Darker until its light comes.
    final dim = .45 + .55 * lit;
    if (lit < 1) {
      canvas.saveLayer(const Rect.fromLTRB(-80, -80, 180, 180), Paint()
        ..colorFilter = ColorFilter.matrix([
          dim, 0, 0, 0, 0, 0, dim, 0, 0, 0, 0, 0, dim, 0, 0, 0, 0, 0, 1, 0]));
    }
    paintLantern(canvas, .28 * lit);
    if (lit < 1) canvas.restore();
    const middle = Offset(50, 62.5);
    canvas.drawCircle(middle, 16.5, Paint()..color = const Color(0xD1FFF6D6));
    icon.paint(canvas, middle - Offset(icon.width / 2, icon.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LanternsPainter old) =>
      old.turn != turn || old.enter != enter || old.ceiling != ceiling ||
      old.room != room || old.unit != unit || old.still != still;
}

const _arches = 13;

/// The edge of the ceiling: a beam that ends in a row of small arches.
Path _edge(double width, double foot) {
  final w = width / _arches, d = w * .62;
  final edge = Path()..lineTo(0, foot - d);
  for (var k = 0; k < _arches; k++) {
    final x = k * w;
    edge
      ..cubicTo(x + w * .10, foot - d * .30, x + w * .36, foot - d * .32, x + w / 2, foot)
      ..cubicTo(x + w * .64, foot - d * .32, x + w * .90, foot - d * .30, x + w, foot - d);
  }
  return edge
    ..lineTo(width, 0)
    ..close();
}

class _CeilingPainter extends CustomPainter {
  const _CeilingPainter(this.foot);
  final double foot;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = _edge(size.width, foot);
    final beam = Rect.fromLTWH(0, 0, size.width, foot);
    canvas.drawShadow(edge, Colors.black, 9, false);
    canvas.drawPath(edge, Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Color(0xFF0B3227), AppColors.forestGreen],
      ).createShader(beam));
    // Half a carved star at each end.
    canvas.save();
    canvas.clipPath(edge);
    final carved = Paint()
      ..style = PaintingStyle.stroke
      ..color = _cream.withValues(alpha: .16);
    for (final x in [0.0, size.width]) {
      for (final radius in const [78.0, 49.9, 25.0]) {
        canvas.drawPath(Path()..addPolygon([
          for (var k = 0; k < 16; k++)
            Offset(x, foot * .52) + Offset.fromDirection(
                k * math.pi / 8 - math.pi / 2, radius * (k.isEven ? 1 : .74)),
        ], true), carved);
      }
    }
    canvas.restore();
    canvas.drawPath(edge, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFFE3BE67));
    final w = size.width / _arches, d = w * .62;
    canvas.drawLine(Offset(0, foot - d - 5), Offset(size.width, foot - d - 5), Paint()
      ..strokeWidth = .9
      ..color = AppColors.softGold.withValues(alpha: .5));
    for (var k = 0; k < _arches; k++) {
      canvas.drawCircle(Offset((k + .5) * w, foot - d * .62), 1.9,
          Paint()..color = const Color(0xFFFFE3A6));
    }
  }

  @override
  bool shouldRepaint(_CeilingPainter old) => old.foot != foot;
}

/// A light that passes along the ceiling, out of sight when a round begins.
class _GleamPainter extends CustomPainter {
  _GleamPainter(this.turn) : super(repaint: turn);
  final Animation<double> turn;

  @override
  void paint(Canvas canvas, Size size) {
    final at = turn.value * 1.6 - .3;
    final all = Offset.zero & size;
    canvas.clipPath(_edge(size.width, size.height));
    canvas.drawRect(all, Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerRight, end: Alignment.centerLeft,
        colors: const [Color(0x00FFE3A6), Color(0x26FFE3A6), Color(0x00FFE3A6)],
        stops: [for (final x in [at - .16, at, at + .16]) x.clamp(0.0, 1.0)],
      ).createShader(all));
  }

  @override
  bool shouldRepaint(_GleamPainter old) => old.turn != turn;
}
