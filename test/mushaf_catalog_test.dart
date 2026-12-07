import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_trial_index.dart';

void main() {
  test('trial catalog restricts navigation to installed pages', () {
    expect(trialCatalog.pages.map((e) => e.page), [1, 2, 3, 4]);
    expect(trialCatalog.page(5), isNull);
    expect(trialCatalog.page(1)!.ranges.single.lastVerse, 7);
    expect(trialCatalog.page(4)!.ranges.single.lastVerse, 24);
    expect(trialCatalog.matchingSurah('الْبَقَرَة').map((e) => e.page), [2, 3, 4]);
    expect(normalizeMushafSearch('١۲٣'), '123');
  });

  test('page metadata can represent multiple surahs without invented values', () {
    const first = MushafVerseRange(surah: 1, name: 'الفاتحة', firstVerse: 1, lastVerse: 7);
    const second = MushafVerseRange(surah: 2, name: 'البقرة', firstVerse: 1, lastVerse: 5);
    final mixed = MushafPageEntry(page: 1, juz: 1, ranges: [first, second]);
    final catalog = MushafCatalog([mixed]);
    expect(catalog.page(1)!.ranges, [first, second]);
    expect(() => MushafCatalog([mixed, mixed]), throwsArgumentError);
    expect(() => MushafCatalog([const MushafPageEntry(page: 605, juz: 1, ranges: [first])]), throwsArgumentError);
  });
}
