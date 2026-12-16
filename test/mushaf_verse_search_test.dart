
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_verse_search.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MushafVerseSearchIndex index;

  setUpAll(() async {
    index = await MushafVerseSearchIndex.load(
      fullMushafCatalog,
    );
  });

  test('verified index maps all 6236 verses to 604 pages', () {
    expect(index.verses.length, 6236);
    expect(index.verses.map((v) => v.surah).toSet().length, 114);
    expect(index.verses.map((v) => v.page).toSet().length, 604);

    final kursi = index.verses.singleWhere(
      (v) => v.surah == 2 && v.verse == 255,
    );

    expect(kursi.page, 42);
    expect(index.verses.first.page, 1);
    expect(index.verses.last.page, 604);
  });

  test('search finds Arabic phrases without diacritics', () {
    final results = index.search('الحي القيوم');

    expect(
      results.any((v) => v.surah == 2 && v.verse == 255),
      isTrue,
    );

    expect(
      results.any((v) => v.surah == 3 && v.verse == 2),
      isTrue,
    );
  });

  test('diacritics and whitespace do not prevent matching', () {
    final plain = index.search('الحمد لله');

    final marked = index.search('  الْحَمْدُ   لِلَّهِ  ');

    expect(
      marked.map((v) => (v.surah, v.verse)),
      orderedEquals(
        plain.map((v) => (v.surah, v.verse)),
      ),
    );

    expect(index.search('   '), isEmpty);
  });

  test('opening basmala is not incorrectly indexed', () {
    final results = index.search(
      'بسم الله الرحمن الرحيم',
    );

    expect(
      results.map((v) => (v.surah, v.verse)),
      orderedEquals([(1, 1), (27, 30)]),
    );
  });

  test('whole words appear before partial verse matches', () {
    final results = index.search('قل');
    final normalized = normalizeVerseQuery('قل');

    bool whole(MushafVerseResult verse) =>
        ' ${verse.searchText} '.contains(' $normalized ') ||
        ' ${verse.uthmaniSearchText} '.contains(' $normalized ');

    expect(results, isNotEmpty);
    expect(whole(results.first), isTrue);
    expect(results.any((verse) => !whole(verse)), isTrue);

    var reachedPartial = false;

    for (final verse in results) {
      if (!whole(verse)) {
        reachedPartial = true;
      } else {
        expect(reachedPartial, isFalse);
      }
    }

    expect(
      results.any((v) => v.surah == 112 && v.verse == 1),
      isTrue,
    );

    final originalMatches = index.verses.where(
      (verse) =>
          verse.searchText.contains(normalized) ||
          verse.uthmaniSearchText.contains(normalized),
    );

    expect(
      results.map((v) => (v.surah, v.verse)).toSet(),
      originalMatches.map((v) => (v.surah, v.verse)).toSet(),
    );
  });

  test('modified Quran file is rejected', () async {
    final clean = await rootBundle.load(
      MushafVerseSearchIndex.cleanAsset,
    );

    final uthmani = await rootBundle.load(
      MushafVerseSearchIndex.uthmaniAsset,
    );

    final modified = Uint8List.fromList(
      clean.buffer.asUint8List(
        clean.offsetInBytes,
        clean.lengthInBytes,
      ),
    );

    modified[0] = modified[0] ^ 1;

    expect(
      () => MushafVerseSearchIndex.fromBytes(
        catalog: fullMushafCatalog,
        clean: modified,
        uthmani: uthmani.buffer.asUint8List(
          uthmani.offsetInBytes,
          uthmani.lengthInBytes,
        ),
      ),
      throwsFormatException,
    );
  });

  test('a result marks the words searched for and keeps its stop signs', () async {
    final index = await MushafVerseSearchIndex.load(fullMushafCatalog);
    MushafVerseResult verse(int surah, int ayah) =>
        index.verses.singleWhere((v) => v.surah == surah && v.verse == ayah);
    List<String> marked(MushafVerseResult v, String query) => [
      for (final i in v.matchedWords(query))
        normalizeVerseQuery(v.displayWords[i]),
    ];
    expect(marked(verse(1, 4), 'يوم'), ['يوم']);
    // Written otherwise in the Mushaf than it is typed.
    expect(verse(1, 4).matchedWords('مالك'), {0});
    expect(verse(2, 255).matchedWords('الحي القيوم'), hasLength(2));
    expect(verse(2, 21).matchedWords('يا أيها الناس'), {0, 1});
    // Words are shown joined to their sign, and none is lost.
    for (final v in index.verses) {
      expect(v.displayWords.any((w) => RegExp('^[\u06d6-\u06dc]').hasMatch(w)), isFalse);
      expect(v.displayWords.join().length, v.uthmani.replaceAll(' ', '').length);
    }
    // Every ayah found by a common word shows it in all but a few places.
    for (final query in ['يوم', 'الصلاة', 'الرحمن', 'الكتاب', 'السماوات', 'يا أيها الذين آمنوا', 'الله']) {
      final found = index.search(query);
      final bare = found.where((v) => v.matchedWords(query).isEmpty).length;
      expect(bare, lessThanOrEqualTo(found.length ~/ 20), reason: query);
    }
  });
}
