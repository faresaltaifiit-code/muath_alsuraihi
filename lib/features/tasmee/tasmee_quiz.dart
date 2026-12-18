import 'dart:math' as math;

import '../mushaf/data/mushaf_catalog.dart';
import 'tasmee_quran.dart';
import 'tasmee_review.dart';

/// How a question is asked.
enum QuizKind {
  /// An ayah shows, and the reader recites what follows it.
  recite,

  /// An ayah shows, and the reader picks the one after it.
  next,

  /// An ayah shows, and the reader picks its surah.
  surah,
}

class QuizQuestion {
  const QuizQuestion({
    required this.kind,
    required this.shown,
    required this.last,
    this.options = const [],
    this.answer = 0,
  });
  final QuizKind kind;
  final WeakAyah shown;

  /// The last ayah to recite after the one shown.
  final int last;

  /// The ayahs to choose from, or for [QuizKind.surah] the first of each surah.
  final List<WeakAyah> options;
  final int answer;

  /// The ayah to review when the question is missed.
  int get asked => kind == QuizKind.surah ? shown.ayah : shown.ayah + 1;
}

/// The ayahs the reader has recited from memory, rightly or not.
Set<WeakAyah> recitedAyahs(List<String> entries, List<WeakAyah> weak) => {
  ...weak,
  for (final session in entries.map(TasmeeSession.tryParse).nonNulls) ...[
    for (final ayah in session.clean) (surah: session.surah, ayah: ayah),
    for (final m in session.errors) (surah: session.surah, ayah: m.ayah),
  ],
};

/// The ayahs of a juz, in order.
String juzCountLabel(int count) => switch (count) {
  1 => 'جزء واحد',
  2 => 'جزآن',
  <= 10 => '$count أجزاء',
  _ => '$count جزءًا',
};

/// «الجزء 4», «الأجزاء 1 إلى 3، 7» or the whole Quran.
String juzSetLabel(Set<int> juzs) {
  if (juzs.length == 1) return 'الجزء ${juzs.single}';
  if (juzs.length == 30) return 'القرآن كاملًا';
  final sorted = juzs.toList()..sort();
  final runs = <String>[];
  for (var i = 0; i < sorted.length;) {
    var end = i;
    while (end + 1 < sorted.length && sorted[end + 1] == sorted[end] + 1) {
      end++;
    }
    if (end - i >= 2) {
      runs.add('${sorted[i]} إلى ${sorted[end]}');
    } else {
      runs.addAll([for (var k = i; k <= end; k++) '${sorted[k]}']);
    }
    i = end + 1;
  }
  return '${juzs.length == 2 ? 'الجزآن' : 'الأجزاء'} ${runs.join('، ')}';
}

List<WeakAyah> juzAyahs(TasmeeQuran quran, int juz) {
  final (surah, ayah) = mushafJuzStarts[juz - 1];
  final end = juz == 30 ? (115, 1) : mushafJuzStarts[juz];
  return [
    for (var s = surah; s <= math.min(end.$1, 114); s++)
      for (
        var a = s == surah ? ayah : 1;
        a <= quran.verseCount(s) && (s < end.$1 || a < end.$2);
        a++
      )
        (surah: s, ayah: a),
  ];
}

/// Makes the questions of a quiz. Only whole, unaltered ayahs are ever shown.
class QuizMaker {
  QuizMaker(this.quran, [math.Random? random])
    : _random = random ?? math.Random() {
    for (var s = 1; s <= 114; s++) {
      for (var a = 1; a <= quran.verseCount(s); a++) {
        final key = _letters(ayahText(quran, s, a));
        _times[key] = (_times[key] ?? 0) + 1;
      }
    }
  }

  /// More than this many words is enough for one answer.
  static const _enoughWords = 12;

  final TasmeeQuran quran;
  final math.Random _random;
  final _times = <String, int>{};

  static final _notLetter = RegExp('[^ء-غف-يٱ]');
  static String _letters(String text) => text.replaceAll(_notLetter, '');

  /// An ayah that occurs more than once has more than one right answer.
  bool _unique(WeakAyah ref) =>
      _times[_letters(ayahText(quran, ref.surah, ref.ayah))] == 1;

  /// How an ayah opens: two answers that look alike are not offered together.
  String _opening(WeakAyah ref) => ayahText(
    quran,
    ref.surah,
    ref.ayah,
  ).split(' ').map(_letters).where((w) => w.isNotEmpty).take(4).join(' ');

  bool _canAsk(QuizKind kind, WeakAyah ref, Set<WeakAyah> scope) {
    if (ref.ayah < 1 || ref.ayah > quran.verseCount(ref.surah)) return false;
    if (kind == QuizKind.surah) {
      return ref != (surah: 1, ayah: 1) && scope.contains(ref) && _unique(ref);
    }
    final next = (surah: ref.surah, ayah: ref.ayah + 1);
    return scope.contains(next) &&
        next.ayah <= quran.verseCount(ref.surah) &&
        (kind != QuizKind.recite ||
            quran.verse(next.surah, next.ayah).verified) &&
        _unique(ref);
  }

