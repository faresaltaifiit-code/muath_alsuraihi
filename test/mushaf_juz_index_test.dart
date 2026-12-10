import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';

void main() {
  test('all 30 juz destinations match corrected catalog', () {
    final starts = fullMushafCatalog.juzStartPages;

    expect(starts.keys, orderedEquals(
      List.generate(30, (i) => i + 1),
    ));

    expect(starts.values, orderedEquals([
      1, 22, 42, 62, 82, 102, 121, 142, 162, 182,
      201, 222, 242, 262, 282, 302, 322, 342, 362, 382,
      402, 422, 442, 462, 482, 502, 522, 542, 562, 582,
    ]));
  });

  test('navigation does not overwrite page header metadata', () {
    expect(fullMushafCatalog.juzStartPages[7], 121);
    expect(fullMushafCatalog.page(121)!.juz, 6);
  });

  test('restricted catalog preserves available pages', () {
    final preview = MushafCatalog([
      fullMushafCatalog.page(42)!,
      fullMushafCatalog.page(43)!,
    ]);

    expect(preview.juzStartPages, {3: 42});
  });
}
