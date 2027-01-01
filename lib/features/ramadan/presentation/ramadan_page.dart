import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/ramadan_night.dart';
import '../../prayer_times/presentation/prayer_sky.dart' show SkyCurve;

const _cream = Color(0xFFFFF0C9);

/// The gold of small words on the paper of the app.
Color ramadanBrown(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? AppColors.softGold : const Color(0xFF8A6414);

/// A page behind one of the lanterns of «مِشكاة رمضان»: the night at its head,
/// with the lantern that was touched, over the paper of the app.
class RamadanPage extends StatelessWidget {
  const RamadanPage({super.key, required this.title, required this.icon, required this.head,
      required this.children, this.foot, this.sky = 84, this.part});
  final String title;

  /// In the lantern.
  final IconData icon;

  /// Beside the lantern, under the title.
  final Widget head;
  final List<Widget> children;

  /// At the foot of the page, where there is room for it.
  final Widget? foot;

  /// The height left to [head].
  final double sky;

  /// Which part is shown, where the page has several: each begins at its top.
  final Object? part;

  static const _bar = 46.0;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: top + _bar + sky + SkyCurve.deep,
            child: Material(
              shape: const SkyCurve(),
              clipBehavior: Clip.antiAlias,
              // The head has its own room, whatever the size of the text.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.1,
                child: Stack(children: [
                  Positioned.fill(child: RepaintBoundary(
                      child: CustomPaint(painter: _NightPainter(top)))),
                  Positioned.fill(child: RepaintBoundary(child: QuietLoop(
                    period: const Duration(seconds: 5),
                    builder: (_, turn) => CustomPaint(painter: _LanternPainter(icon, turn, top: top, sky: sky)),
                  ))),
                  PositionedDirectional(
                    top: top, start: 4, end: 6, height: _bar,
                    child: Row(children: [
                      const BackButton(color: Colors.white),
                      Expanded(child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(title, style: const TextStyle(fontFamily: AppFonts.title, height: 1.4,
                            fontSize: AppText.page, fontWeight: FontWeight.w700, color: Colors.white)),
                      )),
                    ]),
                  ),
                  PositionedDirectional(
                    top: top + _bar + 11, start: 20, height: sky - 6,
                    width: MediaQuery.sizeOf(context).width * .58,
                    child: Align(alignment: AlignmentDirectional.centerStart, child: head),
                  ),
                ]),
              ),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: CustomScrollView(
                key: ValueKey(part),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                    sliver: SliverList.list(children: children),
                  ),
                  if (foot case final foot?)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [foot],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The name of what the page shows, and a line under it.
class RamadanPageHead extends StatelessWidget {
  const RamadanPageHead(this.title, this.line, {super.key});
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          RamadanHeadTitle(title),
          Text(line, style: const TextStyle(fontSize: AppText.body, height: 1.45, color: _cream)),
        ]),
      );
}

class RamadanHeadTitle extends StatelessWidget {
  const RamadanHeadTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Text(title, style: const TextStyle(
      fontFamily: AppFonts.title, fontSize: 25, height: 1.4, fontWeight: FontWeight.w700, color: Colors.white));
}

/// The night with its stars, and two strings of small lights.
class _NightPainter extends CustomPainter {
  const _NightPainter(this.top);
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawRect(all, Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Color(0xFF08150F), Color(0xFF0E2C21), AppColors.forestGreen],
      ).createShader(all));
    final random = math.Random(8);
    for (var i = 0; i < 46; i++) {
      canvas.drawCircle(
          Offset(random.nextDouble() * size.width, random.nextDouble() * size.height * .8),
          .5 + random.nextDouble() * .9,
          Paint()..color = _cream.withValues(alpha: .15 + random.nextDouble() * .4));
    }
    for (final radius in const [90.0, 60.0, 32.5]) {
      canvas.drawPath(Path()..addPolygon([
        for (var k = 0; k < 16; k++)
          Offset(size.width, size.height * .72) + Offset.fromDirection(
              k * math.pi / 8 - math.pi / 2, radius * (k.isEven ? 1 : .72)),
      ], true), Paint()
        ..style = PaintingStyle.stroke
        ..color = _cream.withValues(alpha: .09));
    }
    _string(canvas, Offset(-6, top + 45), Offset(size.width * .52, top + 41));
    _string(canvas, Offset(size.width * .48, top + 41), Offset(size.width + 6, top + 45));
  }

  static void _string(Canvas canvas, Offset from, Offset to) {
    const deep = 17.0;
    canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy)
          ..quadraticBezierTo((from.dx + to.dx) / 2, (from.dy + to.dy) / 2 + deep * 2, to.dx, to.dy),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..color = const Color(0x66D9B765));
    for (var i = 1; i < 14; i++) {
      final t = i / 14, at = Offset.lerp(from, to, t)! + Offset(0, 4 * t * (1 - t) * deep + 2.4);
      canvas
        ..drawCircle(at, 8, Paint()
          ..shader = const RadialGradient(colors: [Color(0x57FFCF73), Color(0x00FFCF73)])
              .createShader(Rect.fromCircle(center: at, radius: 8)))
        ..drawCircle(at, 1.7, Paint()..color = const Color(0xFFFFE9B0));
    }
  }

  @override
  bool shouldRepaint(_NightPainter old) => old.top != top;
}

/// The lantern on its cord, with a slight sway.
class _LanternPainter extends CustomPainter {
  _LanternPainter(this.icon, this.turn, {required this.top, required this.sky}) : super(repaint: turn);
  final IconData icon;
  final Animation<double> turn;
  final double top, sky;

  late final _sign = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(
        fontFamily: icon.fontFamily, package: icon.fontPackage,
        fontSize: 25, color: AppColors.forestGreen)),
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final angle = turn.value * 2 * math.pi;
    final x = size.width * .2, large = sky - 19, down = top + 57;
    canvas
      ..translate(x, 0)
      ..rotate(math.sin(angle) * .025)
      ..drawLine(Offset.zero, Offset(0, down + 5), Paint()
        ..color = AppColors.softGold.withValues(alpha: .75)
        ..strokeWidth = 1.2)
      ..translate(-large / 2, down)
      ..scale(large / 100);
    paintLantern(canvas, .55 + .07 * math.sin(angle + 1));
    _sign.paint(canvas, Offset(50 - _sign.width / 2, 62.5 - _sign.height / 2));
  }

  @override
  bool shouldRepaint(_LanternPainter old) =>
      old.icon != icon || old.turn != turn || old.top != top || old.sky != sky;
}
