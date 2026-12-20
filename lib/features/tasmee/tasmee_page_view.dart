import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import 'tasmee_pages.dart';

/// How a word's place looks: whether the word itself shows, the colours behind
/// it and of it, and that of the dots under a place to review.
typedef TasmeeLook = ({bool visible, Color? tone, Color? ink, Color? mark});

/// A printed Mushaf page whose words appear as they are recited. Its lines,
/// ayah numbers and surah heads are always there.
class TasmeePageView extends StatefulWidget {
  const TasmeePageView({
    super.key,
    required this.number,
    required this.look,
    required this.inRange,
    required this.semanticLabel,
    required this.fallback,
    this.current,
    this.onWord,
    this.onAyah,
  });

  final int number;
  final TasmeeLook Function(TasmeeWord word) look;

  /// Whether an ayah belongs to the recited passage; the others are dimmed.
  final bool Function(int surah, int ayah) inRange;
  final String Function(TasmeePage page) semanticLabel;

  /// Shown in the place of a page that cannot be put together.
  final WidgetBuilder fallback;

  /// The word reached, kept in view where the page is taller than the screen.
  final (int surah, int ayah, int word)? current;

  /// Called with the word touched.
  final ValueChanged<TasmeeWord>? onWord;

  /// Called with the ayah touched, wherever it is on the page.
  final void Function(int surah, int ayah)? onAyah;

  @override
  State<TasmeePageView> createState() => _TasmeePageViewState();
}

class _TasmeePageViewState extends State<TasmeePageView>
    with SingleTickerProviderStateMixin {
  late final _appear = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  TasmeePage? _page;
  bool _failed = false;
  Set<TasmeeWord>? _shown;
  Set<TasmeeWord> _fresh = const {};

  @override
  void initState() {
    super.initState();
    _appear;
    _load();
  }

  @override
  void didUpdateWidget(TasmeePageView old) {
    super.didUpdateWidget(old);
    if (old.number != widget.number) _load();
  }

  void _load() {
    final number = widget.number;
    _page = TasmeePages.instance.ready(number);
    _shown = null;
    _failed = false;
    if (_page != null) return;
    TasmeePages.instance.load(number).then((page) {
      if (!mounted || number != widget.number) return;
      setState(() {
        _page = page;
        _failed = page == null;
      });
    });
  }

  @override
  void dispose() {
    _appear.dispose();
    super.dispose();
  }

  void _noteFresh(Set<TasmeeWord> shown) {
    final before = _shown;
    _shown = shown;
    final fresh = before == null ? null : shown.difference(before);
    if (fresh != null && fresh.isNotEmpty) {
      _fresh = fresh;
      if (MediaQuery.disableAnimationsOf(context)) {
        _appear.value = 1;
      } else {
        _appear.forward(from: 0);
      }
    } else if (fresh == null || !shown.containsAll(_fresh)) {
      _fresh = const {};
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.fallback(context);
    final page = _page;
    if (page == null) return const SizedBox.expand();
    final looks = {
      for (final row in page.rows)
        if (row is TasmeeLineRow)
          for (final word in row.words) word: widget.look(word),
    };
    _noteFresh({
      for (final MapEntry(:key, :value) in looks.entries)
        if (value.visible) key,
    });
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = (
      ink: scheme.onSurface,
      star: dark ? scheme.surface : const Color(0xfffffdf7),
      digits: dark ? AppColors.softGold : AppColors.forestGreen,
    );
    return Semantics(
      label: widget.semanticLabel(page),
      child: LayoutBuilder(
        builder: (context, box) {
          final layout = TasmeePageLayout.of(page, box.biggest);
          final size = Size(box.maxWidth, layout.height);
          final words = Stack(
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  size: size,
                  painter: _PagePainter(
                    page,
                    layout,
                    looks,
                    _fresh,
                    colors,
                    {
                      for (final row in page.rows)
                        if (row is TasmeeLineRow)
                          for (final (surah, ayah, _) in row.markers)
                            if (widget.inRange(surah, ayah)) (surah, ayah),
                    },
                  ),
                ),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  size: size,
                  painter: _FreshPainter(
                    page,
                    layout,
                    looks,
                    _fresh,
                    colors.ink,
                    _appear,
                  ),
                ),
              ),
            ],
          );
          final onWord = widget.onWord, onAyah = widget.onAyah;
          final child = onWord == null && onAyah == null
              ? words
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (tap) {
                    final word = layout.wordAt(page, tap.localPosition);
                    if (word != null) onWord?.call(word);
                    if (layout.ayahAt(page, tap.localPosition)
                        case (final surah, final ayah)?) {
                      onAyah?.call(surah, ayah);
                    }
                  },
                  child: words,
                );
          if (size.height <= box.maxHeight + .5) return child;
          final row = switch (widget.current) {
            (final surah, final ayah, final word) => page.rowOf(
              surah,
              ayah,
              word,
            ),
            null => null,
          };
          return FollowScroll(
            position: row == null ? null : (row + .5) / page.rows.length,
            child: child,
          );
        },
      ),
    );
  }
}

