import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';

/// Turns without end while it is on the screen. It rests behind another tab, and
/// for whoever asked the phone for less motion.
class QuietLoop extends StatefulWidget {
  const QuietLoop({super.key, required this.period, required this.builder});
  final Duration period;
  final Widget Function(BuildContext context, Animation<double> turn) builder;

  @override
  State<QuietLoop> createState() => _QuietLoopState();
}

class _QuietLoopState extends State<QuietLoop> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: widget.period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.value = 0;
    } else if (!Visibility.of(context)) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _turn);
}

/// A Ramadan night with a lantern that sways from the top of it.
class RamadanNight extends StatelessWidget {
  const RamadanNight({super.key, required this.lantern, required this.child});

  /// The width of the lantern.
  final double lantern;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
          // As tall as the card, so that the words stand in its middle.
          fit: StackFit.passthrough, children: [
        const Positioned.fill(child: CustomPaint(painter: _NightPainter())),
        Positioned.fill(
          child: RepaintBoundary(
            child: QuietLoop(
              period: const Duration(seconds: 4),
              builder: (context, turn) =>
                  CustomPaint(painter: _LanternPainter(lantern, turn)),
            ),
          ),
        ),
        child,
      ]);
}

/// A word in gold with a light that passes over it.
class ShiningWord extends StatelessWidget {
  const ShiningWord(this.word, {super.key, this.size = 18});
  final String word;
  final double size;

  static const _gold = Color(0xFFEBCB7C);

  @override
  Widget build(BuildContext context) => QuietLoop(
        period: const Duration(seconds: 2),
        builder: (context, turn) => AnimatedBuilder(
          animation: turn,
          builder: (context, child) {
            final at = 1.6 - 3.2 * turn.value;
            return ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (box) => LinearGradient(
                begin: Alignment(at - .55, 0),
                end: Alignment(at + .55, .25),
                colors: const [_gold, Color(0xFFFFFBEA), _gold],
              ).createShader(box),
              child: child,
            );
          },
          child: Text(word, softWrap: false, style: TextStyle(
              fontSize: size, height: 1.35, fontWeight: FontWeight.w700, color: Colors.white)),
        ),
      );
}

class _NightPainter extends CustomPainter {
  const _NightPainter();

  static const _stars = [(.30, .16, 1.1), (.52, .84, 1.0), (.035, .90, 1.2), (.60, .12, .9)];

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawRect(all, Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF1C6B57), Color(0xFF0B3227)],
      ).createShader(all));
    for (final (x, y, radius) in _stars) {
      canvas.drawCircle(Offset(size.width * x, size.height * y), radius,
          Paint()..color = const Color(0xCCFFE9B0));
    }
  }

  @override
  bool shouldRepaint(_NightPainter old) => false;
}

class _LanternPainter extends CustomPainter {
  _LanternPainter(this.lantern, this.turn) : super(repaint: turn);
  final double lantern;
  final Animation<double> turn;

  /// Where the cord is held, above the card.
  static const _hook = -14.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final angle = turn.value * 2 * math.pi;
    // In the middle of the height that its cord leaves.
    final x = size.width - lantern * .64, top = (size.height - lantern) * .62;
    canvas.translate(x, _hook);
    canvas.rotate(math.sin(angle) * .085);
    canvas.translate(-x, -_hook);
    canvas.drawLine(Offset(x, _hook), Offset(x, top + lantern * .04), Paint()
      ..color = AppColors.softGold.withValues(alpha: .7)
      ..strokeWidth = 1);
    canvas.translate(x - lantern / 2, top);
    canvas.scale(lantern / 100);
    _paintLantern(canvas, .5 + .13 * math.sin(angle + 1));
  }

  /// In a box 100 wide and 100 high.
  static void _paintLantern(Canvas canvas, double light) {
    final glow = Rect.fromCircle(center: const Offset(50, 60), radius: 74);
    canvas.drawCircle(glow.center, 74, Paint()
      ..shader = RadialGradient(colors: [
        const Color(0xFFFFE08A).withValues(alpha: light), const Color(0x00FFE08A)])
          .createShader(glow));
    final metal = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFBEFCB), Color(0xFFE3BE67), Color(0xFFC4933A)],
    ).createShader(const Rect.fromLTWH(22, 6, 56, 90));
    final gold = Paint()..shader = metal;
    Paint line(double width) => Paint()
      ..shader = metal
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    void band(double left, double top, double bottom) => canvas.drawRRect(
        RRect.fromLTRBR(left, top, 100 - left, bottom, const Radius.circular(2.5)), gold);

    canvas.drawCircle(const Offset(50, 8), 5, line(3.6));
    canvas.drawPath(
        Path()
          ..moveTo(27, 36)
          ..cubicTo(30, 25, 45, 24, 50, 13)
          ..cubicTo(55, 24, 70, 25, 73, 36)
          ..close(),
        gold);
    band(23, 37.5, 42.5);
    final glass = Path()
      ..moveTo(30, 45)
      ..lineTo(70, 45)
      ..quadraticBezierTo(81, 61, 68, 81)
      ..lineTo(32, 81)
      ..quadraticBezierTo(19, 61, 30, 45)
      ..close();
    canvas.drawPath(glass, Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFFFFF6D6), Color(0xFFFFD871), Color(0xFFE09F2C)],
        stops: [0, .5, 1],
      ).createShader(Rect.fromCircle(center: const Offset(50, 62), radius: 30)));
    canvas.drawPath(glass, line(4));
    canvas.drawPath(Path()..moveTo(41, 45)..quadraticBezierTo(35, 62, 42, 81), line(3));
    canvas.drawPath(Path()..moveTo(59, 45)..quadraticBezierTo(65, 62, 58, 81), line(3));
    band(27, 83, 88);
    canvas.drawPath(
        Path()
          ..moveTo(38, 90)
          ..lineTo(62, 90)
          ..lineTo(66, 97)
          ..lineTo(34, 97)
          ..close(),
        gold);
  }

  @override
  bool shouldRepaint(_LanternPainter old) => old.lantern != lantern || old.turn != turn;
}
