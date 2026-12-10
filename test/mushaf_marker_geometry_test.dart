import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MushafMarkerGeometry geometry;

  setUpAll(() async {
    geometry = await MushafMarkerGeometry.load();
  });

  test('all 6236 marker references match the catalog', () {
    expect(geometry.pages.length, 604);

    final refs = <(int, int)>{};

    for (final p in fullMushafCatalog.pages) {
      final actual = geometry.pages[p.page]!;

      final expected = [
        for (final range in p.ranges)
          for (var v = range.firstVerse; v <= range.lastVerse; v++)
            (range.surah, v),
      ];

      expect(
        actual.markers.map((m) => (m.surah, m.verse)),
        orderedEquals(expected),
      );

      for (final m in actual.markers) {
        expect(refs.add((m.surah, m.verse)), isTrue);
      }
    }

    expect(refs.length, 6236);
  });

  test('full-page projection stays inside view bounds', () {
    for (final size in [
      const Size(390, 844),
      const Size(844, 600),
      const Size(1170, 1800),
    ]) {
      for (final p in geometry.pages.values) {
        for (final m in p.markers) {
          final rect = p.project(m, size)!;

          expect(rect.isEmpty, isFalse);
          expect(rect.left, greaterThanOrEqualTo(-0.001));
          expect(rect.top, greaterThanOrEqualTo(-0.001));
          expect(rect.right, lessThanOrEqualTo(size.width + 0.001));
          expect(rect.bottom, lessThanOrEqualTo(size.height + 0.001));
        }
      }
    }
  });

  test('page 86 marker coordinates match inspected exception', () {
    final p = geometry.pages[86]!;
    final m = p.find(4, 45)!;

    expect(m.pdfRect.left, closeTo(93.1324, 0.001));
    expect(m.pdfRect.bottom, closeTo(468.8302, 0.001));
    expect(p.markers.length, 7);
  });

  test('composed page marker hit test', () {
    final p = geometry.pages[42]!;
    final m = p.find(2, 255)!;
    const size = Size(390, 700);

    expect(p.body, isNotNull);

    final rect = p.project(
      m,
      size,
      readingBounds: p.art,
    )!;

    expect(
        p.hitTest(
          rect.center,
          size,
          readingBounds: p.art,
        ),
        same(m));
  });

  test('hit test does not select nearest marker', () {
    final p = geometry.pages[86]!;
    const size = Size(390, 700);

    expect(p.hitTest(const Offset(-5, -5), size), isNull);

    for (final m in p.markers) {
      final rect = p.project(m, size)!;
      expect(p.hitTest(rect.center, size), same(m));
    }
  });
}