/// Where the rows go: they share the height evenly, as the printed lines do.
class TasmeePageLayout {
  const TasmeePageLayout._(this.scale, this.x, this.top, this.gap, this.height);

  factory TasmeePageLayout.of(TasmeePage page, Size size) {
    final rows = page.rows.length;
    final full = size.width / page.width;
    // The lines need this much of the print's own spacing to stay apart.
    const tightest = 25.5;
    final scale = math.min(
      full,
      math.max(size.height / rows / tightest, full * .75),
    );
    final x = (size.width - page.width * scale) / 2;
    final gap = math.max(tightest * scale, size.height / rows);
    if (page.number > 2) {
      return TasmeePageLayout._(scale, x, 0, gap, gap * rows);
    }
    // The two opening pages hold fewer lines, set together in the middle.
    final close = math.min(gap, 34 * scale);
    final height = math.max(size.height, close * rows);
    return TasmeePageLayout._(
      scale,
      x,
      (height - close * rows) * .38,
      close,
      height,
    );
  }

  final double scale, x, top, gap, height;

  double middle(int row) => top + gap * (row + .5);
  double rule(int row) => middle(row) + gap * .42;
  double at(TasmeePage page, double left) => x + (left - page.left) * scale;

  /// The word whose place is at [point], with the gap around it.
  TasmeeWord? wordAt(TasmeePage page, Offset point) {
    for (final (index, row) in page.rows.indexed) {
      if (row is! TasmeeLineRow) continue;
      if ((point.dy - middle(index)).abs() > gap / 2) continue;
      for (final word in row.words) {
        if (point.dx >= at(page, word.bounds.left) - 2 &&
            point.dx <= at(page, word.bounds.right) + 2) {
          return word;
        }
      }
    }
    return null;
  }

  /// The ayah at [point]: that of the word or the number there, or the first
  /// one below the head of a surah.
  (int, int)? ayahAt(TasmeePage page, Offset point) {
    if (wordAt(page, point) case final word?) return (word.surah, word.ayah);
    for (final (index, row) in page.rows.indexed) {
      if ((point.dy - middle(index)).abs() > gap / 2) continue;
      if (row is! TasmeeLineRow) {
        final word = page.rows
            .skip(index)
            .whereType<TasmeeLineRow>()
            .firstOrNull
            ?.words
            .firstOrNull;
        return word == null ? null : (word.surah, word.ayah);
      }
      for (final (surah, ayah, bounds) in row.markers) {
        if ((point.dx - at(page, bounds.center.dx)).abs() <=
            bounds.width / 2 * scale + 6) {
          return (surah, ayah);
        }
      }
    }
    return null;
  }

