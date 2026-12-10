import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_reading_position.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('automatic position takes precedence over legacy and bookmark', () async {
    SharedPreferences.setMockInitialValues({
      'mushaf_reading_position': '{"page":42,"landscapeOffsetPerWidth":3.5}',
      'qcf4_last_page': 20,
      'qcf4_bookmark_page': 86,
    });
    final prefs = await SharedPreferences.getInstance();
    expect(lastMushafReadingPage(prefs), 42);
    await prefs.remove('qcf4_bookmark_page');
    expect(lastMushafReadingPage(prefs), 42);
  });

  test('corrupt automatic data falls back safely to legacy position', () async {
    SharedPreferences.setMockInitialValues({
      'mushaf_reading_position': '{broken',
      'qcf4_last_page': 604,
    });
    final prefs = await SharedPreferences.getInstance();
    expect(lastMushafReadingPage(prefs), 604);
    await prefs.remove('qcf4_last_page');
    expect(lastMushafReadingPage(prefs), isNull);
  });

  test('explicit verse is validated independently of manual bookmark', () async {
    SharedPreferences.setMockInitialValues({
      'mushaf_reading_position': '{"page":42,"surah":2,"verse":255}',
      'qcf4_bookmark_page': 86,
      'qcf4_bookmark_verse': 45,
      'mushaf_bookmark_surah': 4,
    });
    final prefs = await SharedPreferences.getInstance();
    expect(lastMushafReadingVerse(prefs)?.verse, 255);
    await prefs.remove('qcf4_bookmark_verse');
    expect(lastMushafReadingVerse(prefs)?.verse, 255);
    await prefs.setString('mushaf_reading_position', '{"page":42,"surah":4,"verse":45}');
    expect(lastMushafReadingVerse(prefs), isNull);
  });
}
