import 'dart:convert';

import 'tasmee_quran.dart';

typedef WeakAyah = ({int surah, int ayah});
typedef SavedMistake = ({int ayah, int token, String kind});

/// One record of `tasmee_sessions_v1`.
class TasmeeSession {
  TasmeeSession._(Map<String, dynamic> json)
    : date = DateTime.parse(json['date'] as String).toLocal(),
      seconds = json['seconds'] as int? ?? 0,
      surah = json['surah'] as int,
      first = json['first'] as int? ?? 1,
      last = json['last'] as int? ?? 1,
      words = json['revealed'] as int? ?? 0,
      total = json['total'] as int?,
      lag = json['lag'] as int? ?? 0,
      clean = (json['clean'] as List? ?? const []).cast<int>().toList(),
      errors = _mistakes(json['errors']),
      notes = _mistakes(json['notes']),
      corrected = _mistakes(json['corrected']);

  /// Null for a damaged record, so that it cannot close the whole screen.
  static TasmeeSession? tryParse(String entry) {
    try {
      final session = TasmeeSession._(
        jsonDecode(entry) as Map<String, dynamic>,
      );
      return session.surah >= 1 && session.surah <= 114 ? session : null;
    } catch (_) {
      return null;
    }
  }

  static List<SavedMistake> _mistakes(Object? list) => [
    for (final m in (list as List? ?? const []).cast<Map<String, dynamic>>())
      (
        ayah: m['ayah'] as int,
        token: m['token'] as int,
        kind: m['kind'] as String,
      ),
  ];

  final DateTime date;
  final int seconds, surah, first, last, words;

  /// Words of the passage. Sessions saved before Build 265 have none.
  final int? total;

  /// The most seconds that following fell behind the voice.
  final int lag;

  /// Ayahs recited whole from memory without a mistake, since Build 262.
  final List<int> clean;
  final List<SavedMistake> errors, notes, corrected;
}

/// Ayahs whose most recent evidence in the saved sessions is a memorization
/// mistake. [entries] are the `tasmee_sessions_v1` records, newest first.
///
/// An ayah leaves the list once it is recited whole from memory without a
/// mistake. Sessions saved before Build 262 have no `clean` field, so they can
/// add an ayah but never clear one.
List<WeakAyah> weakAyahs(List<String> entries) {
  final seen = <WeakAyah>{};
  final weak = <WeakAyah>[];
  for (final session in entries.map(TasmeeSession.tryParse).nonNulls) {
    for (final error in session.errors) {
      final ref = (surah: session.surah, ayah: error.ayah);
      if (seen.add(ref)) weak.add(ref);
    }
    for (final ayah in session.clean) {
      seen.add((surah: session.surah, ayah: ayah));
    }
  }
  return weak;
}

/// The weak ayahs are kept apart from the sessions: neither deleting a session
/// nor the limit on their number forgets an ayah that still needs review.
const weakKey = 'tasmee_weak_v1';

List<WeakAyah> decodeWeak(List<String> entries) => [
  for (final entry in entries)
    if (entry.split(':') case [final s, final a])
      if ((int.tryParse(s), int.tryParse(a)) case (final surah?, final ayah?))
        (surah: surah, ayah: ayah),
];

List<String> encodeWeak(List<WeakAyah> weak) => [
  for (final ref in weak) '${ref.surah}:${ref.ayah}',
];

/// [weak] after a session: its mistakes first, without what it recited clean.
List<WeakAyah> reviewedWeak(
  List<WeakAyah> weak,
  int surah, {
  required Iterable<int> mistaken,
  required Iterable<int> clean,
}) {
  final added = [
    for (final ayah in mistaken.toSet()) (surah: surah, ayah: ayah),
  ];
  final gone = {...added, for (final ayah in clean) (surah: surah, ayah: ayah)};
  return [...added, ...weak.where((ref) => !gone.contains(ref))];
}

/// The words mistaken in earlier sessions of [surah], in the ayahs that still
/// need review. What came before an ayah was last recited clean is forgotten.
Set<({int ayah, int token})> pastMistakes(
  List<String> entries,
  List<WeakAyah> weak,
  int surah,
) {
  final open = {
    for (final ref in weak)
      if (ref.surah == surah) ref.ayah,
  };
  final words = <({int ayah, int token})>{};
  for (final session in entries.map(TasmeeSession.tryParse).nonNulls) {
    if (session.surah != surah) continue;
    for (final error in session.errors) {
      if (open.contains(error.ayah)) {
        words.add((ayah: error.ayah, token: error.token));
      }
    }
    open.removeAll(session.clean);
  }
  return words;
}

