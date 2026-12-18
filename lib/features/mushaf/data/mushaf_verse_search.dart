import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'mushaf_catalog.dart';

String normalizeVerseQuery(String value) {
  return normalizeMushafSearch(value)
      .replaceAll(
        RegExp(r'[\u064b-\u065f\u0670\u0640\u06d6-\u06ed]'),
        '',
      )
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

final _stopSign = RegExp(' ([\u06d6-\u06dc])');

class MushafVerseResult {
  const MushafVerseResult({
    required this.surah,
    required this.surahName,
    required this.verse,
    required this.page,
    required this.uthmani,
    required this.searchText,
    required this.uthmaniSearchText,
  });

  final int surah;
  final String surahName;
  final int verse;
  final int page;
  final String uthmani;
  final String searchText;
  final String uthmaniSearchText;

  /// The words as shown in a result. A stop sign stands after a space in the
  /// source; here it joins its word, so that it is never left alone on a line.
  /// For display only: [uthmani] itself is never changed.
  List<String> get displayWords => uthmani
      .replaceAllMapped(_stopSign, (sign) => sign[1]!)
      .split(' ');

  /// The places in [displayWords] that [query] matched. Empty when the two
  /// spellings cannot be told to agree word by word: then nothing is marked.
  Set<int> matchedWords(String query) {
    final wanted = normalizeVerseQuery(query);
    if (wanted.isEmpty) return const {};
    final shown = displayWords;
    final words = <(int, String)>[
      for (var i = 0; i < shown.length; i++)
        if (normalizeVerseQuery(shown[i]) case final word when word.isNotEmpty)
          (i, word),
    ];
    final matched = _matches([
      for (final (i, word) in words) (word, i),
    ], wanted);
    if (matched.isNotEmpty) return matched;

    // The everyday spelling splits some words that are written as one.
    final plain = searchText.split(' ');
    // The basmala above the first ayah is not part of the searched text.
    var at = words.length - uthmaniSearchText.split(' ').length;
    final aligned = <(String, int)>[];
    for (var i = 0; i < plain.length; i++) {
      if (at < 0 || at >= words.length) return const {};
      aligned.add((plain[i], words[at].$1));
      final joined =
          const {'يا', 'ويا'}.contains(plain[i]) &&
          words[at].$2 != plain[i];
      if (!joined) at++;
    }
    return at == words.length ? _matches(aligned, wanted) : const {};
  }

  static Set<int> _matches(List<(String, int)> words, String wanted) {
    final text = words.map((word) => word.$1).join(' ');
    final matched = <int>{};
    for (
      var start = text.indexOf(wanted);
      start >= 0;
      start = text.indexOf(wanted, start + 1)
    ) {
      var from = 0;
      for (final (word, place) in words) {
        final to = from + word.length;
        if (from < start + wanted.length && to > start) matched.add(place);
        from = to + 1;
      }
    }
    return matched;
  }
}

/// The text of the ayahs in [ranges], for showing. The basmala written before
/// the first ayah of a surah is not part of that ayah, so it is left out.
Future<Map<(int, int), String>> loadAyahTexts(
  Iterable<MushafVerseRange> ranges, {
  AssetBundle? bundle,
}) async {
  final source = await (bundle ?? rootBundle).loadString(
    MushafVerseSearchIndex.uthmaniAsset,
    cache: false,
  );
  final texts = <(int, int), String>{};
  for (final range in ranges) {
    var at = source.indexOf('\n${range.surah}|${range.firstVerse}|') + 1;
    // Only the very first line of the file has no line before it.
    for (var ayah = range.firstVerse; ayah <= range.lastVerse; ayah++) {
      final start = '${range.surah}|$ayah|';
      if (!source.startsWith(start, at)) break;
      final end = source.indexOf('\n', at);
      var text = source.substring(at + start.length, end).trim();
      if (ayah == 1 && range.surah != 1 && range.surah != 9) {
        text = text.split(' ').skip(4).join(' ');
      }
      texts[(range.surah, ayah)] = text.replaceAllMapped(
        _stopSign,
        (sign) => sign[1]!,
      );
      at = end + 1;
    }
  }
  return texts;
}

class MushafVerseSearchIndex {
  MushafVerseSearchIndex._(this.verses);

  static const sourceName = 'Tanzil Project';
  static const sourceUrl = 'https://tanzil.net/';
  static const sourceVersion = '1.1';

  static const cleanAsset =
      'assets/data/quran-simple-clean.txt';

  static const uthmaniAsset =
      'assets/data/quran-uthmani.txt';

  static const cleanHash =
      '228df2a717671aeb9d2ff573002bd28d6b3f973f4bc7153554e3a81663d67610';

  static const uthmaniHash =
      '7f30c647331a61100ebf24a80507dc0fcdd9f2df97f1312b5b2dfcb982a7f326';

  final List<MushafVerseResult> verses;

  static Future<MushafVerseSearchIndex> load(
    MushafCatalog catalog, {
    AssetBundle? bundle,
  }) async {
    final assets = bundle ?? rootBundle;

    final cleanData = await assets.load(cleanAsset);
    final uthmaniData = await assets.load(uthmaniAsset);

    Uint8List bytes(ByteData value) =>
        value.buffer.asUint8List(
          value.offsetInBytes,
          value.lengthInBytes,
        );

    return fromBytes(
      catalog: catalog,
      clean: bytes(cleanData),
      uthmani: bytes(uthmaniData),
    );
  }

  static Map<(int, int), String> _parse(
    Uint8List bytes,
    String expectedHash,
  ) {
    if (sha256.convert(bytes).toString() != expectedHash) {
      throw const FormatException(
        'Quran text integrity verification failed',
      );
    }

    final verses = <(int, int), String>{};

    for (final line
        in const LineSplitter().convert(utf8.decode(bytes))) {
      if (line.trim().isEmpty || line.startsWith('#')) {
        continue;
      }

      final fields = line.split('|');

      if (fields.length != 3) {
        throw const FormatException('Invalid Quran record');
      }

      final surah = int.tryParse(fields[0]);
      final verse = int.tryParse(fields[1]);

      if (surah == null ||
          verse == null ||
          surah < 1 ||
          surah > 114 ||
          verse < 1 ||
          fields[2].trim().isEmpty) {
        throw const FormatException('Invalid Quran verse');
      }

      final key = (surah, verse);

      if (verses.containsKey(key)) {
        throw const FormatException('Duplicate Quran verse');
      }

      // Preserve the original text without modifications.
      verses[key] = fields[2];
    }

    if (verses.length != 6236) {
      throw const FormatException('Incomplete Quran text');
    }

    return verses;
  }

  static MushafVerseSearchIndex fromBytes({
    required MushafCatalog catalog,
    required Uint8List clean,
    required Uint8List uthmani,
  }) {
    final cleanText = _parse(clean, cleanHash);
    final original = _parse(uthmani, uthmaniHash);

    if (catalog.pages.length != 604) {
      throw const FormatException(
        'Complete Mushaf catalog required',
      );
    }

    final locations = <(int, int), (int, String)>{};

    for (final page in catalog.pages) {
      for (final range in page.ranges) {
        for (var verse = range.firstVerse;
            verse <= range.lastVerse;
            verse++) {
          final key = (range.surah, verse);

          if (locations.containsKey(key)) {
            throw const FormatException(
              'Duplicate verse location',
            );
          }

          locations[key] = (page.page, range.name);
        }
      }
    }

    if (locations.length != 6236 ||
        !locations.keys.every(cleanText.containsKey) ||
        !locations.keys.every(original.containsKey)) {
      throw const FormatException(
        'Quran text and Mushaf catalog mismatch',
      );
    }

    final cleanBasmala = normalizeVerseQuery(
      cleanText[(1, 1)]!,
    );

    final uthmaniBasmala = normalizeVerseQuery(
      original[(1, 1)]!,
    );

    String searchable(
      String text,
      (int, int) key,
      String basmala,
    ) {
      final value = normalizeVerseQuery(text);

      // The export includes an opening basmala in the
      // first verse of most surahs. Do not index it as
      // a separate numbered verse in those surahs.
      if (key.$2 == 1 &&
          key.$1 != 1 &&
          key.$1 != 9 &&
          value.startsWith('$basmala ')) {
        return value.substring(basmala.length + 1);
      }

      return value;
    }

    final results = <MushafVerseResult>[];

    for (final entry in cleanText.entries) {
      final key = entry.key;
      final location = locations[key]!;

      results.add(
        MushafVerseResult(
          surah: key.$1,
          verse: key.$2,
          surahName: location.$2,
          page: location.$1,
          uthmani: original[key]!,
          searchText: searchable(
            entry.value,
            key,
            cleanBasmala,
          ),
          uthmaniSearchText: searchable(
            original[key]!,
            key,
            uthmaniBasmala,
          ),
        ),
      );
    }

    return MushafVerseSearchIndex._(
      List.unmodifiable(results),
    );
  }

  List<MushafVerseResult> search(String query) {
    final normalized = normalizeVerseQuery(query);

    if (normalized.isEmpty) {
      return const [];
    }

    final exact = <MushafVerseResult>[];
    final partial = <MushafVerseResult>[];

    bool wholeMatch(String text) =>
        ' $text '.contains(' $normalized ');

    for (final verse in verses) {
      if (wholeMatch(verse.searchText) ||
          wholeMatch(verse.uthmaniSearchText)) {
        exact.add(verse);
      } else if (verse.searchText.contains(normalized) ||
          verse.uthmaniSearchText.contains(normalized)) {
        partial.add(verse);
      }
    }

    return List.unmodifiable([...exact, ...partial]);
  }
}