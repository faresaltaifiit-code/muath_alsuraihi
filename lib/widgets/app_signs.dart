import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';

/// The signs of the services, drawn for the app: one line, a soft fill and an
/// accent in the other colour of the app.
enum AppSign {
  dawn, dusk, sleep, wake, mosque, heart, quran, hands, ruqyahQuran, ruqyahSunnah,
  recite, daily, khatma, marker, adhan, bell, colours, video,
  note, share, rate, chat, privacy, clock, listen,
}

/// Draws a sign in [color], the colour of its tile.
class AppSignView extends StatelessWidget {
  const AppSignView(this.sign, {super.key, required this.color, required this.size, this.plain = false});
  final AppSign sign;
  final Color color;
  final double size;

  /// The whole of it in [color], as an ordinary icon is.
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (line, accent) = plain || color == AppColors.favoriteRed
        ? (color, color)
        : color == AppColors.goldAccent
            ? dark
                ? (AppColors.softGold, const Color(0xFF6CC4AC))
                : (const Color(0xFF96701D), AppColors.emerald)
            : dark
                ? (const Color(0xFF9ADBC8), const Color(0xFFE3BE67))
                : (AppColors.forestGreen, AppColors.goldAccent);
    return CustomPaint(
        size: Size.square(size), painter: _SignPainter(sign, line, accent));
  }
}

