import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_content_bounds.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_safe_fit_bounds.dart';

void main() {
  test('full-page canvas preserves all 604 ArtBoxes and centers them', () {
    for (final size in [const Size(320, 400), const Size(390, 700), const Size(430, 800), const Size(844, 390), const Size(1024, 1366)]) {
      final reference = MushafPageGeometry(100, size).fit;
      for (var page = 1; page <= 604; page++) {
        final g = MushafPageGeometry(page, size);
        final r = g.renderedArt;
        expect(r.left, greaterThanOrEqualTo(-0.001));
        expect(r.top, greaterThanOrEqualTo(-0.001));
        expect(r.right, lessThanOrEqualTo(size.width + 0.001));
        expect(r.bottom, lessThanOrEqualTo(size.height + 0.001));
        expect(r.center.dx, closeTo(size.width / 2, 0.001));
        expect(r.center.dy, closeTo(size.height / 2, 0.001));
        expect(r.width / r.height, closeTo(g.art.width / g.art.height, 0.001));
        if (page > 2 && page != 7) expect(g.fit, closeTo(reference, 0.000001));
        final crop = mushafSafeFitBounds[page]!;
        final text = MushafPageGeometry(page, size, source: crop);
        expect(text.canvas, crop.size);
      }
    }
  });
}
