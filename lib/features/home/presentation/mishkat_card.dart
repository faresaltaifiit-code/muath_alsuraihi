import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_layout.dart';

/// The Ramadan section, half a row wide: a night with a lantern hung from the
/// top of the card. Nothing is behind it yet, and a tap says when it comes.
class MishkatCard extends StatelessWidget {
  const MishkatCard({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 350;
    Widget line(String words, TextStyle? style) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(words, softWrap: false, style: style),
        );
    return Card(
      key: const ValueKey('mishkat-card'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _NightPainter(narrow ? 42 : 50),
        child: InkWell(
          onTap: () => showAppMessage(context, 'مِشكاة رمضان تُطلق قبل رمضان بحول الله'),
          child: Container(
            constraints: const BoxConstraints(minHeight: 66, minWidth: double.infinity),
            alignment: AlignmentDirectional.centerStart,
            padding: EdgeInsetsDirectional.only(
                start: narrow ? 50 : 62, end: 8, top: 5, bottom: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line('مِشكاة رمضان', theme.textTheme.titleMedium?.copyWith(
                    fontSize: AppText.card, color: const Color(0xFFFFF0C9))),
                line('قريبًا بحول الله', theme.textTheme.bodyMedium?.copyWith(
                    fontSize: AppText.small, height: 1.35, color: AppColors.softGold)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NightPainter extends CustomPainter {
  const _NightPainter(this.lantern);

  /// The width of the lantern.
  final double lantern;

  static const _stars = [(.30, .16, 1.1), (.52, .84, 1.0), (.08, .72, 1.2), (.60, .12, .9)];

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
    // In the middle of the height that its cord leaves.
    final x = size.width - lantern * .64, top = (size.height - lantern) * .62;
    canvas.drawLine(Offset(x, 0), Offset(x, top + lantern * .04), Paint()
      ..color = AppColors.softGold.withValues(alpha: .7)
      ..strokeWidth = 1);
    canvas.save();
    canvas.translate(x - lantern / 2, top);
    canvas.scale(lantern / 100);
    _paintLantern(canvas);
    canvas.restore();
  }

  /// In a box 100 wide and 100 high.
  static void _paintLantern(Canvas canvas) {
    final glow = Rect.fromCircle(center: const Offset(50, 60), radius: 74);
    canvas.drawCircle(glow.center, 74, Paint()
      ..shader = const RadialGradient(colors: [Color(0x8CFFE08A), Color(0x00FFE08A)])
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
  bool shouldRepaint(_NightPainter old) => old.lantern != lantern;
}
