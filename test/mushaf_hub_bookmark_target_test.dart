import 'package:flutter_test/flutter_test.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marks.dart';

void main() {
  test('hub restores exact bookmark verse', () {
    final target = resolveMushafMark(fullMushafCatalog, 
      page: 42,
      surah: 2,
      verse: 255,
    )!;

    expect(target.page, 42);
    expect(target.surah, 2);
    expect(target.verse, 255);
    expect(target.highlightText, isFalse);
  });

  test('invalid verse metadata falls back to page only', () {
    final target = resolveMushafMark(fullMushafCatalog, 
      page: 42,
      surah: 2,
      verse: 999,
    )!;

    expect(target.page, 42);
    expect(target.surah, isNull);
    expect(target.verse, isNull);
  });

  test('ambiguous legacy verse is never guessed', () {
    final target = resolveMushafMark(fullMushafCatalog, 
      page: 604,
      surah: null,
      verse: 2,
    )!;

    expect(target.page, 604);
    expect(target.surah, isNull);
    expect(target.verse, isNull);
  });

  test('legacy bookmark restores uniquely identifiable verse', () {
    final target = resolveMushafMark(fullMushafCatalog, 
      page: 42,
      surah: null,
      verse: 255,
    )!;

    expect(target.page, 42);
    expect(target.surah, 2);
    expect(target.verse, 255);
  });

  test('invalid page does not create a bookmark target', () {
    for (final page in [null, 0, 605]) {
      expect(
        resolveMushafMark(fullMushafCatalog, 
          page: page,
          surah: 2,
          verse: 255,
        ),
        isNull,
      );
    }
  });
}