/// The mistaken ayahs as ranges of neighbours, so that practising them does
/// not ask for the correct ayahs between them.
List<(int, int)> mistakeRanges(Iterable<int> ayahs) {
  final ranges = <(int, int)>[];
  for (final ayah in ayahs.toSet().toList()..sort()) {
    if (ranges.isNotEmpty && ranges.last.$2 == ayah - 1) {
      ranges.last = (ranges.last.$1, ayah);
    } else {
      ranges.add((ayah, ayah));
    }
  }
  return ranges;
}

/// The date of the latest saved session of each surah.
Map<int, DateTime> lastSessions(List<String> entries) {
  final dates = <int, DateTime>{};
  for (final session in entries.map(TasmeeSession.tryParse).nonNulls) {
    dates.putIfAbsent(session.surah, () => session.date);
  }
  return dates;
}

/// The [TasmeeResult.score] of several surahs recited in one session.
int? scoreOf(Iterable<TasmeeProgress> surahs) {
  var mistaken = 0, total = 0;
  for (final progress in surahs) {
    final wrong = progress._mistaken;
    mistaken += wrong.length;
    total +=
        progress.revealed.length +
        wrong.where((word) => !progress.revealed.contains(word)).length;
  }
  return total == 0 ? null : (total - mistaken) * 100 ~/ total;
}

extension TasmeeResult on TasmeeProgress {
  Set<({int ayah, int token})> get _mistaken => {
    for (final MapEntry(key: id, value: m) in errors.entries)
      if (!pronunciationLabels.containsKey(m.kind)) ...{
        (ayah: m.ayah, token: m.token),
        // A skipped passage is as many mistakes as the words it leaves out.
        ...skippedWords(id),
      },
  };

  /// Share of the followed words without a memorization mistake, 0–100, or
  /// null when the engine followed nothing. Rounded down: 100 means no mistake.
  /// It says nothing of how much of the passage was recited: see [followed].
  int? get score => scoreOf([this]);

  /// Every ayah with a memorization mistake, all those of a skip included.
  Set<int> get mistakenAyahs => {for (final word in _mistaken) word.ayah};

  int get _firstCounted =>
      TasmeeQuran.basmalaIsOptional(passage) ? 2 : passage.fromAyah;

  /// Words of the passage, without an optional basmala.
  int get total {
    var words = 0;
    for (var ayah = _firstCounted; ayah <= passage.toAyah; ayah++) {
      words += quran.wordCount(passage.surah, ayah);
    }
    return words;
  }

  /// Those of them the engine followed.
  int get followed =>
      revealed.where((word) => word.ayah >= _firstCounted).length;

  bool get isComplete => followed >= total;

  int? get _lastToken => quran.tokenFor((
    surah: passage.surah,
    ayah: passage.toAyah,
    word: quran.wordCount(passage.surah, passage.toAyah),
  ), passage);

  /// Whether the last word of the passage was followed, whatever came before.
  bool get reachedEnd {
    final last = _lastToken;
    return last != null &&
        revealed.contains((ayah: passage.toAyah, token: last));
  }

  /// Whether the reader is still at that word, and has not gone back.
  bool get isAtEnd =>
      reachedEnd &&
      currentAyah == passage.toAyah &&
      currentToken == _lastToken;

  /// Ayahs followed to the last word without a memorization mistake.
  List<int> get cleanAyahs {
    final mistaken = mistakenAyahs;
    return [
      for (var ayah = passage.fromAyah; ayah <= passage.toAyah; ayah++)
        if (!mistaken.contains(ayah) && _whole(ayah)) ayah,
    ];
  }

  bool _whole(int ayah) {
    final verse = quran.verse(passage.surah, ayah);
    return verse.verified &&
        (verse.mapping ?? List.generate(verse.tokens.length, (i) => i)).every(
          (token) => revealed.contains((ayah: ayah, token: token)),
        );
  }
}

String ayahCountLabel(int count) => switch (count) {
  1 => 'آية واحدة',
  2 => 'آيتان',
  _ when count % 100 >= 3 && count % 100 <= 10 => '$count آيات',
  _ => '$count آية',
};

String mistakeCountLabel(int count) => switch (count) {
  0 => 'لا أخطاء',
  1 => 'خطأ واحد',
  2 => 'خطآن',
  _ when count % 100 >= 3 && count % 100 <= 10 => '$count أخطاء',
  _ => '$count خطأ',
};

String durationLabel(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
