import 'package:flutter/material.dart';
import 'package:mushaf/mushaf.dart';

import '../data/qcf4_engine.dart';

/// A page renderer using QCF4 glyphs and line data from the engine adapter.
/// The header is deliberately drawn with the application's own typography.
class Qcf4Page extends StatefulWidget {
  const Qcf4Page({
    super.key,
    required this.engine,
    required this.page,
  });

  final Qcf4PreviewEngine engine;
  final int page;

  @override
  State<Qcf4Page> createState() => _Qcf4PageState();
}

class _Qcf4PageState extends State<Qcf4Page> {
  late Future<void> _ready;

  @override
  void initState() {
    super.initState();
    _ready = widget.engine.prepareWindow(widget.page);
  }

  @override
  void didUpdateWidget(covariant Qcf4Page oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page || oldWidget.engine != widget.engine) {
      _ready = widget.engine.prepareWindow(widget.page);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _ready,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('تعذّر تجهيز صفحة المصحف'));
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final dark = Theme.of(context).brightness == Brightness.dark;
          final colors = Theme.of(context).colorScheme;
          final page = widget.page;
          final fontSize = hafsQcf4FontSize(page);
          final family = widget.engine.fontFamily(page, dark: dark);
          final width = measureHafsQcf4PageWidth(page, 1);
          final blocks = widget.engine.pageBlocks(page);
          return FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: width,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final block in blocks)
                    switch (block) {
                      Qcf4Header(:final surah) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            surah == 1 ? 'سورة الفاتحة' : 'سورة البقرة',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      Qcf4Basmala() => HafsQcfBasmalah(colors: colors),
                      Qcf4Line(:final centered, :final words) => SizedBox(
                          width: width,
                          child: Row(
                            textDirection: TextDirection.rtl,
                            mainAxisAlignment: centered
                                ? MainAxisAlignment.center
                                : MainAxisAlignment.start,
                            children: [
                              for (var i = 0; i < words.length; i++) ...[
                                if (i > 0 && !centered)
                                  const Expanded(child: SizedBox.shrink()),
                                Text(
                                  words[i].glyphs,
                                  textDirection: TextDirection.rtl,
                                  style: hafsQcf4GlyphStyle(
                                    family: family,
                                    fontSize: fontSize,
                                    color: colors.onSurface,
                                  ),
                                ),
                                if (words[i].endsVerse && !centered)
                                  const Expanded(child: SizedBox.shrink()),
                                if (words[i].endsVerse)
                                  Text(
                                    '${_arabicDigits(words[i].verse)}\u202F\u202F',
                                    textDirection: TextDirection.rtl,
                                    style: hafsQcf4AyahNumberStyle(
                                      fontSize: fontSize,
                                      dark: dark,
                                      color: colors.onSurface,
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                    },
                ],
              ),
            ),
          );
        },
      );

  static String _arabicDigits(int number) => number
      .toString()
      .split('')
      .map((digit) => String.fromCharCode(0x0660 + int.parse(digit)))
      .join();
}
