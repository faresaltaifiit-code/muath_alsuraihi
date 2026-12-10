import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_ayah_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('candidate pages match existing original fingerprints', () async {
    final data = await MushafAyahGeometry.load();
    final markers = await MushafMarkerGeometry.load();
    expect(data.pages.length, 604);
    expect(data.pages.values.fold<int>(0, (n, page) => n + page.verses.length), 6236);
    for (final entry in data.pages.entries) {
      expect(entry.value.sha256, markers.pages[entry.key]!.sha256);
    }
    expect(data.pages[1]!.verses.any((v) => v.surah == 1 && v.ayah == 3), isTrue);
    expect(data.pages[42]!.verses.any((v) => v.surah == 2 && v.ayah == 255), isTrue);
  });
}
