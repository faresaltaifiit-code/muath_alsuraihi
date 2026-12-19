import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_review.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

void main() {
  final text = File('assets/data/quran-uthmani.txt').readAsBytesSync();
  final index = File('assets/data/tasmee-word-index.json').readAsStringSync();
  final quran = TasmeeQuran(text, index);

  test(
    'all 6236 ayahs preserve the original text and have ordered word positions',
    () {
      var count = 0;
      for (final line in const LineSplitter().convert(utf8.decode(text))) {
        if (!RegExp(r'^\d+\|').hasMatch(line)) continue;
        final fields = line.split('|');
        final surah = int.parse(fields[0]);
        final ayah = int.parse(fields[1]);
        final verse = quran.verse(surah, ayah);
        expect(verse.text, fields[2]);
        expect(verse.verified, isTrue, reason: '$surah:$ayah');
        final positions =
            verse.mapping ??
            List.generate(verse.tokens.length, (index) => index);
        expect(positions, orderedEquals(positions.toSet().toList()..sort()));
        expect(
          positions.every((index) => index >= 0 && index < verse.tokens.length),
          isTrue,
        );
        count++;
      }
      expect(count, 6236);
      expect(() => TasmeeQuran([...text, 32], index), throwsFormatException);
    },
  );

  test('Basmala and standalone stop signs do not shift Tilawa positions', () {
    for (final surah in [2, 95, 97]) {
      final passage = Passage(surah: surah, fromAyah: 1, toAyah: 1);
      expect(quran.tokenFor((surah: surah, ayah: 1, word: 1), passage), 4);
      expect(quran.tokenFor((surah: surah, ayah: 2, word: 1), passage), isNull);
    }
    const passage = Passage(surah: 2, fromAyah: 2, toAyah: 2);
    expect(quran.tokenFor((surah: 2, ayah: 2, word: 5), passage), 5);
    expect(quran.tokenFor((surah: 2, ayah: 2, word: 0), passage), isNull);
    expect(quran.tokenFor((surah: 2, ayah: 2, word: 100), passage), isNull);
  });

  test(
    'confirmed errors alert once, self-correction clears them and low confidence does not alert',
    () {
      final progress = TasmeeProgress(
        quran,
        const Passage(surah: 1, fromAyah: 1, toAyah: 2),
      );
      TilawaEvent checker(
        String state, {
        double confidence = .95,
        int ayah = 1,
      }) => TilawaEvent.parse(
        jsonEncode({
          'type': 'checker',
          'id': 'a',
          'timeMs': 12,
          'state': state,
          'confidence': confidence,
          'errorClass': 'wrong_word',
          'location': {'surah': 1, 'ayah': ayah, 'word': 2},
        }),
      );
      expect(progress.apply(checker('suspected')), isFalse);
      expect(progress.apply(checker('confirmed', confidence: .4)), isFalse);
      expect(progress.apply(checker('confirmed', ayah: 3)), isFalse);
      expect(progress.errors, isEmpty);
      expect(progress.apply(checker('confirmed')), isTrue);
      expect(progress.apply(checker('confirmed')), isFalse);
      expect(progress.errors.values.single.token, 1);
      progress.apply(checker('resolved'));
      expect(progress.errors, isEmpty);
      // The same mistake after its correction turns red, so it alerts again.
      expect(progress.apply(checker('confirmed')), isTrue);
      expect(progress.errors, isNotEmpty);
      expect(progress.takeNewDoubt(), isFalse);
      // A doubtful word alerts once, though it is never counted as a mistake.
      final unsure = TasmeeProgress(
        quran,
        const Passage(surah: 1, fromAyah: 1, toAyah: 2),
      );
      expect(unsure.apply(checker('uncertain')), isFalse);
      expect(unsure.takeNewDoubt(), isTrue);
      unsure.apply(checker('uncertain'));
      expect(unsure.takeNewDoubt(), isFalse);
      expect(unsure.errors, isEmpty);
      // Gold turning red alerts once more; wavering after that does not.
      expect(unsure.apply(checker('confirmed')), isTrue);
      expect(unsure.errors, isNotEmpty);
      unsure.apply(checker('uncertain'));
      expect(unsure.takeNewDoubt(), isFalse);
      expect(unsure.apply(checker('confirmed')), isFalse);
    },
  );

  test('going on after listening keeps what was recited and corrects it', () {
    const passage = Passage(surah: 67, fromAyah: 1, toAyah: 5);
    Map<String, int> at(int ayah, int word) =>
        {'surah': 67, 'ayah': ayah, 'word': word};
    TilawaEvent heard(int from, int first, int ayah, int word) =>
        TilawaEvent.parse(jsonEncode({
          'type': 'position',
          'timeMs': 10,
          'state': 'locked',
          'referenceVersion': 'ref-v3',
          'observed': [
            {
              'word': at(ayah, word),
              'span': {'start': at(from, first), 'end': at(ayah, word)},
              'confidence': .9,
              'cost': 0,
              'per': 0,
            },
          ],
        }));
    TilawaEvent mistake(String id, int ayah, int word,
            {String kind = 'wrong_word', String state = 'confirmed'}) =>
        TilawaEvent.parse(jsonEncode({
          'type': 'checker',
          'id': id,
          'timeMs': 20,
          'state': state,
          'confidence': .95,
          'errorClass': kind,
          'location': at(ayah, word),
        }));
    for (final stop in [false, true]) {
      TasmeeProgress mistaken() {
        final p = TasmeeProgress(quran, passage, stopAtMistakes: stop)
          ..apply(heard(1, 1, 3, 6));
        expect(p.apply(mistake('a', 2, 3)), isTrue);
        expect(p.apply(mistake('b', 3, 4)), isTrue);
        return p;
      }

      // Recited again from its start: corrected, and the other mistake stays.
      var p = mistaken();
      final before = p.revealed.length;
      p.continueFrom(3);
      expect(p.revealed, hasLength(before));
      expect(p.errors, hasLength(2));
      p.apply(heard(3, 1, 3, 8));
      expect([for (final m in p.errors.values) m.ayah], [2]);
      expect([for (final m in p.corrected.values) m.ayah], [3]);

      // The engine counts its events from the start again: no mix-up.
      expect(p.apply(mistake('a', 4, 2)), isTrue);
      expect([for (final m in p.errors.values) m.ayah], [2, 4]);

      // Said wrong again: it alerts again and is not shown as corrected.
      p = mistaken()..continueFrom(3);
      expect(p.apply(mistake('a', 3, 4)), isTrue);
      p.apply(heard(3, 1, 3, 8));
      expect([for (final m in p.errors.values) m.ayah], [2, 3]);
      expect(p.corrected, isEmpty);

      // Going on from the word reached: nothing is missing and nothing fixed.
      p = mistaken()..continueFrom(3);
      p.apply(heard(3, 7, 3, 9));
      expect(p.apply(mistake('a', 3, 1, kind: 'omitted_word')), isFalse);
      expect(p.revealed, contains((ayah: 3, token: 0)));
      expect([for (final m in p.errors.values) m.ayah], [2, 3]);
      expect(p.corrected, isEmpty);
      // A word left out after that still counts.
      expect(p.apply(mistake('c', 4, 2, kind: 'omitted_word')), isTrue);
    }

    // The last word of the passage has none after it to be read past.
    final end = TasmeeProgress(quran, const Passage(surah: 67, fromAyah: 1, toAyah: 1));
    final last = quran.wordCount(67, 1);
    end
      ..apply(heard(1, 1, 1, last))
      ..apply(mistake('a', 1, last))
      ..continueFrom(1)
      ..apply(heard(1, 1, 1, last));
    expect(end.errors, isEmpty);
    expect(end.corrected, hasLength(1));
  });

  test('only locked positions are revealed and withdrawn words go dark', () {
    final progress = TasmeeProgress(
      quran,
      const Passage(surah: 1, fromAyah: 1, toAyah: 2),
    );
    final word = {'surah': 1, 'ayah': 2, 'word': 2};
    TilawaEvent position(String state, {bool withdraw = false}) =>
        TilawaEvent.parse(
          jsonEncode({
            'type': 'position',
            'timeMs': 12,
            'state': state,
            'referenceVersion': 'ref-v3',
            'withdrawn': withdraw ? [word] : [],
            'observed': withdraw
                ? []
                : [
                    {
                      'word': word,
                      'span': {'start': word, 'end': word},
                      'confidence': .95,
                      'cost': 0,
                      'per': 0,
                    },
                  ],
          }),
        );
    progress.apply(position('ambiguous'));
    expect(progress.revealed, isEmpty);
    progress.apply(position('locked'));
    expect(progress.revealed, {(ayah: 2, token: 1)});
    progress.apply(position('lost', withdraw: true));
    expect(progress.revealed, isEmpty);
  });
  test(
    'aligned spans cross verses without revealing alternative locations',
    () {
      for (final surah in [1, 2, 112, 113, 114]) {
        final p = TasmeeProgress(
          quran,
          Passage(surah: surah, fromAyah: 1, toAyah: 2),
        );
        final v = quran.verse(surah, 1);
        final count = v.mapping?.length ?? v.tokens.length;
        final start = {'surah': surah, 'ayah': 1, 'word': count};
        final end = {'surah': surah, 'ayah': 2, 'word': 1};
        final alternative = {'surah': surah, 'ayah': 2, 'word': 2};
        final event = TilawaEvent.parse(
          jsonEncode({
            'type': 'position',
            'state': 'locked',
            'timeMs': 10,
            'referenceVersion': 'ref-v3',
            'observed': [
              for (final w in [end, alternative])
                {
                  'word': w,
                  'span': {'start': start, 'end': w},
                  'confidence': .95,
                  'cost': 0,
                  'per': 0,
                },
            ],
          }),
        );
        p.apply(event);
        p.apply(event);
        expect(p.revealed.length, 2);
        expect(p.revealed.any((r) => r.ayah == 1), isTrue);
      }
    },
  );
  test('a span across an omitted word never reveals that word', () {
    for (final kind in ['omitted_word', 'skipped_passage']) {
      final p = TasmeeProgress(
        quran,
        const Passage(surah: 1, fromAyah: 2, toAyah: 3),
      );
      Map<String, int> at(int word) => {'surah': 1, 'ayah': 2, 'word': word};
      final span = TilawaEvent.parse(
        jsonEncode({
          'type': 'position',
          'state': 'locked',
          'timeMs': 10,
          'referenceVersion': 'ref-v3',
          'observed': [
            {
              'word': at(3),
              'span': {'start': at(1), 'end': at(3)},
              'confidence': .95,
              'cost': 0,
              'per': 0,
            },
          ],
        }),
      );
      TilawaEvent omission(String state) => TilawaEvent.parse(
        jsonEncode({
          'type': 'checker',
          'state': state,
          'id': 'o',
          'timeMs': 20,
          'confidence': .95,
          'errorClass': kind,
          'location': at(2),
        }),
      );
      const first = (ayah: 2, token: 0);
      const second = (ayah: 2, token: 1);
      const third = (ayah: 2, token: 2);
      p.apply(span);
      expect(p.revealed, {first, second, third});
      expect(p.currentToken, 2);
      p.apply(omission('suspected'));
      expect(p.revealed, {first, third});
      expect(p.errors, isEmpty);
      expect(p.apply(omission('confirmed')), isTrue);
      p.apply(span);
      expect(p.revealed, {first, third});
      p.apply(omission('resolved'));
      expect(p.revealed, {first, second, third});
      expect(p.corrected, hasLength(1));
    }
  });
  test('pronunciation requires opt-in and tracks confirmed corrections', () {
    for (final enabled in [false, true]) {
      final p = TasmeeProgress(
        quran,
        const Passage(surah: 1, fromAyah: 1, toAyah: 2),
        tajweed: enabled,
      );
      TilawaEvent issue(String state) => TilawaEvent.parse(
        jsonEncode({
          'type': 'checker',
          'state': state,
          'id': 'p',
          'timeMs': 50,
          'confidence': .95,
          'errorClass': 'madd_natural',
          'location': {'surah': 1, 'ayah': 2, 'word': 1},
        }),
      );
      expect(p.apply(issue('confirmed')), enabled);
      expect(p.apply(issue('confirmed')), isFalse);
      p.apply(issue('resolved'));
      expect(p.errors, isEmpty);
      expect(p.corrected.length, enabled ? 1 : 0);
    }
  });

  TilawaEvent placed(
    int surah,
    (int, int) from,
    (int, int) to, {
    double confidence = .3,
    double cost = 0,
  }) {
    Map<String, int> at((int, int) w) => {
      'surah': surah,
      'ayah': w.$1,
      'word': w.$2,
    };
    return TilawaEvent.parse(
      jsonEncode({
        'type': 'position',
        'state': 'locked',
        'timeMs': 10,
        'referenceVersion': 'ref-v3',
        'observed': [
          {
            'word': at(to),
            'span': {'start': at(from), 'end': at(to)},
            'confidence': confidence,
            'cost': cost,
            'per': 0,
          },
        ],
      }),
    );
  }

  test('a place is judged by its fit, so short surahs are followed', () {
    // Al-Ikhlas as the engine reports it: an exact fit at low confidence.
    final p = TasmeeProgress(
      quran,
      const Passage(surah: 112, fromAyah: 1, toAyah: 4),
    );
    p.apply(placed(112, (1, 1), (2, 2), confidence: .32));
    expect(p.revealed, hasLength(6));
    // A poor fit proves nothing, however confident.
    p.apply(placed(112, (1, 1), (4, 5), confidence: .95, cost: .6));
    expect(p.revealed, hasLength(6));
  });

  test('a confirmed skipped ayah stays hidden until it is recited', () {
    final p = TasmeeProgress(
      quran,
      const Passage(surah: 67, fromAyah: 1, toAyah: 4),
    );
    TilawaEvent skip(String state) => TilawaEvent.parse(
      jsonEncode({
        'type': 'checker',
        'state': state,
        'id': 's',
        'timeMs': 20,
        'confidence': .9,
        'errorClass': 'skipped_passage',
        'location': {'surah': 67, 'ayah': 2, 'word': 1},
      }),
    );
    bool shows(int ayah) => p.revealed.any((w) => w.ayah == ayah);
    p.apply(placed(67, (1, 1), (3, 2)));
    expect(shows(2), isTrue);
    p.apply(skip('suspected'));
    p.apply(placed(67, (1, 1), (3, 5)));
    p.apply(skip('confirmed'));
    expect(shows(1), isTrue);
    expect(shows(2), isFalse);
    expect(p.revealed.where((w) => w.ayah == 3), hasLength(5));
    p.apply(skip('resolved'));
    expect(shows(2), isTrue);
  });

  test('a mistake is reported from the measured confidence up', () {
    for (final (confidence, reported) in [(.64, false), (.66, true)]) {
      final p = TasmeeProgress(
        quran,
        const Passage(surah: 1, fromAyah: 1, toAyah: 2),
      );
      expect(
        p.apply(
          TilawaEvent.parse(
            jsonEncode({
              'type': 'checker',
              'id': 'a',
              'timeMs': 12,
              'state': 'confirmed',
              'confidence': confidence,
              'errorClass': 'wrong_word',
              'location': {'surah': 1, 'ayah': 1, 'word': 2},
            }),
          ),
        ),
        reported,
      );
    }
  });

  test('every surah opens with the same basmala, except At-Tawbah', () {
    for (var surah = 1; surah <= 114; surah++) {
      final count = quran.basmalaTokens(surah, 1);
      expect(count, surah == 1 || surah == 9 ? 0 : 4, reason: '$surah');
      expect(quran.basmalaTokens(surah, 2), 0);
      if (count == 0) continue;
      final verse = quran.verse(surah, 1);
      expect(
        verse.text
            .substring(0, verse.tokens[3].end)
            .replaceFirst(RegExp('^ب[\u0650\u0651]+'), 'ب\u0650'),
        quran.verse(1, 1).text,
      );
    }
  });

  test('the basmala is free: said or left, it is no mistake', () {
    TilawaEvent mistake(int surah, int ayah, String kind, {String? heard}) =>
        TilawaEvent.parse(
          jsonEncode({
            'type': 'checker',
            'id': '$surah:$ayah $kind',
            'timeMs': 12,
            'state': 'confirmed',
            'confidence': .9,
            'errorClass': kind,
            if (heard != null) 'observed': heard,
            'location': {'surah': surah, 'ayah': ayah, 'word': 1},
          }),
        );
    TasmeeProgress reciting(int surah, int from, int to) => TasmeeProgress(
      quran,
      Passage(surah: surah, fromAyah: from, toAyah: to),
    );
    // As the engine reported correct recitations of these surahs.
    for (final (surah, heard) in [
      (94, 'بiسم'),
      (101, 'ءaعUذuبiلAه'),
      (103, 'بiلAهi'),
    ]) {
      final p = reciting(surah, 1, 3);
      expect(p.apply(mistake(surah, 1, 'wrong_word', heard: heard)), isFalse);
      expect(p.errors, isEmpty);
    }
    // Another first word is a mistake, and so is anything once followed.
    expect(
      reciting(
        103,
        1,
        3,
      ).apply(mistake(103, 1, 'wrong_word', heard: 'وaلفaجر')),
      isTrue,
    );
    final p = reciting(103, 1, 3)..apply(placed(103, (1, 1), (1, 1)));
    expect(p.apply(mistake(103, 2, 'wrong_word', heard: 'بiسم')), isTrue);

    // In Al-Fatihah it may be left, unless it is all that is recited.
    expect(reciting(1, 1, 7).apply(mistake(1, 1, 'skipped_passage')), isFalse);
    expect(reciting(1, 1, 7).apply(mistake(1, 2, 'skipped_passage')), isTrue);
    expect(reciting(1, 1, 1).apply(mistake(1, 1, 'omitted_word')), isTrue);
  });

  test('accuracy and completion are told apart', () {
    TilawaEvent skip(String state) => TilawaEvent.parse(
      jsonEncode({
        'type': 'checker',
        'state': state,
        'id': 's',
        'timeMs': 20,
        'confidence': .9,
        'errorClass': 'skipped_passage',
        'location': {'surah': 67, 'ayah': 2, 'word': 1},
      }),
    );
    final p = TasmeeProgress(
      quran,
      const Passage(surah: 67, fromAyah: 1, toAyah: 4),
    );
    final words = [for (var a = 1; a <= 4; a++) quran.wordCount(67, a)];
    expect(p.score, isNull);
    p.apply(placed(67, (1, 1), (1, words[0])));
    expect(p.score, 100);
    expect(p.followed, words[0]);
    expect(p.total, words.reduce((a, b) => a + b));
    expect(p.isComplete || p.reachedEnd, isFalse);

    // Leaving out an ayah costs its words, not a single one.
    p.apply(placed(67, (1, 1), (3, 2)));
    p.apply(skip('suspected'));
    p.apply(placed(67, (1, 1), (4, words[3])));
    p.apply(skip('confirmed'));
    final recited = words[0] + words[2] + words[3];
    expect(p.followed, recited);
    expect(p.score, recited * 100 ~/ (recited + words[1]));
    expect(p.reachedEnd, isTrue);
    expect(p.isComplete, isFalse);
    expect(p.cleanAyahs, [1, 3, 4]);
    p.apply(skip('resolved'));
    expect(p.score, 100);
    expect(p.isComplete, isTrue);

    // Al-Fatihah is complete with or without its basmala.
    final f = TasmeeProgress(
      quran,
      const Passage(surah: 1, fromAyah: 1, toAyah: 7),
    );
    f.apply(placed(1, (2, 1), (7, quran.wordCount(1, 7))));
    expect(f.total, 25);
    expect(f.isComplete, isTrue);
  });

  test('every ayah counts the words the engine can place', () {
    for (var surah = 1; surah <= 114; surah++) {
      for (var ayah = 1; ayah <= quran.verseCount(surah); ayah++) {
        final passage = Passage(surah: surah, fromAyah: ayah, toAyah: ayah);
        final tokens = {
          for (var word = 1; word <= quran.wordCount(surah, ayah); word++)
            quran.tokenFor((surah: surah, ayah: ayah, word: word), passage),
        };
        expect(tokens, hasLength(quran.wordCount(surah, ayah)));
        expect(tokens, isNot(contains(null)));
      }
    }
  });

  test('ayahs to review outlive the sessions', () {
    expect(mistakeRanges([9, 3, 4, 3, 12]), [(3, 4), (9, 9), (12, 12)]);
    final weak = decodeWeak(['2:5', 'x', '67:1', '2:']);
    expect(weak, [(surah: 2, ayah: 5), (surah: 67, ayah: 1)]);
    final next = reviewedWeak(weak, 67, mistaken: [4, 4], clean: [1, 2]);
    expect(encodeWeak(next), ['67:4', '2:5']);
    final old = jsonEncode({
      'date': '2026-12-14T10:00:00',
      'seconds': 12,
      'surah': 2,
      'first': 1,
      'last': 1,
      'revealed': 1,
      'errors': [
        {'ayah': 1, 'token': 4, 'kind': 'wrong_word'},
      ],
    });
    expect(weakAyahs(['{', old, '{"surah": 1}']), [(surah: 2, ayah: 1)]);
    expect(lastSessions(['{', old]).keys, [2]);
  });

  test('unconfirmed mistakes are shown apart and never counted', () {
    final p = TasmeeProgress(
      quran,
      const Passage(surah: 67, fromAyah: 1, toAyah: 2),
    );
    TilawaEvent check(
      String id,
      String state,
      int word, {
      String kind = 'wrong_word',
      double confidence = .8,
      String expected = 'kitab',
      String observed = 'qalam',
    }) => TilawaEvent.parse(
      jsonEncode({
        'type': 'checker',
        'state': state,
        'id': id,
        'timeMs': 20,
        'confidence': confidence,
        'errorClass': kind,
        'location': {'surah': 67, 'ayah': 1, 'word': word},
        'expected': expected,
        'observed': observed,
      }),
    );
    p.apply(placed(67, (1, 1), (1, quran.wordCount(67, 1))));
    expect(p.apply(check('a', 'suspected', 2)), isFalse);
    expect(p.doubts, isEmpty);
    expect(p.apply(check('a', 'uncertain', 2)), isFalse);
    expect(p.doubts, hasLength(1));
    expect(p.errors, isEmpty);
    expect(p.score, 100);
    // Not proof of a mistake, nor of an ayah known by heart.
    expect(p.mistakenAyahs, isEmpty);
    expect(p.cleanAyahs, isEmpty);
    p.apply(check('a', 'resolved', 2));
    expect(p.doubts, isEmpty);
    expect(p.cleanAyahs, [1]);

    // A word joined to the next instead of paused on is no mistake.
    p.apply(
      check('b', 'uncertain', 3, expected: 'رAفiعaه', observed: 'رAفiعaتuن'),
    );
    p.apply(check('c', 'uncertain', 3, kind: 'madd_natural'));
    expect(p.doubts, isEmpty);

    // A confirmed mistake at the place, or next to it, says it all.
    p.apply(check('d', 'uncertain', 5));
    expect(p.doubts, hasLength(1));
    p.apply(check('e', 'confirmed', 6, confidence: .95));
    expect(p.errors, hasLength(1));
    expect(p.doubts, isEmpty);
  });

  group('stopping at a mistake', () {
    TilawaEvent check(
      String id,
      String state,
      int word, {
      String kind = 'wrong_word',
      double confidence = .95,
      bool due = false,
    }) => TilawaEvent.parse(
      jsonEncode({
        'type': 'checker',
        'state': state,
        'due': due,
        'id': id,
        'timeMs': 20,
        'confidence': confidence,
        'errorClass': kind,
        'location': {'surah': 67, 'ayah': 1, 'word': word},
      }),
    );
    TasmeeProgress start({bool stop = true}) => TasmeeProgress(
      quran,
      const Passage(surah: 67, fromAyah: 1, toAyah: 2),
      stopAtMistakes: stop,
    )..apply(placed(67, (1, 1), (1, 4)));
    ({int ayah, int token}) at(int word) => (
      ayah: 1,
      token: quran.tokenFor((
        surah: 67,
        ayah: 1,
        word: word,
      ), const Passage(surah: 67, fromAyah: 1, toAyah: 2))!,
    );

    test('is off unless chosen', () {
      final p = start(stop: false);
      expect(p.apply(check('a', 'confirmed', 3)), isTrue);
      expect(p.held, isNull);
      p.apply(placed(67, (1, 1), (1, 6)));
      expect(p.shows(at(6)), isTrue);
    });

    test('hides what follows until the word is corrected', () {
      final p = start();
      expect(p.apply(check('a', 'confirmed', 3)), isTrue);
      expect(p.held, at(3));
      // Reading on shows nothing new, and hides nothing that showed.
      p.apply(placed(67, (1, 1), (1, 7)));
      expect(p.shows(at(4)), isTrue);
      expect(p.shows(at(6)), isFalse);
      p.apply(check('a', 'resolved', 3));
      expect(p.held, isNull);
      expect(p.shows(at(6)), isTrue);
    });

    test('goes on when the reader went back and read past it', () {
      final p = start();
      p.apply(check('a', 'confirmed', 3));
      p.apply(placed(67, (1, 2), (1, 3)));
      p.apply(check('b', 'confirmed', 3)); // Wrong again.
      p.apply(placed(67, (1, 3), (1, 5)));
      expect(p.held, at(3));
      p.apply(placed(67, (1, 2), (1, 3)));
      expect(p.held, at(3));
      p.apply(placed(67, (1, 3), (1, 5)));
      expect(p.held, isNull);
    });

    test('a word left out stops and alerts once, when it is read past', () {
      final p = start();
      TilawaEvent omitted(String state, {bool due = false}) =>
          check('o', state, 3, kind: 'omitted_word', due: due);
      p.apply(omitted('suspected'));
      expect((p.held, p.takeNewOmission()), (null, false));
      p.apply(omitted('suspected', due: true));
      expect((p.held, p.heldSurely), (at(3), false));
      expect((p.takeNewOmission(), p.takeNewOmission()), (true, false));
      expect(p.lastAlert?.token, at(3).token);
      p.release();
      // The engine makes up its mind much later: counted, with no new alert.
      p.apply(omitted('uncertain'));
      expect((p.held, p.takeNewDoubt()), (null, false));
      expect(p.apply(omitted('confirmed')), isFalse);
      expect(p.held, isNull);
      expect(p.errors, hasLength(1));
    });

    test('a possible mistake said again is settled, a certain one counts', () {
      for (final sure in [false, true]) {
        final p = start();
        p.apply(check('a', sure ? 'confirmed' : 'uncertain', 3));
        expect((p.held, p.heldSurely), (at(3), sure));
        p.apply(placed(67, (1, 2), (1, 3)));
        p.apply(placed(67, (1, 3), (1, 5)));
        expect(p.held, isNull);
        p.apply(check('a', 'confirmed', 3));
        expect(p.errors, hasLength(sure ? 1 : 0));
        expect(p.doubts, isEmpty);
      }
    });

    test('a mistake the reader did not make is taken out, and put back', () {
      final p = start(stop: false);
      p.apply(check('a', 'confirmed', 3, kind: 'omitted_word'));
      p.apply(check('b', 'uncertain', 2));
      p.apply(check('c', 'uncertain', 6));
      expect(p.revealed, isNot(contains(at(3))));
      final undo = p.dismiss(p.errors.values.single);
      expect(p.errors, isEmpty);
      expect(p.doubts.single.token, at(6).token);
      expect(p.revealed, contains(at(3)));
      expect(p.score, 100);
      undo();
      expect(p.errors, hasLength(1));
      expect(p.revealed, isNot(contains(at(3))));
      expect(p.score, lessThan(100));
    });

    test('a doubt stops too, and a stop can be skipped', () {
      final p = start();
      p.apply(check('d', 'uncertain', 2));
      expect((p.held, p.heldSurely), (at(2), false));
      p.release();
      p.apply(check('a', 'confirmed', 4));
      expect(p.held, at(4));
      p.release();
      expect(p.held, isNull);
      expect(p.errors, hasLength(1));
      p.apply(placed(67, (1, 1), (1, 7)));
      expect(p.shows(at(7)), isTrue);
    });
  });
}
