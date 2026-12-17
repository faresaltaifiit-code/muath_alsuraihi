import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quiz.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_review.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

void main() {
  late TasmeeQuran quran;
  late QuizMaker maker;
  setUpAll(() {
    quran = TasmeeQuran(
      File('assets/data/quran-uthmani.txt').readAsBytesSync(),
      File('assets/data/tasmee-word-index.json').readAsStringSync(),
    );
    maker = QuizMaker(quran, Random(7));
  });
  List<WeakAyah> surah(int s) => [
    for (var a = 1; a <= quran.verseCount(s); a++) (surah: s, ayah: a),
  ];

  test('the juz cover the Quran once, and open where they should', () {
    final all = [for (var j = 1; j <= 30; j++) ...juzAyahs(quran, j)];
    expect(all, hasLength(6236));
    expect(all.toSet(), hasLength(6236));
    expect(juzAyahs(quran, 2).first, (surah: 2, ayah: 142));
    expect(juzAyahs(quran, 1).last, (surah: 2, ayah: 141));
    expect(juzAyahs(quran, 30).last, (surah: 114, ayah: 6));
  });

  test('every kind asks distinct questions inside its scope', () {
    for (var juz = 1; juz <= 30; juz++) {
      final scope = juzAyahs(quran, juz).toSet();
      for (final kind in QuizKind.values) {
        final quiz = maker.make(kind, scope, 20);
        expect(quiz, hasLength(20), reason: 'juz $juz $kind');
        expect(quiz.map((q) => q.shown).toSet(), hasLength(20));
        for (final q in quiz) {
          expect(scope, contains((surah: q.shown.surah, ayah: q.asked)));
          if (kind == QuizKind.recite) {
            expect(q.last - q.shown.ayah, inInclusiveRange(1, 2));
            expect(scope, contains((surah: q.shown.surah, ayah: q.last)));
            continue;
          }
          expect(q.options, hasLength(4));
          final right = q.options[q.answer];
          expect(right.surah, q.shown.surah);
          if (kind == QuizKind.surah) {
            expect(q.options.map((o) => o.surah).toSet(), hasLength(4));
          } else {
            expect(right.ayah, q.shown.ayah + 1);
            expect(
              q.options.map((o) => ayahText(quran, o.surah, o.ayah)).toSet(),
              hasLength(4),
            );
          }
        }
      }
    }
  });

  test('an ayah with more than one answer is never asked', () {
    // «Which of your Lord's favours» comes 31 times in Ar-Rahman.
    final shown = {
      for (final kind in QuizKind.values)
        for (final q in maker.make(kind, surah(55), 78)) q.shown.ayah,
    };
    expect(shown, isNot(contains(13)));
    expect(shown, isNot(contains(16)));
    expect(shown, contains(27));
  });

  test('a short surah still has four answers, and few questions', () {
    final quiz = maker.make(QuizKind.next, surah(108), 10);
    expect(quiz, hasLength(2));
    expect(quiz.first.options, hasLength(4));
    expect(maker.make(QuizKind.next, const [], 5), isEmpty);
    expect(maker.make(QuizKind.next, [(surah: 2, ayah: 1)], 5), isEmpty);
  });

  test('missed ayahs come first, up to half the questions', () {
    final missed = [for (final a in surah(67).skip(10).take(8)) a];
    final quiz = maker.make(QuizKind.recite, surah(67), 10, first: missed);
    final asked = quiz.where(
      (q) => missed.contains((surah: 67, ayah: q.asked)),
    );
    expect(asked.length, greaterThanOrEqualTo(5));
    expect(quiz, hasLength(10));
  });

  test('what was recited is known from the sessions', () {
    final entry = jsonEncode({
      'date': '2026-12-16T10:00:00',
      'surah': 67,
      'clean': [1, 2],
      'errors': [
        {'ayah': 4, 'token': 0, 'kind': 'wrong_word'},
      ],
    });
    expect(recitedAyahs([entry, 'damaged'], [(surah: 2, ayah: 5)]), {
      (surah: 2, ayah: 5),
      (surah: 67, ayah: 1),
      (surah: 67, ayah: 2),
      (surah: 67, ayah: 4),
    });
  });

  test('a recited answer is right, to review, or unheard', () {
    TasmeeProgress reach(int word) =>
        TasmeeProgress(quran, const Passage(surah: 112, fromAyah: 2, toAyah: 2))
          ..apply(
            TilawaEvent.parse(
              jsonEncode({
                'type': 'position',
                'timeMs': 20,
                'state': 'locked',
                'referenceVersion': 'ref-v3',
                'observed': [
                  {
                    'word': {'surah': 112, 'ayah': 2, 'word': word},
                    'span': {
                      'start': {'surah': 112, 'ayah': 2, 'word': 1},
                      'end': {'surah': 112, 'ayah': 2, 'word': word},
                    },
                    'confidence': .95,
                    'cost': 0,
                    'per': 0,
                  },
                ],
              }),
            ),
          );
    expect(reach(2).outcome, QuizOutcome.right);
    expect(reach(1).outcome, QuizOutcome.review);
    expect(
      TasmeeProgress(
        quran,
        const Passage(surah: 112, fromAyah: 2, toAyah: 2),
      ).outcome,
      QuizOutcome.unheard,
    );
    final wrong = reach(2)
      ..apply(
        TilawaEvent.parse(
          jsonEncode({
            'type': 'checker',
            'state': 'confirmed',
            'id': 'm',
            'timeMs': 30,
            'confidence': .95,
            'errorClass': 'wrong_word',
            'location': {'surah': 112, 'ayah': 2, 'word': 1},
          }),
        ),
      );
    expect(wrong.outcome, QuizOutcome.review);
    wrong.dismiss(wrong.errors.values.single);
    expect(wrong.outcome, QuizOutcome.right);
  });

  test('several ajza are named and asked together', () {
    expect(juzSetLabel({4}), 'الجزء 4');
    expect(juzSetLabel({30, 2}), 'الجزآن 2، 30');
    expect(juzSetLabel({7, 3, 1, 2, 30}), 'الأجزاء 1 إلى 3، 7، 30');
    expect(juzSetLabel({for (var j = 1; j <= 30; j++) j}), 'القرآن كاملًا');
    final quran = TasmeeQuran(
      File('assets/data/quran-uthmani.txt').readAsBytesSync(),
      File('assets/data/tasmee-word-index.json').readAsStringSync(),
    );
    final scope = [...juzAyahs(quran, 1), ...juzAyahs(quran, 30)];
    final asked = QuizMaker(quran, Random(1)).make(QuizKind.next, scope, 20);
    expect(asked, hasLength(20));
    expect(asked.map((q) => q.shown.surah).every((s) => s <= 2 || s >= 78), isTrue);
    expect(asked.any((q) => q.shown.surah <= 2) && asked.any((q) => q.shown.surah >= 78), isTrue);
    expect({for (var j = 1; j <= 30; j++) ...juzAyahs(quran, j)}, hasLength(6236));
  });
}