  /// The ayahs that can be shown: the one before each ayah of [known].
  List<WeakAyah> _askable(QuizKind kind, Set<WeakAyah> known) => {
    for (final ref in known)
      kind == QuizKind.surah ? ref : (surah: ref.surah, ayah: ref.ayah - 1),
  }.where((ref) => _canAsk(kind, ref, known)).toList();

  /// How many different questions [scope] has.
  int available(QuizKind kind, Iterable<WeakAyah> scope) =>
      _askable(kind, scope.toSet()).length;

  /// Up to [count] questions on [scope]. Up to half of them are on the ayahs
  /// of [first], which the reader missed before.
  List<QuizQuestion> make(
    QuizKind kind,
    Iterable<WeakAyah> scope,
    int count, {
    Iterable<WeakAyah> first = const [],
  }) {
    final known = scope.toSet();
    final shown = _askable(kind, known)..shuffle(_random);
    final missed = {
      for (final ref in first)
        kind == QuizKind.surah ? ref : (surah: ref.surah, ayah: ref.ayah - 1),
    };
    final chosen = <WeakAyah>{
      ...shown.where(missed.contains).take((count + 1) ~/ 2),
    };
    for (final ref in shown) {
      if (chosen.length >= count) break;
      chosen.add(ref);
    }
    return [
      for (final ref in chosen.toList()..shuffle(_random))
        _question(kind, ref, known),
    ];
  }

  QuizQuestion _question(QuizKind kind, WeakAyah ref, Set<WeakAyah> scope) {
    switch (kind) {
      case QuizKind.recite:
        final next = ref.ayah + 1, after = ref.ayah + 2;
        final more =
            scope.contains((surah: ref.surah, ayah: after)) &&
            after <= quran.verseCount(ref.surah) &&
            quran.verse(ref.surah, after).verified &&
            quran.wordCount(ref.surah, next) <= _enoughWords &&
            quran.wordCount(ref.surah, after) <= _enoughWords;
        return QuizQuestion(kind: kind, shown: ref, last: more ? after : next);
      case QuizKind.next:
        final right = (surah: ref.surah, ayah: ref.ayah + 1);
        final openings = {_opening(ref), _opening(right)};
        final others = <WeakAyah>[];
        // The nearest ayahs are the hardest to tell from the right one.
        for (final reach in [8, 300]) {
          final near = [
            for (
              var a = math.max(1, ref.ayah - reach);
              a <= math.min(quran.verseCount(ref.surah), ref.ayah + reach);
              a++
            )
              (surah: ref.surah, ayah: a),
          ]..shuffle(_random);
          _fill(others, near, openings);
        }
        for (var by = 1; others.length < 3; by++) {
          for (final s in [ref.surah - by, ref.surah + by]) {
            if (s < 1 || s > 114) continue;
            _fill(
              others,
              [
                for (var a = 1; a <= quran.verseCount(s); a++)
                  (surah: s, ayah: a),
              ]..shuffle(_random),
              openings,
            );
          }
        }
        return _choice(kind, ref, right, others);
      case QuizKind.surah:
        final others = {
          for (final other in scope)
            if (other.surah != ref.surah) other.surah,
        }.toList()..shuffle(_random);
        for (var by = 1; others.length < 3; by++) {
          for (final s in [ref.surah - by, ref.surah + by]) {
            if (s >= 1 && s <= 114 && !others.contains(s)) others.add(s);
          }
        }
        return _choice(
          kind,
          ref,
          (surah: ref.surah, ayah: 1),
          [for (final s in others.take(3)) (surah: s, ayah: 1)],
        );
    }
  }

  void _fill(
    List<WeakAyah> others,
    Iterable<WeakAyah> from,
    Set<String> openings,
  ) {
    for (final ref in from) {
      if (others.length == 3) return;
      if (openings.add(_opening(ref))) others.add(ref);
    }
  }

  QuizQuestion _choice(
    QuizKind kind,
    WeakAyah shown,
    WeakAyah right,
    List<WeakAyah> others,
  ) {
    final options = [right, ...others]..shuffle(_random);
    return QuizQuestion(
      kind: kind,
      shown: shown,
      last: shown.ayah,
      options: options,
      answer: options.indexOf(right),
    );
  }
}

/// What a recited answer came to.
enum QuizOutcome { right, review, unheard }

extension QuizJudgement on TasmeeProgress {
  /// Whether the end was reached, or nearly every word followed.
  bool get recitedWhole => reachedEnd || followed * 10 >= total * 9;

  /// Right when recited whole, without a certain mistake or a word left out. A doubt is shown, and never counted.
  QuizOutcome get outcome {
    if (score == null) return QuizOutcome.unheard;
    return recitedWhole && mistakenAyahs.isEmpty && owed.isEmpty
        ? QuizOutcome.right
        : QuizOutcome.review;
  }
}