/// On a square of 24.
class _SignPainter extends CustomPainter {
  const _SignPainter(this.sign, this.color, this.accent);
  final AppSign sign;
  final Color color, accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
  final l = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.55..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round, f = Paint()..color = color.withValues(alpha: .24), g = Paint()..color = accent, gl = Paint()..color = accent..style = PaintingStyle.stroke..strokeWidth = 1.5..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
  void both(Path p) => canvas..drawPath(p, f)..drawPath(p, l);
  void star(double x, double y, double r) { final p = Path(); for (var a = 0; a < 16; a++) { final o = Offset(x, y) + Offset.fromDirection(a * math.pi / 8 - math.pi / 2, a.isEven ? r : r * .7); a == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy); } canvas.drawPath(p..close(), g); }
  Path moon(double x, double y, double r) => Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r)), Path()..addOval(Rect.fromCircle(center: Offset(x + r * .52, y - r * .34), radius: r * .84)));
  Path book(double x, double y, double w, double h) => Path()..moveTo(x, y)..cubicTo(x - w * .3, y - h * .22, x - w * .75, y - h * .2, x - w, y - h * .08)..lineTo(x - w, y + h * .82)..cubicTo(x - w * .7, y + h * .7, x - w * .3, y + h * .72, x, y + h)..cubicTo(x + w * .3, y + h * .72, x + w * .7, y + h * .7, x + w, y + h * .82)..lineTo(x + w, y - h * .08)..cubicTo(x + w * .75, y - h * .2, x + w * .3, y - h * .22, x, y)..close();
  Path shield() => Path()..moveTo(12, 2.6)..cubicTo(14.4, 4.5, 17, 5.2, 20, 5.3)..lineTo(20, 11.2)..cubicTo(20, 16.2, 16.6, 19.7, 12, 21.6)..cubicTo(7.4, 19.7, 4, 16.2, 4, 11.2)..lineTo(4, 5.3)..cubicTo(7, 5.2, 9.6, 4.5, 12, 2.6)..close();
  switch (sign) {
   case AppSign.dawn: both(Path()..addArc(Rect.fromCircle(center: const Offset(12, 16.6), radius: 5), math.pi, math.pi)..close()); canvas.drawLine(const Offset(3, 16.6), const Offset(21, 16.6), l); canvas.drawLine(const Offset(7, 20), const Offset(17, 20), gl);
     for (final a in [-90.0, -48.0, -132.0]) { final d = Offset.fromDirection(a * math.pi / 180), o = const Offset(12, 16); canvas.drawLine(o + d * 8, o + d * 10.6, gl); } 
     canvas.drawLine(const Offset(4.4, 12.6), const Offset(5.6, 13.2), gl); canvas.drawLine(const Offset(19.6, 12.6), const Offset(18.4, 13.2), gl);
   case AppSign.dusk: both(moon(10.6, 12.8, 8)); star(18.2, 6.6, 2.7);
   case AppSign.sleep: canvas.drawPath(Path()..moveTo(3, 9.5)..lineTo(3, 20)..moveTo(21, 20)..lineTo(21, 16.8)..moveTo(3, 17.6)..lineTo(21, 17.6), l); both(Path()..moveTo(9.6, 17.6)..lineTo(9.6, 13.2)..lineTo(17.6, 13.2)..quadraticBezierTo(21, 13.2, 21, 16.4)..lineTo(21, 17.6)..close()); both(Path()..addOval(Rect.fromCircle(center: const Offset(6.3, 14.4), radius: 1.9))); canvas.drawPath(moon(15.4, 6.2, 3.7), g);
   case AppSign.wake: both(Path()..addOval(Rect.fromCircle(center: const Offset(12, 13.2), radius: 7.3))); canvas.drawPath(Path()..moveTo(3.2, 7.4)..lineTo(6.6, 4.4)..moveTo(20.8, 7.4)..lineTo(17.4, 4.4), l); canvas.drawPath(Path()..moveTo(7, 19)..lineTo(5.6, 20.9)..moveTo(17, 19)..lineTo(18.4, 20.9), l); canvas.drawPath(Path()..moveTo(12, 9)..lineTo(12, 13.4)..lineTo(15, 15.1), gl);
   case AppSign.mosque: both(Path()..moveTo(6.6, 20.4)..lineTo(6.6, 14.2)..cubicTo(6.4, 10.6, 10.4, 10, 12, 7)..cubicTo(13.6, 10, 17.6, 10.6, 17.4, 14.2)..lineTo(17.4, 20.4)..close()); canvas.drawPath(Path()..moveTo(3.2, 20.4)..lineTo(3.2, 9.6)..lineTo(3.2, 8.4)..moveTo(20.8, 20.4)..lineTo(20.8, 8.4)..moveTo(2.6, 20.4)..lineTo(21.4, 20.4), l); canvas.drawPath(Path()..moveTo(10, 20.4)..lineTo(10, 17.6)..quadraticBezierTo(10, 16, 12, 14.9)..quadraticBezierTo(14, 16, 14, 17.6)..lineTo(14, 20.4), gl); canvas.drawPath(moon(12, 3.9, 1.9), g); for (final x in [3.2, 20.8]) { canvas.drawCircle(Offset(x, 6.4), 1.1, g); }
   case AppSign.heart: both(Path()..moveTo(12, 20.4)..cubicTo(5, 15.6, 3, 12.4, 3, 9.2)..cubicTo(3, 6, 5.4, 4.2, 7.7, 4.2)..cubicTo(9.6, 4.2, 11.2, 5.2, 12, 6.8)..cubicTo(12.8, 5.2, 14.4, 4.2, 16.3, 4.2)..cubicTo(18.6, 4.2, 21, 6, 21, 9.2)..cubicTo(21, 12.4, 19, 15.6, 12, 20.4)..close()); canvas.drawArc(const Rect.fromLTWH(5.6, 6.8, 5, 5), math.pi, math.pi / 2, false, gl);
   case AppSign.quran: both(book(12, 10.4, 9.2, 10)); canvas.drawLine(const Offset(12, 10.4), const Offset(12, 20.4), l); star(12, 4.8, 2.9);
   case AppSign.hands: for (final s in [1.0, -1.0]) { double x(double v) => 12 + s * v; both(Path()..moveTo(x(1.3), 20.6)..lineTo(x(1.3), 15.4)..cubicTo(x(1.5), 13, x(3.4), 11.6, x(4.6), 9.4)..lineTo(x(6.4), 5.9)..cubicTo(x(7.1), 4.6, x(9), 5.4, x(8.6), 6.9)..lineTo(x(7.7), 11.8)..cubicTo(x(7.3), 14.4, x(6.2), 15.8, x(5.2), 17.2)..lineTo(x(5.2), 20.6)..close()); } star(12, 5.6, 2.6);
   case AppSign.ruqyahQuran: both(shield()); canvas.drawPath(book(12, 9.6, 4.4, 5.2), gl); canvas.drawLine(const Offset(12, 9.6), const Offset(12, 14.8), gl);
   case AppSign.ruqyahSunnah: both(shield()); canvas.drawPath(Path()..moveTo(8.7, 14.6)..cubicTo(8, 9.6, 11.4, 7.9, 15.6, 8.1)..cubicTo(15.9, 12.4, 13.8, 15.4, 8.7, 14.6)..moveTo(8.2, 15.4)..lineTo(12.6, 11.2), gl);
   case AppSign.recite: canvas.drawPath(book(12, 16.6, 9.4, 5.2), f); canvas.drawPath(book(12, 16.6, 9.4, 5.2), l); both(Path()..addRRect(RRect.fromLTRBR(9.4, 1.8, 14.6, 10.4, const Radius.circular(2.6)))); canvas.drawPath(Path()..moveTo(6.7, 8.2)..cubicTo(6.9, 15, 17.1, 15, 17.3, 8.2)..moveTo(12, 13.3)..lineTo(12, 15.2), gl);
   case AppSign.daily: both(Path()..addArc(Rect.fromCircle(center: const Offset(9.4, 17), radius: 4.9), math.pi, math.pi)..close()); canvas.drawLine(const Offset(2, 17), const Offset(22, 17), l); canvas.drawLine(const Offset(6, 20.4), const Offset(18, 20.4), l); for (final a in [-90.0, -135.0, -45.0]) { final d = Offset.fromDirection(a * math.pi / 180), o = const Offset(9.4, 17); canvas.drawLine(o + d * 7.4, o + d * 9.6, l); } canvas.drawPath(moon(17.4, 6.8, 4.3), g);
   case AppSign.khatma: canvas.drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 9.6), -math.pi / 2, math.pi * 2, false, Paint()..color = color.withValues(alpha: .28)..style = PaintingStyle.stroke..strokeWidth = 2); canvas.drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 9.6), -math.pi / 2, math.pi * 1.35, false, Paint()..color = accent..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round); both(book(12, 9.6, 5.4, 6.4)); canvas.drawLine(const Offset(12, 9.6), const Offset(12, 16), l);
   case AppSign.marker: both(Path()..moveTo(6, 3.4)..lineTo(18, 3.4)..lineTo(18, 21)..lineTo(12, 16.4)..lineTo(6, 21)..close()); star(12, 9.4, 3);
   case AppSign.adhan: both(Path()..moveTo(2.6, 21)..lineTo(2.6, 16.4)..cubicTo(2.6, 13, 6, 12.6, 7.4, 9.8)..cubicTo(8.8, 12.6, 12.2, 13, 12.2, 16.4)..lineTo(12.2, 21)..close()); canvas.drawPath(moon(7.4, 6.8, 1.8), g); canvas.drawPath(Path()..moveTo(5.7, 21)..lineTo(5.7, 18.8)..quadraticBezierTo(5.8, 17.2, 7.4, 16.4)..quadraticBezierTo(9, 17.2, 9.1, 18.8)..lineTo(9.1, 21), gl);
     both(Path()..moveTo(14.4, 21)..lineTo(14.4, 9)..lineTo(17.6, 9)..lineTo(17.6, 21)..close()); canvas.drawPath(Path()..moveTo(13.5, 9)..lineTo(18.5, 9)..moveTo(14.5, 9)..quadraticBezierTo(14.8, 6.4, 16, 5.2)..quadraticBezierTo(17.2, 6.4, 17.5, 9), l); canvas.drawCircle(const Offset(16, 3.2), 1, g); canvas.drawArc(Rect.fromCircle(center: const Offset(16, 6.6), radius: 5.6), -math.pi / 4, math.pi / 2, false, gl);
   case AppSign.bell: both(Path()..moveTo(4, 17.6)..cubicTo(6.4, 15.6, 5.4, 12, 6, 9.4)..cubicTo(6.8, 6, 9, 4.6, 12, 4.6)..cubicTo(15, 4.6, 17.2, 6, 18, 9.4)..cubicTo(18.6, 12, 17.6, 15.6, 20, 17.6)..close()); canvas.drawPath(Path()..moveTo(12, 4.4)..lineTo(12, 2.8), l); canvas.drawArc(const Rect.fromLTWH(9.6, 17.4, 4.8, 4), .2, math.pi - .4, false, gl); star(18.6, 5, 2.5);
   case AppSign.colours: both(Path()..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 8.6))); canvas.drawPath(Path()..addArc(Rect.fromCircle(center: const Offset(12, 12), radius: 5.6), -math.pi / 2, math.pi)..close(), g);
   case AppSign.video: both(Path()..addRRect(RRect.fromLTRBR(2.6, 5, 21.4, 19, const Radius.circular(4.4)))); canvas.drawPath(Path()..moveTo(10, 8.8)..lineTo(15.4, 12)..lineTo(10, 15.2)..close(), g);
   case AppSign.note: canvas.drawPath(Path()..moveTo(9.6, 17)..lineTo(9.6, 4.8)..lineTo(18.6, 3)..lineTo(18.6, 15), l); for (final o in const [Offset(6.9, 17.4), Offset(15.9, 15.4)]) { both(Path()..addOval(Rect.fromCircle(center: o, radius: 2.7))); } canvas.drawLine(const Offset(9.6, 8.6), const Offset(18.6, 6.8), gl);
   case AppSign.share: canvas.drawPath(Path()..moveTo(16.6, 6)..lineTo(6.6, 12)..lineTo(16.6, 18), gl); for (final o in const [Offset(17.4, 5.4), Offset(5.8, 12), Offset(17.4, 18.6)]) { both(Path()..addOval(Rect.fromCircle(center: o, radius: 2.9))); }
   case AppSign.rate: both(Path()..addPolygon([for (var a = 0; a < 10; a++) const Offset(12, 12.8) + Offset.fromDirection(a * math.pi / 5 - math.pi / 2, a.isEven ? 9.8 : 4.6)], true)); star(12, 12.8, 2.5);
   case AppSign.chat: both(Path()..moveTo(6.6, 4)..lineTo(17.4, 4)..quadraticBezierTo(21, 4, 21, 7.6)..lineTo(21, 13)..quadraticBezierTo(21, 16.6, 17.4, 16.6)..lineTo(11.4, 16.6)..lineTo(7, 20.6)..lineTo(7, 16.6)..quadraticBezierTo(3, 16.6, 3, 13)..lineTo(3, 7.6)..quadraticBezierTo(3, 4, 6.6, 4)..close()); canvas.drawLine(const Offset(7.6, 8.6), const Offset(16.4, 8.6), gl); canvas.drawLine(const Offset(10.4, 12), const Offset(16.4, 12), gl);
   case AppSign.privacy: both(shield()); canvas.drawPath(Path()..moveTo(8.3, 12.2)..lineTo(11, 14.9)..lineTo(15.8, 9.6), gl);
   case AppSign.clock: both(Path()..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 8.8))); canvas.drawPath(Path()..moveTo(12, 7)..lineTo(12, 12.3)..lineTo(15.6, 14.4), gl);
   case AppSign.listen: canvas.drawPath(Path()..moveTo(4, 14.6)..lineTo(4, 12)..cubicTo(4, 1.6, 20, 1.6, 20, 12)..lineTo(20, 14.6), l); for (final x in [3.2, 16.2]) { both(Path()..addRRect(RRect.fromLTRBR(x, 13, x + 4.6, 20.6, const Radius.circular(2)))); } star(12, 13.6, 2.6);
  }
  }

  @override
  bool shouldRepaint(_SignPainter old) =>
      old.sign != sign || old.color != color || old.accent != accent;
}
