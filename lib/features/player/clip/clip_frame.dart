import 'dart:math' as math;
import 'dart:ui';

import '../../../core/constants/app_colors.dart';

/// The mihrab around the clip, with a weave of eight-pointed stars on the wall
/// about it.
abstract final class ClipFrame {
  static Paint line(double alpha, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..color = AppColors.softGold.withValues(alpha: alpha);

  /// The khatam: one square laid across another.
  static Path star(Offset centre, double radius) {
    final path = Path();
    for (var i = 0; i < 16; i++) {
      final reach = i.isEven ? radius : radius * .765, angle = i * math.pi / 8;
      final at = centre + Offset(math.cos(angle) * reach, math.sin(angle) * reach);
      i == 0 ? path.moveTo(at.dx, at.dy) : path.lineTo(at.dx, at.dy);
    }
    return path..close();
  }

  /// A pointed arch that stands on the foot of [box] and leaves its sides
  /// [spring] below its point.
  static Path arch(Rect box, double spring) {
    final middle = box.center.dx, high = box.top + spring * .26, low = box.top + spring * .42;
    return Path()
      ..moveTo(box.left, box.bottom)
      ..lineTo(box.left, box.top + spring)
      ..cubicTo(box.left, low, middle - box.width * .2, high, middle, box.top)
      ..cubicTo(middle + box.width * .2, high, box.right, low, box.right, box.top + spring)
      ..lineTo(box.right, box.bottom)
      ..close();
  }

  static Path outer(Size size) => arch(Rect.fromLTRB(20, 26, size.width - 20, size.height - 26), 190);
  static Path inner(Size size) => arch(Rect.fromLTRB(27, 37, size.width - 27, size.height - 33), 186);

  static void paint(Canvas canvas, Size size) {
    const step = 65.0;
    final all = Offset.zero & size, edge = outer(size), thread = line(.42, .9);
    canvas.save();
    canvas.clipPath(Path.combine(PathOperation.difference, Path()..addRect(all), edge));
    for (var y = 0.0; y <= size.height + step; y += step) {
      for (var x = size.width / 2 % step - step; x <= size.width + step; x += step) {
        canvas.drawPath(star(Offset(x, y), step / 2), thread);
        canvas.drawPath(star(Offset(x, y), step * .27), thread);
      }
    }
    canvas.restore();
    canvas.drawPath(edge, line(.95, 1.8));
    canvas.drawPath(inner(size), line(.5, .8));
  }
}
