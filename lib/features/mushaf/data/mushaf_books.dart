import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether the unusual words of the page are shaded.
const mushafMeaningsKey = 'mushaf_word_meanings';

/// An unusual word or phrase of one ayah, with what it means.
class MushafWordMeaning {
  const MushafWordMeaning(
      {required this.surah, required this.ayah, required this.text, this.boxes = const []});

  final int surah, ayah;

  /// The line of the book as it is: the word, a colon and its meaning.
  final String text;

  /// Its place on the page, one part for each line it stands on. In PDF points
  /// from the top left of the page.
  final List<Rect> boxes;

  String get word => text.substring(0, text.indexOf(':')).trim();
  String get meaning => text.substring(text.indexOf(':') + 1).trim();
}

/// The two books that explain the Quran, kept on the phone as they were
/// published. tooling/tafsir/build.py packs them.
class MushafBooks {
  MushafBooks(this._tafsir, this.words);

  final List<List<String>> _tafsir;

  /// The unusual words of each page.
  final Map<int, List<MushafWordMeaning>> words;

  String? tafsir(int surah, int ayah) =>
      surah < 1 || surah > _tafsir.length || ayah < 1 || ayah > _tafsir[surah - 1].length
          ? null
          : _tafsir[surah - 1][ayah - 1];

  List<MushafWordMeaning> wordsOf(int page, int surah, int ayah) => [
        for (final word in words[page] ?? const <MushafWordMeaning>[])
          if (word.surah == surah && word.ayah == ayah) word,
      ];

  static Future<MushafBooks>? _loading;

  /// Read once. A failure is not kept, so the next call tries again.
  static Future<MushafBooks> load() => _loading ??= _read().onError((Object error, stack) {
        _loading = null;
        Error.throwWithStackTrace(error, stack);
      });

  static Future<MushafBooks> _read() async {
    final files = [
      for (final name in const ['tafsir', 'word-meanings'])
        await rootBundle.load('assets/data/$name.json.gz'),
    ];
    return compute(decode, [
      for (final file in files) file.buffer.asUint8List(file.offsetInBytes, file.lengthInBytes),
    ]);
  }

  @visibleForTesting
  static MushafBooks decode(List<Uint8List> files) {
    final [tafsir, words] = [
      for (final file in files) jsonDecode(utf8.decode(gzip.decode(file))),
    ];
    return MushafBooks(
      [for (final surah in tafsir as List) (surah as List).cast<String>()],
      {
        for (final MapEntry(key: page, value: rows) in (words as Map<String, dynamic>).entries)
          int.parse(page): [
            for (final [int surah, int ayah, String text, ...boxes] in (rows as List).cast<List>())
              MushafWordMeaning(surah: surah, ayah: ayah, text: text, boxes: [
                for (final [int l, int t, int r, int b] in boxes.cast<List>())
                  Rect.fromLTRB(l / 100, t / 100, r / 100, b / 100),
              ]),
          ],
      },
    );
  }
}
