import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/ramadan_night.dart' show QuietLoop;

const _words = [
  'سُبْحَانَ اللهِ',
  'وَالْحَمْدُ لِلهِ',
  'وَلَا إِلَهَ إِلَّا اللهُ',
  'وَاللهُ أَكْبَرُ',
  'وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللهِ',
];

/// The good deeds that remain, which pass slowly between two fine lines.
class DhikrRibbon extends StatelessWidget {
  const DhikrRibbon({super.key, required this.height});
  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scaler = MediaQuery.textScalerOf(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final line = Container(
      height: 1.2,
      decoration: const BoxDecoration(gradient: LinearGradient(
          colors: [Color(0x00B98A2E), Color(0xB3B98A2E), Color(0x00B98A2E)])),
    );
    return Semantics(
      label: _words.join('، '),
      child: SizedBox(
        height: scaler.scale(height),
        child: Column(children: [
          line,
          Expanded(child: SizedBox(
            width: double.infinity,
            child: RepaintBoundary(child: QuietLoop(
              period: const Duration(seconds: 26),
              builder: (context, turn) => CustomPaint(
                key: const ValueKey('dhikr-ribbon'),
                painter: _RibbonPainter(turn, still: still, size: scaler.scale(25),
                    ink: dark ? Colors.white : AppColors.forestGreen),
              ),
            )),
          )),
          line,
        ]),
      ),
    );
  }
}

/// The words pass from the left to the right, so that they come in the order
/// they are read in. A round ends where it began.
class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.turn, {required this.still, required this.size, required this.ink})
      : super(repaint: turn);
  final Animation<double> turn;
  final bool still;
  final double size;
  final Color ink;

  static const _space = 46.0;

  late final _drawn = [
    for (final word in _words)
      TextPainter(
        textDirection: TextDirection.rtl,
        text: TextSpan(text: word, style: TextStyle(fontFamily: 'Amiri', fontSize: size,
            height: 1.6, fontWeight: FontWeight.w700, color: ink)),
      )..layout(),
  ];
  late final _round = _drawn.fold(0.0, (sum, word) => sum + word.width + _space);

  void _word(Canvas canvas, Size box, TextPainter word, double x) =>
      word.paint(canvas, Offset(x, (box.height - word.height) / 2));

  void _star(Canvas canvas, Size box, double x) {
    for (final turned in [0.0, .7854]) {
      canvas
        ..save()
        ..translate(x, box.height / 2 + 1)
        ..rotate(turned)
        ..drawRect(Rect.fromCenter(center: Offset.zero, width: 7, height: 7),
            Paint()..color = AppColors.goldAccent)
        ..restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.clipRect(all);
    if (still) {
      // As many whole phrases as there is room for, in the middle.
      final shown = <TextPainter>[];
      var wide = -_space;
      for (final word in _drawn) {
        if (shown.isNotEmpty && wide + _space + word.width > size.width) break;
        shown.add(word);
        wide += _space + word.width;
      }
      var x = (size.width + wide) / 2;
      for (final word in shown) {
        x -= word.width;
        _word(canvas, size, word, x);
        if (word != shown.last) _star(canvas, size, x - _space / 2);
        x -= _space;
      }
      return;
    }
    canvas.saveLayer(all, Paint());
    for (var x = size.width + turn.value * _round; x > 0;) {
      for (final word in _drawn) {
        x -= word.width;
        if (x < size.width && x + word.width > 0) _word(canvas, size, word, x);
        _star(canvas, size, x - _space / 2);
        x -= _space;
      }
    }
    // They come and go softly.
    canvas
      ..drawRect(all, Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const LinearGradient(
          colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
          stops: [0, .1, .9, 1],
        ).createShader(all))
      ..restore();
  }

  @override
  bool shouldRepaint(_RibbonPainter old) =>
      old.turn != turn || old.still != still || old.size != size || old.ink != ink;
}
