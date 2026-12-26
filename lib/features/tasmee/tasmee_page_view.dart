import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../mushaf/data/mushaf_furniture.dart';
import '../mushaf/data/mushaf_marker_geometry.dart';
import '../mushaf/data/mushaf_safe_fit_bounds.dart';
import 'tasmee_pages.dart';

/// How a word's place looks: whether the word itself shows, the colours behind
/// it and of it, and that of the dots under a place to review.
typedef TasmeeLook = ({bool visible, Color? tone, Color? ink, Color? mark});

/// A page of the King Fahd print whose words appear as they are recited. Its
/// frame, ayah numbers and surah heads are always there. It stands where the
/// Mushaf shows the same page, so that going from one to the other moves
/// nothing.
class TasmeePageView extends StatefulWidget {
  const TasmeePageView({
    super.key,
    required this.number,
    required this.look,
    required this.inRange,
    required this.semanticLabel,
    required this.fallback,
    required this.colors,
    this.current,
    this.onWord,
    this.onAyah,
  });

  final int number;
  final MushafPageColors colors;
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
    final looks = {for (final word in page.words) word: widget.look(word)};
    _noteFresh({
      for (final MapEntry(:key, :value) in looks.entries)
        if (value.visible) key,
    });
    final colors = widget.colors;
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
                  painter: _PrintPainter(layout, colors, {
                    for (final (surah, ayah, _) in page.markers)
                      if (!widget.inRange(surah, ayah)) (surah, ayah),
                  }),
                ),
              ),
              // Colours lie behind the letters, as in the Mushaf.
              CustomPaint(size: size, painter: _TonePainter(layout, looks)),
              RepaintBoundary(
                child: CustomPaint(
                  size: size,
                  painter: _WordPainter(layout, looks, _fresh, colors.ink),
                ),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  size: size,
                  painter: _WordPainter(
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
                    final word = layout.wordAt(tap.localPosition);
                    if (word != null) onWord?.call(word);
                    if (layout.ayahAt(tap.localPosition)
                        case (final surah, final ayah)?) {
                      onAyah?.call(surah, ayah);
                    }
                  },
                  child: words,
                );
          if (size.height <= box.maxHeight + .5) return child;
          final reached = switch (widget.current) {
            (final surah, final ayah, final word) => page.wordOf(
              surah,
              ayah,
              word,
            ),
            null => null,
          };
          return FollowScroll(
            position: reached == null
                ? null
                : layout.rectOf(reached).center.dy / layout.height,
            child: child,
          );
        },
      ),
    );
  }
}

/// Where the parts of a page go: just where the Mushaf shows them.
class TasmeePageLayout {
  TasmeePageLayout._(this.page, this.size, this.place);

  /// A page is seen whole. Only on a screen lying on its side is it as wide as
  /// the screen, and scrolls.
  factory TasmeePageLayout.of(TasmeePage page, Size view) {
    final fit = mushafSafeFitBounds[page.number]!;
    final size = view.width > view.height
        ? Size(
            view.width,
            math.max(view.height, view.width * fit.height / fit.width),
          )
        : view;
    return TasmeePageLayout._(
      page,
      size,
      page.print.placement(size, readingBounds: fit)!,
    );
  }

  final TasmeePage page;
  final Size size;
  final MushafPlacement place;

  double get height => size.height;

  /// The height from one line to the next.
  late final double gap =
      (27 +
          (place.lines == null ? 0 : place.extra / place.lines!.cuts.length)) *
      place.scale;

  Offset _origin(Rect bounds) =>
      place.origin.translate(0, place.shiftAt(bounds.center));

  Rect _rect(Rect bounds) =>
      _origin(bounds) + bounds.topLeft * place.scale &
      bounds.size * place.scale;

  late final Map<TasmeeWord, Rect> _words = {
    for (final word in page.words) word: _rect(word.bounds),
  };

  Rect rectOf(TasmeeWord word) => _words[word]!;

  /// Where the sign of an ayah stands.
  Rect? markerOf(int surah, int ayah) {
    for (final (s, a, bounds) in page.markers) {
      if (s == surah && a == ayah) return _rect(bounds);
    }
    return null;
  }

  /// The word whose place is at [point], with the gap around it.
  TasmeeWord? wordAt(Offset point) {
    TasmeeWord? found;
    var nearest = gap / 2;
    for (final MapEntry(key: word, value: rect) in _words.entries) {
      if (point.dx < rect.left - 2 || point.dx > rect.right + 2) continue;
      final away = (point.dy - rect.center.dy).abs();
      if (away < nearest) {
        nearest = away;
        found = word;
      }
    }
    return found;
  }

  /// The ayah at [point]: that of the word or the number there, or the first
  /// one below the head of a surah.
  (int, int)? ayahAt(Offset point) {
    if (wordAt(point) case final word?) return (word.surah, word.ayah);
    for (final (surah, ayah, bounds) in page.markers) {
      if (_rect(bounds).inflate(6).contains(point)) return (surah, ayah);
    }
    for (final (index, row) in page.rows.indexed) {
      if (row is! TasmeeSurahRow) continue;
      final lines = page.rows[index + 1] is TasmeeBasmalaRow ? 2 : 1;
      final first = page.wordOf(row.surah, 1, 1);
      if (first == null) continue;
      final above = rectOf(first).center.dy - gap / 2 - point.dy;
      if (above > 0 && above < gap * lines) return (row.surah, 1);
    }
    return null;
  }

