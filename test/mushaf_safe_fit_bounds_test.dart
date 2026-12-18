import 'package:flutter_test/flutter_test.dart';
import 'mushaf_page_art.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_safe_fit_bounds.dart';
void main() {
  test('all 604 safe crop rectangles are inside the original page', () {
    expect(mushafSafeFitBounds.length, 604);
    for (var page=1; page<=604; page++) {
      final art=mushafArtBounds[page]!;
      final crop=mushafSafeFitBounds[page]!;
      expect(crop.width, greaterThan(0));
      expect(crop.height, greaterThan(0));
      expect(crop.left, greaterThanOrEqualTo(art.left-0.00001));
      expect(crop.right, lessThanOrEqualTo(art.right+0.00001));
      expect(crop.top, greaterThanOrEqualTo(art.top-0.00001));
      expect(crop.bottom, lessThanOrEqualTo(art.bottom+0.00001));
    }
  });
}
