import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/umm_al_qura.dart';
import '../../../widgets/ramadan_night.dart' show QuietLoop;
import '../../calendar/presentation/calendar_leaf.dart';
import 'living_brand.dart';

/// The mark and the name on the sky of Home, and the leaf of the calendar that
/// hangs from a gold hook at the other side.
class HomeHead extends StatelessWidget {
  const HomeHead({super.key, required this.today, required this.date});
  final HijriDate? today;
  final DateTime date;

  /// How far the hook stands above the mark, and the leaf under the hook.
  static const _above = 4.0, _cord = 21.0;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
      // As tall as the leaf, or the foot of the leaf would not feel a touch.
      constraints: const BoxConstraints(minHeight: _cord - _above + CalendarLeaf.height),
      child: Stack(clipBehavior: Clip.none, children: [
        // A tap on it goes to the sky behind it.
        const Padding(
          padding: EdgeInsetsDirectional.only(end: 66),
          child: IgnorePointer(child: LivingBrand()),
        ),
        PositionedDirectional(
          end: 1,
          top: -_above,
          child: RepaintBoundary(
            child: QuietLoop(
              period: const Duration(seconds: 6),
              builder: (context, turn) => AnimatedBuilder(
                animation: turn,
                builder: (context, child) => Transform.rotate(
                  angle: .055 * math.sin(turn.value * 2 * math.pi),
                  alignment: Alignment.topCenter,
                  child: child,
                ),
                child: CustomPaint(
                  painter: const _HookPainter(_cord),
                  child: Padding(
                    padding: const EdgeInsets.only(top: _cord, left: 1, right: 1),
                    child: CalendarLeaf(today: today, date: date),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]));
}

/// A round boss, the hook under it, and the cord of the leaf over the hook.
class _HookPainter extends CustomPainter {
  const _HookPainter(this.cord);
  final double cord;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final gold = Paint()..color = AppColors.softGold;
    Paint line(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = AppColors.softGold;
    canvas
      ..drawCircle(Offset(x, 2), 5, gold)
      ..drawCircle(Offset(x, 2), 2, Paint()..color = const Color(0x55000000))
      ..drawPath(
          Path()
            ..moveTo(x, 6)
            ..lineTo(x, 9)
            ..arcToPoint(Offset(x - 5, 13), radius: const Radius.circular(5), largeArc: true),
          line(2))
      ..drawPath(
          Path()
            ..moveTo(x - 15, cord + 1)
            ..lineTo(x, 14)
            ..lineTo(x + 15, cord + 1),
          line(1.5));
    for (final end in [x - 15, x + 15]) {
      canvas.drawCircle(Offset(end, cord), 2.4, gold);
    }
  }

  @override
  bool shouldRepaint(_HookPainter old) => old.cord != cord;
}
