import 'dart:math' as math;
import 'dart:ui';

import 'package:mushaf_vector_view/line_spread.dart';

import 'mushaf_line_cuts.dart';

/// Moves the lines of a page apart so that the text fills a tall screen.
///
/// Points are in PDF units from the top left of the page. The letters keep
/// their size and place in the line; only the space between lines grows.
class MushafLines {
  MushafLines._(this.cuts, this.frame);

  /// Each cut is a staircase of `x, y` pairs between two lines.
  final List<List<double>> cuts;

  /// The inner edges of the page frame, left then right, for the pages that
  /// show it beside the text. Negative on a side without it.
  final List<double>? frame;

  static final Map<int, MushafLines?> _pages = {};

  /// Null for the two ornamental opening pages.
  static MushafLines? of(int page) =>
      _pages.putIfAbsent(page, () {
        final raw = mushafLineCuts[page];
        if (raw == null) return null;
        return MushafLines._(List.unmodifiable([
          for (final cut in raw.split('|'))
            List<double>.unmodifiable([
              for (final step in cut.split(' '))
                for (final value in step.split(',')) int.parse(value) / 100,
            ]),
        ]), _frameOf(page));
      });

  static List<double>? _frameOf(int page) {
    final sides = mushafFrameSides[page];
    if (sides == null) return null;
    return [
      sides.$1 == null ? -1 : sides.$1! / 100,
      sides.$2 == null ? -1 : sides.$2! / 100,
    ];
  }

  /// The added height in PDF points, for a page fitted at [scale].
  double extra(Size size, double scale, double canvasHeight) => scale > 0
      ? mushafSpread(
          cuts: cuts.length, height: size.height / scale, canvas: canvasHeight)
      : 0;

  static double _height(List<double> cut, double x) {
    var y = cut[1];
    for (var i = 2; i < cut.length && cut[i] <= x; i += 2) {
      y = cut[i + 1];
    }
    return y;
  }

  /// How far the line holding [point] moves. The page grows from its middle.
  double shiftAt(Offset point, double extra) {
    var line = 0;
    for (final cut in cuts) {
      if (point.dy < _height(cut, point.dx)) break;
      line++;
    }
    return extra * (line / cuts.length - .5);
  }

  late final double _first = _middle(cuts.first);
  late final double _last = _middle(cuts.last);

  static double _middle(List<double> cut) {
    var low = double.infinity, high = double.negativeInfinity;
    for (var i = 1; i < cut.length; i += 2) {
      low = math.min(low, cut[i]);
      high = math.max(high, cut[i]);
    }
    return (low + high) / 2;
  }

  /// A smooth version of [shiftAt], for a colour that covers whole lines and
  /// the space between them.
  double smoothShift(double y, double extra) {
    final n = cuts.length;
    final line = (y - _first) / (_last - _first) * (n - 1) + .5;
    return extra * (line / n - .5);
  }
}
