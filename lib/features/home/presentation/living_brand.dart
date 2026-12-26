import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/ramadan_night.dart' show QuietLoop;

/// The mark, the name and the words under it, on the sky of Home in either look. Every few
/// seconds a light draws the star of the mark, then passes over the name. The
/// mark itself is the picture of the app, and nothing in it is redrawn.
class LivingBrand extends StatelessWidget {
  const LivingBrand({super.key});

  static const period = Duration(seconds: 5);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    const ink = AppColors.darkText;
    final style = theme.textTheme.displaySmall?.copyWith(
        fontSize: 17, height: 1.4, fontWeight: FontWeight.w700, color: ink);
    final name = AppNameText(style: style);
    return QuietLoop(
      period: period,
      builder: (context, turn) => Row(children: [
        Stack(children: [
          const BrandMark(size: 44),
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(44 * .23),
            border: Border.all(color: const Color(0xCCD9B765)),
          ))),
          if (!still)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                      key: const ValueKey('brand-light'), painter: _StarLightPainter(turn)),
                ),
              ),
            ),
        ]),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (still) name else RepaintBoundary(
                child: AnimatedBuilder(
                  animation: turn,
                  builder: (context, child) {
                    // From the right to the left, once the star is drawn.
                    final at = 1.8 - 3.6 * _between(turn.value, 1.9, 3.5);
                    return ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (box) => LinearGradient(
                        begin: Alignment(at - .45, -.2),
                        end: Alignment(at + .45, .2),
                        colors: const [ink, Color(0xFFE8B24C), ink],
                      ).createShader(box),
                      child: child,
                    );
                  },
                  child: name,
                ),
              ),
              // Clear of the tail of the last letter of the name.
              const SizedBox(height: 4),
              Container(width: 80, height: 1, decoration: BoxDecoration(gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd,
                stops: const [0, .55, 1],
                colors: [AppColors.softGold, AppColors.softGold, AppColors.softGold.withValues(alpha: 0)],
              ))),
              const SizedBox(height: 3),
              Text('رفيقك في الطاعة',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.softGold,
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                  )),
            ],
          ),
        ),
      ]),
    );
  }
}

/// How far the round is between two of its seconds, from 0 to 1.
double _between(double turn, double from, double to) =>
    ((turn * LivingBrand.period.inSeconds - from) / (to - from)).clamp(0.0, 1.0);

class _StarLightPainter extends CustomPainter {
  _StarLightPainter(this.turn) : super(repaint: turn);
  final Animation<double> turn;

  static const _white = Color(0xFFFFF6DC), _gold = Color(0xFFFFD27A);

  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width, middle = size.center(Offset.zero);
    void glow(Offset at, double reach, Color color) => canvas.drawCircle(at, reach, Paint()
      ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: at, radius: reach)));

    final left = 1 - _between(turn.value, 2.6, 3.7);
    if (left > 0) {
      // The star of the picture, in the measures of the picture.
      final star = Path()..addPolygon([
        for (var i = 0; i < 16; i++)
          middle + Offset.fromDirection(
              i * math.pi / 8 - math.pi / 2, wide * (i.isEven ? .2305 : .1487)),
      ], true);
      final way = star.computeMetrics().first;
      final drawn = Curves.easeInOutCubic.transform(_between(turn.value, 0, 2));
      final part = way.extractPath(0, way.length * drawn);
      Paint line(double width, Color color) => Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width
        ..color = color;
      canvas
        ..drawPath(part, line(wide * .075, _gold.withValues(alpha: .16 * left)))
        ..drawPath(part, line(wide * .045, _gold.withValues(alpha: .34 * left)))
        ..drawPath(part, line(wide * .017, _white.withValues(alpha: left)));
      if (drawn > 0 && drawn < 1) {
        glow(way.getTangentForOffset(way.length * drawn)!.position, wide * .08, _white);
      }
    }
    // The star is whole: the book shines, and hands its light to the name.
    final shine = 1 - (2 * _between(turn.value, 1.8, 3.4) - 1).abs();
    if (shine > 0) glow(middle, wide * .34, const Color(0xFFFFE3A0).withValues(alpha: .5 * shine));
  }

  @override
  bool shouldRepaint(_StarLightPainter old) => old.turn != turn;
}