  /// Draws a [path] of the page that is moved down by [shift].
  void draw(Canvas canvas, Path path, double shift, Paint paint) => canvas
    ..save()
    ..translate(place.origin.dx, place.origin.dy + shift)
    ..scale(place.scale)
    ..drawPath(path, paint)
    ..restore();

  void drawWord(Canvas canvas, TasmeeWord word, Paint paint) =>
      draw(canvas, word.path, place.shiftAt(word.bounds.center), paint);

  @override
  bool operator ==(Object other) =>
      other is TasmeePageLayout && other.page == page && other.size == size;

  @override
  int get hashCode => Object.hash(page, size);
}

bool _sameLooks(Map<TasmeeWord, TasmeeLook> a, Map<TasmeeWord, TasmeeLook> b) =>
    a.entries.every((entry) => b[entry.key] == entry.value);

/// The page as printed, without its words.
class _PrintPainter extends CustomPainter {
  _PrintPainter(this.layout, this.colors, this.dimmed);
  final TasmeePageLayout layout;
  final MushafPageColors colors;

  /// The ayahs that are not to be recited.
  final Set<(int, int)> dimmed;

  @override
  void paint(Canvas canvas, Size size) {
    final page = layout.page, place = layout.place;
    final shown = mushafSafeFitBounds[page.number]!;
    final lines = place.lines?.cuts.length ?? 0;
    double shift(int line) =>
        lines == 0 ? 0 : place.extra * (line / lines - .5) * place.scale;
    double x(double at) => place.origin.dx + at * place.scale;
    double y(double at, int line) =>
        place.origin.dy + at * place.scale + shift(line);
    final view = Rect.fromLTRB(
      x(shown.left),
      y(shown.top, 0),
      x(shown.right),
      y(shown.bottom, lines),
    );
    final ornament = Paint()..color = colors.frame;
    if (page.furniture.frame case final frame?) {
      final inner = Rect.fromLTRB(
        math.max(view.left, x(frame.left)),
        math.max(view.top, y(frame.top, 0)),
        math.min(view.right, x(frame.right)),
        math.min(view.bottom, y(frame.bottom, lines)),
      );
      canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(view)
          ..addRect(inner),
        ornament,
      );
    } else {
      // The two opening pages are a circle on a coloured panel, which goes on
      // to the edges of the screen.
      canvas
        ..drawRect(Offset.zero & size, ornament)
        ..drawRect(
          view.deflate(2 * place.scale),
          Paint()..color = colors.paper,
        );
    }
    canvas
      ..save()
      ..clipRect(view);
    for (final piece in page.furniture.pieces) {
      final faint = dimmed.contains(page.ayahOf[piece]);
      final color = piece.colour(colors);
      layout.draw(
        canvas,
        piece.path,
        shift(piece.line),
        Paint()..color = faint ? color.withValues(alpha: .4) : color,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PrintPainter old) =>
      old.layout != layout ||
      old.colors != colors ||
      !setEquals(old.dimmed, dimmed);
}

/// The colours behind the words, and the dots under a place to review.
class _TonePainter extends CustomPainter {
  _TonePainter(this.layout, this.looks);
  final TasmeePageLayout layout;
  final Map<TasmeeWord, TasmeeLook> looks;

  @override
  void paint(Canvas canvas, Size size) {
    for (final MapEntry(key: word, value: look) in looks.entries) {
      if (look.tone == null && look.mark == null) continue;
      final rect = layout.rectOf(word);
      if (look.tone case final tone?) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.inflate(2), const Radius.circular(6)),
          Paint()..color = tone,
        );
      }
      if (look.mark case final mark?) {
        final paint = Paint()..color = mark;
        for (var x = rect.left + 1; x <= rect.right - 1; x += 4.4) {
          canvas.drawCircle(Offset(x, rect.bottom + 2.4), 1.25, paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_TonePainter old) =>
      old.layout != layout || !_sameLooks(old.looks, looks);
}

/// The words that show. Those just recited are apart, drawn with [appear], so
/// that only they are drawn anew while they come.
class _WordPainter extends CustomPainter {
  _WordPainter(this.layout, this.looks, this.fresh, this.ink, [this.appear])
    : super(repaint: appear);
  final TasmeePageLayout layout;
  final Map<TasmeeWord, TasmeeLook> looks;
  final Set<TasmeeWord> fresh;
  final Color ink;
  final Animation<double>? appear;

  @override
  void paint(Canvas canvas, Size size) {
    for (final MapEntry(key: word, value: look) in looks.entries) {
      if (!look.visible || fresh.contains(word) != (appear != null)) continue;
      final color = look.ink ?? ink;
      layout.drawWord(
        canvas,
        word,
        Paint()
          ..color = color.withValues(alpha: color.a * (appear?.value ?? 1)),
      );
    }
  }

  @override
  bool shouldRepaint(_WordPainter old) =>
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
