import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

class TasmeeQuran {
  TasmeeQuran(List<int> bytes, String indexJson) {
    final index = jsonDecode(indexJson) as Map<String, dynamic>;
    if (index['quranSha256'] != sha256.convert(bytes).toString() ||
        index['reference'] != reference) {
      throw const FormatException(
        'Tasmee index does not match the Quran asset',
      );
    }
    final exceptions = (index['maps'] as Map<String, dynamic>);
    final unverified = (index['unverified'] as List).cast<String>().toSet();
    for (final line in const LineSplitter().convert(utf8.decode(bytes))) {
      if (!RegExp(r'^\d+\|').hasMatch(line)) continue;
      final fields = line.split('|');
      final surah = int.parse(fields[0]);
      final ayah = int.parse(fields[1]);
      final key = '$surah:$ayah';
      final text = fields[2];
      _verses
          .putIfAbsent(surah, () => [])
          .add(
            TasmeeVerse(
              text,
              !unverified.contains(key),
              (exceptions[key] as List?)?.cast<int>(),
            ),
          );
      if (_verses[surah]!.length != ayah)
        throw FormatException('Invalid verse $key');
    }
    if (_verses.length != 114 ||
        _verses.values.fold<int>(0, (sum, v) => sum + v.length) != 6236 ||
        index['checkedVerses'] != 6236) {
      throw const FormatException('Incomplete Quran index');
    }
  }

  static const reference = 'ref-v3';
  final _verses = <int, List<TasmeeVerse>>{};
  int verseCount(int surah) => _verses[surah]?.length ?? 0;
  TasmeeVerse verse(int surah, int ayah) => _verses[surah]![ayah - 1];

  int? tokenFor(WordRef word, Passage passage) {
    if (word.surah != passage.surah ||
        word.ayah < passage.fromAyah ||
        word.ayah > passage.toAyah ||
        word.ayah > verseCount(word.surah))
      return null;
    final verse = this.verse(word.surah, word.ayah);
    final mapping = verse.mapping;
    if (!verse.verified ||
        word.word < 1 ||
        word.word > (mapping?.length ?? verse.tokens.length))
      return null;
    return mapping?[word.word - 1] ?? word.word - 1;
  }
}

class TasmeeVerse {
  TasmeeVerse(this.text, this.verified, this.mapping)
    : tokens = RegExp(r'\S+').allMatches(text).toList(growable: false);
  final String text;
  final bool verified;
  final List<int>? mapping;
  final List<RegExpMatch> tokens;
}

class TasmeeProgress {
  TasmeeProgress(this.quran, this.passage);
  final TasmeeQuran quran;
  final Passage passage;
  final revealed = <({int ayah, int token})>{};
  final errors = <String, ({int ayah, int token, String kind})>{};
  final _alerted = <({int ayah, int token, String kind})>{};

  /// Returns true once for each confirmed, safely mapped mistake.
  bool apply(TilawaEvent event) {
    if (event is PositionEvent) {
      if (event.referenceVersion != TasmeeQuran.reference) return false;
      for (final word in event.withdrawn) {
        final token = quran.tokenFor(word, passage);
        if (token != null) revealed.remove((ayah: word.ayah, token: token));
      }
      if (event.state != 'locked' || event.hold != null || event.spanHold)
        return false;
      final candidate = event.observed.firstOrNull;
      if (candidate == null || candidate.confidence < .8) return false;
      // Reveal only positions observed by the engine. A jump does not reveal skipped text.
      final word = candidate.word;
      final start = candidate.span.start;
      final end = candidate.span.end;
      final first =
          start.surah == word.surah &&
              start.ayah == word.ayah &&
              end.surah == word.surah &&
              end.ayah == word.ayah &&
              end.word == word.word
          ? start.word
          : word.word;
      if (quran.tokenFor(word, passage) == null) return false;
      for (var index = first.clamp(1, word.word); index <= word.word; index++) {
        final token = quran.tokenFor((
          surah: word.surah,
          ayah: word.ayah,
          word: index,
        ), passage);
        if (token != null) revealed.add((ayah: word.ayah, token: token));
      }
    } else if (event is CheckerEvent) {
      if (event.state == 'resolved' || event.state == 'uncertain')
        errors.remove(event.id);
      if (event.state != 'confirmed' ||
          event.confidence < .8 ||
          !const {
            'wrong_word',
            'omitted_word',
            'added_word',
            'skipped_passage',
          }.contains(event.errorClass))
        return false;
      final word = event.location;
      final token = quran.tokenFor(word, passage);
      if (token == null) return false;
      final mistake = (ayah: word.ayah, token: token, kind: event.errorClass);
      errors[event.id] = mistake;
      return _alerted.add(mistake);
    }
    return false;
  }
}
