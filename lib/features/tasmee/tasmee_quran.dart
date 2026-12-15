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

  /// Words the engine counts in an ayah.
  int wordCount(int surah, int ayah) {
    final verse = this.verse(surah, ayah);
    return verse.mapping?.length ?? verse.tokens.length;
  }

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
  TasmeeProgress(this.quran, this.passage, {this.tajweed = false});
  final bool tajweed;
  int revision = 0;
  int? currentAyah, currentToken;
  final corrected = <String, ({int ayah, int token, String kind})>{};
  final TasmeeQuran quran;
  final Passage passage;

  /// Words covered by the tracker's evidence, before omissions are taken out.
  final _observed = <({int ayah, int token})>{};

  /// Possible omissions by event id. An evidence span can run across a word
  /// the reader skipped, so these stay hidden until the engine clears them.
  final _omitted = <String, ({int ayah, int token})>{};

  /// Omissions the reader has read past but the engine has not confirmed yet.
  final _owed = <String, ({int ayah, int token})>{};
  Set<({int ayah, int token})> get owed => _owed.values.toSet();
  Set<({int ayah, int token})> _revealed = const {};
  Set<({int ayah, int token})> get revealed => _revealed;

  /// The place reached when each skipped passage was first suspected, and the
  /// words between it and the skip once that is confirmed: the engine's span
  /// runs across them although the reader never said them.
  final _skipEnds = <String, WordRef>{};
  final _skipped = <String, Set<({int ayah, int token})>>{};
  WordRef? _word;

  void _syncRevealed() {
    final next = _observed.difference({
      ..._omitted.values,
      for (final words in _skipped.values) ...words,
    });
    if (next.length == _revealed.length && next.containsAll(_revealed)) return;
    _revealed = next;
    revision++;
  }

  void _trackSkip(CheckerEvent event) {
    if (_word case final reached?) {
      _skipEnds.putIfAbsent(event.id, () => reached);
    }
    final end = _skipEnds[event.id];
    if (event.state != 'confirmed' || end == null) return;
    final start = event.location;
    // A reader who skipped into a later ayah resumed at its start, or near it.
    final last = end.ayah > start.ayah ? end.ayah - 1 : end.ayah;
    _skipped[event.id] = {
      for (var ayah = start.ayah; ayah <= last; ayah++)
        for (
          var i = ayah == start.ayah ? start.word : 1;
          ayah < end.ayah
              ? i <= quran.wordCount(start.surah, ayah)
              : i < end.word;
          i++
        )
          if (quran.tokenFor((surah: start.surah, ayah: ayah, word: i), passage)
              case final token?)
            (ayah: ayah, token: token),
    };
  }

  final errors = <String, ({int ayah, int token, String kind})>{};
  final _alerted = <({int ayah, int token, String kind})>{};

  /// Returns true once for each confirmed, safely mapped mistake.
  bool apply(TilawaEvent event) {
    if (event is PositionEvent) {
      if (event.referenceVersion != TasmeeQuran.reference) return false;
      for (final word in event.withdrawn) {
        final token = quran.tokenFor(word, passage);
        if (token != null) _observed.remove((ayah: word.ayah, token: token));
      }
      _syncRevealed();
      if (event.state != 'locked' || event.hold != null) return false;
      final candidate = event.observed.firstOrNull;
      // Judge the fit, not `confidence`: that also falls when the words occur
      // elsewhere in the Quran, which is no doubt within a declared passage,
      // and it hid correct recitation of the short surahs.
      if (candidate == null || candidate.cost > maxPositionCost) return false;
      // Reveal only positions observed by the engine. A jump does not reveal skipped text.
      final word = candidate.word;
      final start = candidate.span.start;
      final end = candidate.span.end;
      if (quran.tokenFor(word, passage) == null) return false;
      // Observations are ranked alternatives. Only the winner's aligned span is evidence.
      final validSpan =
          end == word &&
          start.surah == word.surah &&
          start.ayah <= end.ayah &&
          quran.tokenFor(start, passage) != null &&
          (start.ayah < end.ayah || start.word <= end.word);
      final begin = validSpan ? start : word;
      for (var ayah = begin.ayah; ayah <= word.ayah; ayah++) {
        final verse = quran.verse(word.surah, ayah);
        final last = ayah == word.ayah
            ? word.word
            : verse.mapping?.length ?? verse.tokens.length;
        for (var i = ayah == begin.ayah ? begin.word : 1; i <= last; i++) {
          final ref = (surah: word.surah, ayah: ayah, word: i);
          final token = quran.tokenFor(ref, passage);
          if (token != null && !event.withdrawn.contains(ref))
            _observed.add((ayah: ayah, token: token));
        }
      }
      _word = word;
      currentAyah = word.ayah;
      currentToken = quran.tokenFor(word, passage);
      _syncRevealed();
    } else if (event is CheckerEvent) {
      if (omissionKinds.contains(event.errorClass)) {
        final token = quran.tokenFor(event.location, passage);
        if (event.state == 'resolved' || event.state == 'uncertain') {
          _omitted.remove(event.id);
          _skipEnds.remove(event.id);
          _skipped.remove(event.id);
        } else if (token != null &&
            (event.state == 'suspected' || event.state == 'confirmed')) {
          _omitted[event.id] = (ayah: event.location.ayah, token: token);
          if (event.errorClass == 'skipped_passage') _trackSkip(event);
        }
        if (token != null && event.state == 'suspected' && event.due) {
          final ref = (ayah: event.location.ayah, token: token);
          if (_owed[event.id] != ref) revision++;
          _owed[event.id] = ref;
        } else if (_owed.remove(event.id) != null) {
          revision++;
        }
        _syncRevealed();
      }
      if (event.state == 'resolved' || event.state == 'uncertain') {
        final old = errors.remove(event.id);
        if (old != null) {
          revision++;
          if (event.state == 'resolved') corrected[event.id] = old;
        }
      }
      if (event.state != 'confirmed' ||
          event.confidence < minMistakeConfidence ||
          !(tajweed && pronunciationLabels.containsKey(event.errorClass)) &&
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
      if (errors[event.id] != mistake) revision++;
      corrected.remove(event.id);
      errors[event.id] = mistake;
      return _alerted.add(mistake);
    }
    return false;
  }
}

/// Both limits were measured on 172 minutes of recitation, correct and with
/// known mistakes: more mistakes found than at .8, and no more false alerts in
/// correct recitation (none, but for two in takes with long pauses cut in).
const minMistakeConfidence = .7;

/// Weighted edits per phoneme between what was heard and the tracked place.
const maxPositionCost = .25;

const omissionKinds = {'omitted_word', 'skipped_passage'};

/// Tilawa's `madd_natural` is an obligatory long madd (muttasil or lazim) held
/// no longer than the reader's natural madd. It does not judge the natural madd.
const pronunciationLabels = {
  'short_vowel': 'حركة تحتاج مراجعة',
  'madd_natural': 'مد متصل أو لازم قُصِر',
};