  /// Moves the canvas so that the line's words can be drawn as they are.
  void place(Canvas canvas, TasmeePage page, int row, TasmeeLineRow line) =>
      canvas
        ..translate(x - page.left * scale, middle(row) - line.middle * scale)
        ..scale(scale);

  @override
  bool operator ==(Object other) =>
      other is TasmeePageLayout &&
      other.scale == scale &&
      other.x == x &&
      other.top == top &&
      other.gap == gap &&
      other.height == height;

  @override
  int get hashCode => Object.hash(scale, x, top, gap, height);
}

typedef _Colors = ({Color ink, Color star, Color digits});

bool _sameLooks(Map<TasmeeWord, TasmeeLook> a, Map<TasmeeWord, TasmeeLook> b) =>
    a.entries.every((entry) => b[entry.key] == entry.value);

/// Everything but the words that are just appearing.
class _PagePainter extends CustomPainter {
  _PagePainter(
    this.page,
    this.layout,
    this.looks,
    this.fresh,
    this.colors,
    this.inRange,
  );
  final TasmeePage page;
  final TasmeePageLayout layout;
  final Map<TasmeeWord, TasmeeLook> looks;
  final Set<TasmeeWord> fresh;
  final _Colors colors;
  final Set<(int, int)> inRange;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (index, row) in page.rows.indexed) {
      switch (row) {
        case TasmeeSurahRow():
          _surah(canvas, size, index, row.name);
        case TasmeeBasmalaRow():
          final scale = math.min(
            layout.scale,
            layout.gap * .92 / row.bounds.height,
          );
          canvas
            ..save()
            ..translate(size.width / 2, layout.middle(index))
            ..scale(scale)
            ..translate(-row.bounds.center.dx, -row.bounds.center.dy)
            ..drawPath(row.path, Paint()..color = colors.ink)
            ..restore();
        case TasmeeLineRow():
          _line(canvas, index, row);
      }
    }
  }

  void _surah(Canvas canvas, Size size, int index, String name) {
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, layout.middle(index)),
        width: page.width * layout.scale,
        height: layout.gap * .84,
      ),
      Radius.circular(layout.gap * .26),
    );
    canvas
      ..drawRRect(
        box,
        Paint()
          ..shader = const LinearGradient(
            colors: [AppColors.emerald, AppColors.forestGreen],
          ).createShader(box.outerRect),
      )
      ..drawRRect(
        box,
        Paint()
          ..color = AppColors.goldAccent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    _text(
      canvas,
      box.center,
      'سورة $name',
      layout.gap * .48,
      AppColors.softGold,
      height: 1.3,
    );
  }

  void _text(
    Canvas canvas,
    Offset center,
    String text,
    double size,
    Color color, {
    double height = 1,
    FontWeight? weight,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Amiri',
          fontSize: size,
          height: height,
          color: color,
          fontWeight: weight,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    painter
      ..paint(canvas, center - painter.size.center(Offset.zero))
      ..dispose();
  }

  void _line(Canvas canvas, int index, TasmeeLineRow line) {
    final rule = layout.rule(index);
    for (final word in line.words) {
      if (looks[word]!.tone case final tone?) {
        canvas.drawRRect(
          RRect.fromLTRBR(
            layout.at(page, word.bounds.left) - 1.5,
            layout.middle(index) - layout.gap * .42,
            layout.at(page, word.bounds.right) + 1.5,
            rule - 1,
            const Radius.circular(5),
          ),
          Paint()..color = tone,
        );
      }
      if (looks[word]!.mark case final mark?) {
        final to = layout.at(page, word.bounds.right) - 1;
        final paint = Paint()..color = mark;
        for (var x = layout.at(page, word.bounds.left) + 1; x <= to; x += 4.4) {
          canvas.drawCircle(Offset(x, rule - 2.5), 1.25, paint);
        }
      }
    }
    for (final (surah, ayah, bounds) in line.markers) {
      _marker(
        canvas,
        Offset(layout.at(page, bounds.center.dx), layout.middle(index)),
        ayah,
        math.min(layout.gap * .32, bounds.width / 2 * layout.scale + 1),
        inRange.contains((surah, ayah)) ? 1 : .35,
      );
    }
    canvas.save();
    layout.place(canvas, page, index, line);
    for (final word in line.words) {
      final look = looks[word]!;
      if (look.visible && !fresh.contains(word)) {
        canvas.drawPath(word.path, Paint()..color = look.ink ?? colors.ink);
      }
    }
    canvas.restore();
  }

  void _marker(
    Canvas canvas,
    Offset center,
    int ayah,
    double radius,
    double alpha,
  ) {
    final star = Path();
    for (var i = 0; i < 16; i++) {
      final angle = i * math.pi / 8;
      final reach = i.isEven ? radius : radius * .8;
      final x = center.dx + math.sin(angle) * reach;
      final y = center.dy - math.cos(angle) * reach;
      if (i == 0) {
        star.moveTo(x, y);
      } else {
        star.lineTo(x, y);
      }
    }
    star.close();
    canvas
      ..drawPath(star, Paint()..color = colors.star.withValues(alpha: alpha))
      ..drawPath(
        star,
        Paint()
          ..color = AppColors.goldAccent.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    _text(
      canvas,
      center,
      arabicDigits(ayah),
      radius * (ayah > 99 ? .86 : 1.04),
      colors.digits.withValues(alpha: alpha),
      weight: FontWeight.bold,
    );
  }

  @override
  bool shouldRepaint(_PagePainter old) =>
      old.page != page ||
      old.layout != layout ||
      old.colors != colors ||
      old.fresh != fresh ||
      !setEquals(old.inRange, inRange) ||
      !_sameLooks(old.looks, looks);
}

/// The words just recited, apart so that only they are drawn as they appear.
class _FreshPainter extends CustomPainter {
  _FreshPainter(
    this.page,
    this.layout,
    this.looks,
    this.fresh,
    this.ink,
    this.appear,
  ) : super(repaint: appear);
  final TasmeePage page;
  final TasmeePageLayout layout;
  final Map<TasmeeWord, TasmeeLook> looks;
  final Set<TasmeeWord> fresh;
  final Color ink;
  final Animation<double> appear;

  @override
  void paint(Canvas canvas, Size size) {
    if (fresh.isEmpty) return;
    for (final (index, line) in page.rows.indexed) {
      if (line is! TasmeeLineRow || !line.words.any(fresh.contains)) continue;
      canvas.save();
      layout.place(canvas, page, index, line);
      for (final word in line.words) {
        if (!fresh.contains(word)) continue;
        final color = looks[word]!.ink ?? ink;
        canvas.drawPath(
          word.path,
          Paint()..color = color.withValues(alpha: color.a * appear.value),
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_FreshPainter old) =>
      old.page != page ||
      old.layout != layout ||
      old.ink != ink ||
      old.fresh != fresh ||
      !_sameLooks(old.looks, looks);
}

String arabicDigits(int number) => String.fromCharCodes([
  for (final digit in '$number'.codeUnits) digit - 0x30 + 0x660,
]);

/// Keeps the line reached in view as [position] (0–1) advances.
class FollowScroll extends StatefulWidget {
  const FollowScroll({super.key, required this.position, required this.child});
  final double? position;
  final Widget child;
  @override
  State<FollowScroll> createState() => _FollowScrollState();
}

class _FollowScrollState extends State<FollowScroll> {
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(FollowScroll old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position) _follow();
  }

  void _follow() {
    final position = widget.position;
    if (position == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final view = _controller.position;
      if (view.maxScrollExtent <= 0) return;
      final content = view.maxScrollExtent + view.viewportDimension;
      final target = (content * position - view.viewportDimension / 2).clamp(
        0.0,
        view.maxScrollExtent,
      );
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(controller: _controller, child: widget.child);
}
