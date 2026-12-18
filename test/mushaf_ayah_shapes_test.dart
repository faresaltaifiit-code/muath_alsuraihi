import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_ayah_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('every ayah can be highlighted whole on its page', (tester) async {
    final geometry = (await tester.runAsync(MushafAyahGeometry.load))!;
    var ayahs = 0;
    for (final entry in fullMushafCatalog.pages) {
      final shapes = {
        for (final shape in geometry.pages[entry.page]!.verses)
          if (shape.rings.isNotEmpty) (shape.surah, shape.ayah),
      };
      for (final range in entry.ranges) {
        for (var ayah = range.firstVerse; ayah <= range.lastVerse; ayah++) {
          expect(shapes, contains((range.surah, ayah)), reason: 'page ${entry.page}');
          ayahs++;
        }
      }
    }
    expect(ayahs, greaterThanOrEqualTo(6236));
  });
}
