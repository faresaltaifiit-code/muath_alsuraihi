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

  /// Words of the basmala written before the first ayah. Al-Fatihah counts it
  /// as that ayah, and At-Tawbah has none.
  int basmalaTokens(int surah, int ayah) =>
      ayah == 1 && surah != 1 ? verse(surah, 1).mapping?.firstOrNull ?? 0 : 0;

  /// Whether the passage opens with Al-Fatihah's basmala and goes on past it:
  /// saying it is then left to the reader, as before every other surah.
  static bool basmalaIsOptional(Passage passage) =>
      passage.surah == 1 && passage.fromAyah == 1 && passage.toAyah > 1;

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

/// The text of [verse] without the basmala that stands above it.
String ayahText(TasmeeQuran quran, int surah, int ayah) {
  final verse = quran.verse(surah, ayah);
  final basmala = quran.basmalaTokens(surah, ayah);
  return basmala == 0
      ? verse.text
      : verse.text.substring(verse.tokens[basmala].start);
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
  TasmeeProgress(
    this.quran,
    this.passage, {
    this.tajweed = false,
    this.stopAtMistakes = false,
  });
  final bool tajweed;

  /// Whether a mistake holds the page at its word until it is said right, from
  /// the first sign of it. The engine itself keeps following the reader.
  final bool stopAtMistakes;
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

  /// Omissions alerted when read past: the engine confirms them some 25
  /// seconds later, which must not alert a second time.
  final _owedAlerted = <String>{};

  /// True once for each word left out, as soon as it is read past.
  bool takeNewOmission() {
    var found = false;
    for (final MapEntry(key: id, value: word) in _owed.entries) {
      if (!_owedAlerted.add(id)) continue;
      _lastAlert = (ayah: word.ayah, token: word.token, kind: 'omitted_word');
      found = true;
    }
    return found;
  }

  Set<({int ayah, int token})> _revealed = const {};
  Set<({int ayah, int token})> get revealed => _revealed;

  /// The place reached when each skipped passage was first suspected, and the
  /// words between it and the skip once that is confirmed: the engine's span
  /// runs across them although the reader never said them.
  final _skipEnds = <String, WordRef>{};
  final _skipped = <String, Set<({int ayah, int token})>>{};
  WordRef? _word;

  /// The words a confirmed skipped passage left out.
  Set<({int ayah, int token})> skippedWords(String id) =>
      _skipped[id] ?? const {};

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
  final _doubtAlerted = <({int ayah, int token, String kind})>{};

  /// Mistakes the engine noticed but would not confirm. On 264 minutes with
  /// known mistakes they hold most of those it misses: with them 90% of the
  /// wrong words are shown, not 47%. Correct recitation has one in 11 minutes,
  /// so they are shown for the reader to judge and never counted.
  final _doubts = <String, ({int ayah, int token, String kind})>{};
  List<({int ayah, int token, String kind})> get doubts => [
    for (final doubt in _doubts.values.toSet())
      if (!errors.values.any(
        (error) =>
            error.ayah == doubt.ayah && (error.token - doubt.token).abs() <= 1,
      ))
        doubt,
  ];

  /// True once for each doubtful place, however often the engine wavers on it.
  /// A mistake already alerted as certain does not alert again as a doubt, but
  /// a doubt that turns certain does: its colour changes to red.
  bool takeNewDoubt() {
    var found = false;
    for (final doubt in doubts) {
      if (_alerted.contains(doubt) || !_doubtAlerted.add(doubt)) continue;
      _lastAlert = doubt;
      found = true;
    }
    return found;
  }

  ({int ayah, int token, String kind})? _lastAlert;

  /// The place last alerted, unless the reader has corrected it since.
  ({int ayah, int token, String kind})? get lastAlert =>
      errors.containsValue(_lastAlert) ||
          doubts.contains(_lastAlert) ||
          _lastAlert != null &&
              owed.contains((ayah: _lastAlert!.ayah, token: _lastAlert!.token))
      ? _lastAlert
      : null;

  void _judgeDoubt(CheckerEvent event) {
    final token = quran.tokenFor(event.location, passage);
    final unsure =
        event.state == 'uncertain' ||
        event.state == 'confirmed' && event.confidence < minMistakeConfidence;
    if (unsure &&
        token != null &&
        memorizationKinds.contains(event.errorClass) &&
        !_isOpening(event) &&
        !_isOptional(event) &&
        !_isJoined(event)) {
      final doubt = _doubts[event.id] = (
        ayah: event.location.ayah,
        token: token,
        kind: event.errorClass,
      );
      if (_owedAlerted.contains(event.id)) _doubtAlerted.add(doubt);
      revision++;
    } else if (_doubts.remove(event.id) case final old?) {
      if (event.state == 'resolved') {
        _alerted.remove(old);
        _doubtAlerted.remove(old);
      }
      revision++;
    }
  }

  /// A word written for a pause but joined to the next: rahmah, rahmatun.
  static bool _isJoined(CheckerEvent event) {
    final written = event.expected?.replaceAll(_vowels, '') ?? '';
    final heard = event.observed?.replaceAll(_vowels, '') ?? '';
    return event.errorClass == 'wrong_word' &&
        written.endsWith('ه') &&
        heard.startsWith('${written.substring(0, written.length - 1)}ت') &&
        heard.length <= written.length + 1;
  }

  /// Before the first place is followed, the engine can take the words said
  /// to open a recitation for a wrong first word.
  bool _isOpening(CheckerEvent event) {
    if (_word != null) return false;
    final heard = event.observed?.replaceAll(_vowels, '') ?? '';
    return heard.length >= 3 && _opening.contains(heard);
  }

  bool _isOptional(CheckerEvent event) =>
      TasmeeQuran.basmalaIsOptional(passage) &&
      event.location.ayah == 1 &&
      omissionKinds.contains(event.errorClass) &&
      !(_skipped[event.id]?.any((word) => word.ayah > 1) ?? false);

  ({int ayah, int token})? _held;

  /// The possible mistakes the reader was already stopped for, or that came up
  /// while stopped. Each stops once, however the engine judges it later.
  final _asked = <String>{};

  /// Those said again and read on from before the engine was certain.
  final _saidAgain = <String>{};

  /// The place a possible mistake is open at: certain, doubtful, or left out.
  ({int ayah, int token})? _openAt(String id) {
    if (errors[id] ?? _doubts[id] case final m?
        when memorizationKinds.contains(m.kind)) {
      return (ayah: m.ayah, token: m.token);
    }
    return _owed[id];
  }

  /// Whether the mistake the reader is stopped at is a certain one.
  bool get heldSurely => errors.values.any(
    (m) =>
        _held == (ayah: m.ayah, token: m.token) &&
        memorizationKinds.contains(m.kind),
  );
  Set<({int ayah, int token})> _shownBefore = const {};
  bool _wentBack = false;

  /// The mistaken word the reader is asked to say again.
  ({int ayah, int token})? get held => _held;

  /// Whether a recited word shows: at a held mistake, nothing new after it
  /// does. What already showed stays, so that no word blinks.
  bool shows(({int ayah, int token}) word) =>
      _revealed.contains(word) &&
      (_held == null ||
          _compare(word, _held!) <= 0 ||
          _shownBefore.contains(word));

  static int _compare(({int ayah, int token}) a, ({int ayah, int token}) b) =>
      a.ayah != b.ayah ? a.ayah - b.ayah : a.token - b.token;

  // Each time the reader goes on after listening, the engine opens a session
  // anew and names its events from the start again.
  int _rounds = 0;
  Set<({int ayah, int token})> _before = const {};

  /// The first word followed since then, and what each omission proved to be:
  /// true when it only names words recited before the reader listened.
  ({int ayah, int token})? _roundStart;
  final _recitedBefore = <String, bool>{};

  /// Mistakes of the ayah listened to, and those of them recited again.
  final _relearnt = <String, ({int ayah, int token})>{};
  final _repeated = <String>{};

  /// Goes on in a new session of the engine, from [ayah], which the reader has
  /// just listened to. Everything followed until now stays.
  void continueFrom(int ayah) {
    final round = 'r${_rounds++}/';
    void rename<T>(Map<String, T> map) {
      final old = Map.of(map);
      map.clear();
      old.forEach((id, value) => map['$round$id'] = value);
    }

    void renameAll(Set<String> ids) {
      final old = ids.toList();
      ids.clear();
      ids.addAll(old.map((id) => '$round$id'));
    }

    rename(corrected);
    rename(_omitted);
    rename(_owed);
    rename(_skipEnds);
    rename(_skipped);
    rename(errors);
    rename(_doubts);
    renameAll(_owedAlerted);
    renameAll(_asked);
    renameAll(_saidAgain);
    _relearnt
      ..clear()
      ..addAll({
        for (final MapEntry(:key, :value) in {..._omitted, ..._owed}.entries)
          if (value.ayah == ayah) key: value,
        for (final MapEntry(:key, :value) in {..._doubts, ...errors}.entries)
          if (value.ayah == ayah) key: (ayah: value.ayah, token: value.token),
      });
    _repeated.clear();
    _recitedBefore.clear();
    // The same mistake made again after listening alerts again.
    _alerted.removeWhere((m) => m.ayah == ayah);
    _before = {..._observed};
    _roundStart = null;
    _word = null;
  }

  /// Whether the engine misses words that were recited before listening: a
  /// reader may go on from the word reached rather than from the ayah's start.
  bool _knownFromBefore(CheckerEvent event) {
    if (_rounds == 0 || !omissionKinds.contains(event.errorClass)) return false;
    return _recitedBefore.putIfAbsent(event.id, () {
      final token = quran.tokenFor(event.location, passage);
      if (token == null) return false;
      final word = (ayah: event.location.ayah, token: token);
      final start = _roundStart;
      return _before.contains(word) &&
          (start == null || _compare(word, start) < 0);
    });
  }

  /// A mistake of the ayah listened to is corrected once its place is recited
  /// again and read past. Said wrong again, it has an event of its own.
  void _settleRelearnt(({int ayah, int token}) begin) {
    final word = _word!;
    final at = (ayah: currentAyah!, token: currentToken!);
    final ended = word.ayah == passage.toAyah &&
        word.word >= quran.wordCount(passage.surah, passage.toAyah);
    for (final MapEntry(key: id, value: place) in _relearnt.entries.toList()) {
      if (_compare(begin, place) <= 0) _repeated.add(id);
      if (!_repeated.contains(id) ||
          _compare(at, place) < 0 ||
          !(at.ayah > place.ayah || at.token >= place.token + 2 || ended)) {
        continue;
      }
      _relearnt.remove(id);
      final old = errors.remove(id);
      _doubts.remove(id);
      _owed.remove(id);
      _omitted.remove(id);
      _skipped.remove(id);
      _skipEnds.remove(id);
      _doubtAlerted.removeWhere(
        (m) => m.ayah == place.ayah && m.token == place.token,
      );
      if (old != null &&
          !errors.values.any((m) => m.ayah == old.ayah && m.token == old.token)) {
        corrected[id] = old;
      }
      revision++;
    }
    _syncRevealed();
  }

  /// Goes on past a held mistake, which stays counted.
  void release() {
    if (_held == null) return;
    _held = null;
    _shownBefore = const {};
    revision++;
  }

  void _updateHold(TilawaEvent event) {
    final held = _held;
    final at = event is CheckerEvent ? _openAt(event.id) : null;
    if (held == null) {
      if (at == null || !_asked.add((event as CheckerEvent).id)) return;
      _held = at;
      _shownBefore = _revealed;
      _wentBack = false;
      revision++;
    } else if (event is CheckerEvent) {
      final ids = {...errors.keys, ..._doubts.keys, ..._owed.keys};
      if (!ids.any((id) => _openAt(id) == held)) return release();
      // Said wrong again.
      if (at == held && _asked.add(event.id)) _wentBack = false;
    } else if (event is PositionEvent) {
      if ((currentAyah, currentToken) case (final ayah?, final token?)) {
        if (_compare((ayah: ayah, token: token), held) <= 0) {
          _wentBack = true;
        } else if (_wentBack && (ayah > held.ayah || token >= held.token + 2)) {
          // Said again and read on from, with no new mistake there: the engine
          // does not always withdraw the first one. A certain one stays
          // counted, a possible one is settled.
          for (final id in {..._doubts.keys, ..._owed.keys}) {
            if (errors.containsKey(id) || _openAt(id) != held) continue;
            _saidAgain.add(id);
            _doubts.remove(id);
            _owed.remove(id);
            _omitted.remove(id);
          }
          _syncRevealed();
          release();
        }
      }
    }
  }

  /// Takes out a mistake the reader says was not made, and returns what puts
  /// it back. What the engine noticed beside the same word goes with it.
  void Function() dismiss(({int ayah, int token, String kind}) mistake) {
    final undo = <void Function()>[];
    void take<T>(Map<String, T> from, String id) {
      final old = from.remove(id);
      if (old != null) undo.add(() => from[id] = old);
    }

    final note = pronunciationLabels.containsKey(mistake.kind);
    for (final id in {...errors.keys, ..._doubts.keys}) {
      final m = errors[id] ?? _doubts[id]!;
      final near = (m.token - mistake.token).abs();
      if (m.ayah != mistake.ayah ||
          pronunciationLabels.containsKey(m.kind) != note ||
          near > (errors.containsKey(id) ? 0 : 1)) {
        continue;
      }
      take(errors, id);
      take(_doubts, id);
      take(_owed, id);
      take(_omitted, id);
      take(_skipped, id);
    }
    _syncRevealed();
    revision++;
    return () {
      for (final put in undo) {
        put();
      }
      _syncRevealed();
      revision++;
    };
  }

  /// Returns true once for each confirmed, safely mapped mistake, unless it
  /// alerted before as a word left out.
  bool apply(TilawaEvent event) {
    if (event is CheckerEvent &&
        (_saidAgain.contains(event.id) || _knownFromBefore(event))) {
      return false;
    }
    final mistaken = _judge(event);
    if (stopAtMistakes) _updateHold(event);
    return mistaken;
  }

  bool _judge(TilawaEvent event) {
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
      if (_rounds > 0) {
        final from = (
          ayah: begin.ayah,
          token: quran.tokenFor(begin, passage) ?? currentToken!,
        );
        _roundStart ??= from;
        _settleRelearnt(from);
      }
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
        if (token != null &&
            event.state == 'suspected' &&
            event.due &&
            !_isOptional(event)) {
          final ref = (ayah: event.location.ayah, token: token);
          if (_owed[event.id] != ref) revision++;
          _owed[event.id] = ref;
        } else if (_owed.remove(event.id) != null) {
          revision++;
        }
        _syncRevealed();
      }
      _judgeDoubt(event);
      if (event.state == 'resolved' || event.state == 'uncertain') {
        final old = errors.remove(event.id);
        if (old != null) {
          revision++;
          if (event.state == 'resolved') {
            corrected[event.id] = old;
            // Corrected, so the same mistake made again alerts again.
            _alerted.remove(old);
            _doubtAlerted.remove(old);
          }
        }
      }
      if (event.state != 'confirmed' ||
          event.confidence < minMistakeConfidence ||
          !(tajweed && pronunciationLabels.containsKey(event.errorClass)) &&
              !memorizationKinds.contains(event.errorClass) ||
          _isOpening(event) ||
          _isOptional(event) ||
          _isJoined(event))
        return false;
      final word = event.location;
      final token = quran.tokenFor(word, passage);
      if (token == null) return false;
      final mistake = (ayah: word.ayah, token: token, kind: event.errorClass);
      if (errors[event.id] != mistake) revision++;
      corrected.remove(event.id);
      if (_rounds > 0) {
        corrected.removeWhere(
          (_, m) => m.ayah == mistake.ayah && m.token == mistake.token,
        );
      }
      errors[event.id] = mistake;
      if (!_alerted.add(mistake)) return false;
      _lastAlert = mistake;
      return !_owedAlerted.contains(event.id);
    }
    return false;
  }
}

/// Measured on 57 ordinary readers and on a professional reciter, whole and
/// with known mistakes: .65 confirms more wrong words than .7 (144 against 130
/// of 246, and 48 against 45 of 91) with no more false alerts. At .6 a few
/// more false ones came up.
const minMistakeConfidence = .65;

/// Weighted edits per phoneme between what was heard and the tracked place.
const maxPositionCost = .25;

/// The isti'adha and basmala as the engine writes them, without vowels.
const _opening = 'ءعذبلهمنشيطنرجمبسملهرحمنرحم';
final _vowels = RegExp('[aiuAUI|~]');

const omissionKinds = {'omitted_word', 'skipped_passage'};
const memorizationKinds = {'wrong_word', 'added_word', ...omissionKinds};

/// Tilawa's `madd_natural` is an obligatory long madd (muttasil or lazim) held
/// no longer than the reader's natural madd. It does not judge the natural madd.
const pronunciationLabels = {
  'short_vowel': 'حركة تحتاج مراجعة',
  'madd_natural': 'مد متصل أو لازم قُصِر',
};
