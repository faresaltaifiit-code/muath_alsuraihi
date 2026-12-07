import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_content_bounds.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(390, 844), const Size(430, 932), const Size(320, 400)]) {
    for (var page = 1; page <= 4; page++) {
      test('page $page fits and preserves top and bottom on $size', () {
        final geometry = MushafPageGeometry(page, size);
        final art = geometry.renderedArt;
        final content = geometry.renderedContent;
        expect(art.contains(content.topLeft), isTrue);
        expect(art.contains(content.bottomRight), isTrue);
        expect(content.top, closeTo(art.top + (geometry.art.bottom - geometry.content.bottom) * geometry.fit, 0.001));
        final zoom = geometry.contentFitZoom;
        final immersive = geometry.immersiveZoom;
        expect(content.width * immersive, lessThanOrEqualTo(size.width + 0.01));
        expect(content.height * immersive, lessThanOrEqualTo(size.height + 0.01));
        final offset = geometry.immersiveOffset(immersive);
        expect(content.center.dx * immersive + offset.dx, closeTo(size.width / 2, 0.01));
        expect(content.center.dy * immersive + offset.dy, closeTo(size.height / 2, 0.01));
        expect(content.width * zoom, lessThanOrEqualTo(size.width));
        final preferred = geometry.preferredContentY(zoom);
        if (content.height * zoom > size.height) {
          expect(content.top * zoom + preferred, closeTo(0, 0.01));
        } else {
          expect((content.center.dy * zoom + preferred - size.height / 2).abs(), lessThanOrEqualTo(size.height / 2));
        }
        // At the two horizontal pan limits both original page edges remain reachable.
        expect(art.left * zoom, greaterThanOrEqualTo(-0.01));
        expect(art.right * zoom + size.width * (1 - zoom), lessThanOrEqualTo(size.width + 0.01));
        final topLimit = geometry.constrainPageY(zoom, 100000);
        final bottomLimit = geometry.constrainPageY(zoom, -100000);
        expect(topLimit, greaterThanOrEqualTo(bottomLimit));
        if (art.height * zoom >= size.height) {
          expect(art.top * zoom + topLimit, closeTo(0, 0.01));
          expect(art.bottom * zoom + bottomLimit, closeTo(size.height, 0.01));
        } else {
          final centered = geometry.centerContentY(zoom);
          expect(art.top * zoom + centered, greaterThanOrEqualTo(-0.01));
          expect(art.bottom * zoom + centered, lessThanOrEqualTo(size.height + 0.01));
        }
        const largeZoom = 3.0;
        final largeTop = geometry.constrainPageY(largeZoom, 100000);
        final largeBottom = geometry.constrainPageY(largeZoom, -100000);
        expect(art.top * largeZoom + largeTop, greaterThanOrEqualTo(-0.01));
        expect(art.bottom * largeZoom + largeBottom, lessThanOrEqualTo(size.height + 0.01));
        expect(art.left * largeZoom, greaterThanOrEqualTo(-0.01));
        expect(art.right * largeZoom + size.width * (1 - largeZoom), lessThanOrEqualTo(size.width + 0.01));
      });
    }
  }
}
