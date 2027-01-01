import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import 'ramadan_page.dart';

/// The star of eight points that marks days, steps and rounds.
Path eightStar(Offset center, double radius, {double inner = .8}) => Path()
  ..addPolygon([
    for (var k = 0; k < 16; k++)
      center + Offset.fromDirection(k * math.pi / 8 - math.pi / 2, radius * (k.isEven ? 1 : inner)),
  ], true);

/// A word or a number in the middle of [at].
void paintMark(Canvas canvas, Offset at, String word, double size, Color color) {
  final text = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(text: word, style: TextStyle(fontFamily: AppFonts.text, height: 1,
        fontSize: size, fontWeight: FontWeight.w700, color: color)),
  )..layout();
  text.paint(canvas, at - Offset(text.width / 2, text.height / 2 - 1));
  text.dispose();
}

/// The colour of what has not come yet.
Color quietStar(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? Colors.white.withValues(alpha: .12) : const Color(0xFFEBE3CF);

class StarMark extends StatelessWidget {
  const StarMark({super.key, this.word = '', required this.color, this.size = 26});
  final String word;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _StarPainter(word, color));
}

class _StarPainter extends CustomPainter {
  const _StarPainter(this.word, this.color);
  final String word;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawPath(eightStar(center, size.width / 2), Paint()..color = color);
    if (word.isNotEmpty) paintMark(canvas, center, word, size.width / 2, Colors.white);
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.word != word || old.color != color;
}

class RamadanCard extends StatelessWidget {
  const RamadanCard({super.key, required this.child, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );
}

/// A short title in strong letters, and what is said of it.
class RamadanPoint extends StatelessWidget {
  const RamadanPoint({super.key, required this.leading, required this.title, this.line});
  final Widget leading;
  final String title;
  final String? line;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        leading,
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: text.bodyLarge?.copyWith(
              fontSize: AppText.row, height: 1.4, fontWeight: FontWeight.w700)),
          if (line case final line?)
            Text(line, style: text.bodyLarge?.copyWith(fontSize: 14.5, height: 1.45)),
        ])),
      ]),
    );
  }
}

/// Words to be said, under what they are said for.
class RamadanWords extends StatelessWidget {
  const RamadanWords(this.words, {super.key, required this.title, this.source, this.size = 20});
  final String title;
  final String words;
  final String? source;
  final double size;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return RamadanCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, textAlign: TextAlign.center, style: text.bodyLarge?.copyWith(
            fontWeight: FontWeight.w700, height: 1.4, color: ramadanBrown(context))),
        Text(words, textAlign: TextAlign.center, style: text.titleMedium?.copyWith(fontFamily: AppFonts.sacred, 
            fontSize: size, height: 1.75, fontWeight: FontWeight.w400)),
        if (source case final source?)
          Text(source, textAlign: TextAlign.center, style: text.bodyMedium?.copyWith(fontSize: AppText.body)),
      ]),
    );
  }
}
