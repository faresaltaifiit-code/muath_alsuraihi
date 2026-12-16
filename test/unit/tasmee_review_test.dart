import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_review.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

String _session({
  int surah = 2,
  List<int> errors = const [],
  List<int>? clean,
  String date = '2026-12-14T10:00:00',
}) => jsonEncode({
  'date': date,
  'surah': surah,
  'errors': [
    for (final ayah in errors) {'ayah': ayah, 'token': 0, 'kind': 'wrong_word'},
  ],
  if (clean != null) 'clean': clean,
});

TilawaEvent _checker(
  String id,
  String state, {
  int word = 1,
  bool due = false,
}) => TilawaEvent.parse(
  jsonEncode({
    'type': 'checker',
    'id': id,
    'timeMs': 10,
    'state': state,
    'confidence': .95,
    'errorClass': 'omitted_word',
    'location': {'surah': 112, 'ayah': 1, 'word': word},
    'due': due,
  }),
);

TilawaEvent _position(int ayah, int from, int to) {
  Map<String, int> word(int w) => {'surah': 112, 'ayah': ayah, 'word': w};
  return TilawaEvent.parse(
    jsonEncode({
      'type': 'position',
      'timeMs': 10,
      'state': 'locked',
      'referenceVersion': 'ref-v3',
      'observed': [
        {
          'word': word(to),
          'span': {'start': word(from), 'end': word(to)},
          'confidence': .95,
          'cost': 0,
          'per': 0,
        },
      ],
    }),
  );
}

void main() {
  late TasmeeQuran quran;
  setUpAll(
    () => quran = TasmeeQuran(
      File('assets/data/quran-uthmani.txt').readAsBytesSync(),
      File('assets/data/tasmee-word-index.json').readAsStringSync(),
    ),
  );
  TasmeeProgress progress() =>
      TasmeeProgress(quran, const Passage(surah: 112, fromAyah: 1, toAyah: 2));

  test('an ayah is weak until a later session recites it whole and clean', () {
    final old = _session(errors: [3, 3, 5]);
    expect(weakAyahs([old]), [(surah: 2, ayah: 3), (surah: 2, ayah: 5)]);
    expect(
      weakAyahs([
        _session(clean: [3]),
        old,
      ]),
      [(surah: 2, ayah: 5)],
    );
    // Another surah, or a session without evidence, clears nothing.
    expect(
      weakAyahs([
        _session(surah: 3, clean: [3, 5]),
        old,
      ]),
      hasLength(2),
    );
    expect(weakAyahs([_session(), old]), hasLength(2));
    // A newer mistake brings a cleared ayah back.
    expect(
      weakAyahs([
        _session(errors: [3]),
        _session(clean: [3]),
      ]),
      [(surah: 2, ayah: 3)],
    );
  });

  test('each surah keeps the date of its newest session', () {
    final dates = lastSessions([
      _session(date: '2026-12-15T10:00:00'),
      _session(date: '2026-12-01T10:00:00'),
    ]);
    expect(dates[2]!.day, 15);
  });

  test('score and clean ayahs follow the words, not the passage', () {
    final p = progress();
    expect(p.score, isNull);
    expect(p.cleanAyahs, isEmpty);
    p.apply(_position(1, 1, 4));
    expect(p.score, 100);
    expect(p.cleanAyahs, [1]);
    p.apply(_checker('m', 'confirmed', word: 4));
    expect(p.score, 75);
    expect(p.cleanAyahs, isEmpty);
    p.apply(_checker('m', 'resolved', word: 4));
    expect(p.score, 100);
    expect(p.cleanAyahs, [1]);
  });

  test('a word read past is owed at once, without counting as a mistake', () {
    final p = progress();
    expect(p.apply(_checker('m', 'suspected')), isFalse);
    expect(p.owed, isEmpty);
    final before = p.revision;
    expect(p.apply(_checker('m', 'suspected', due: true)), isFalse);
    // The text of 112:1 opens with the basmala, four tokens the engine skips.
    expect(p.owed, {(ayah: 1, token: 4)});
    expect(p.revision, greaterThan(before));
    expect(p.errors, isEmpty);
    p.apply(_checker('m', 'confirmed'));
    expect(p.owed, isEmpty);
    expect(p.errors, hasLength(1));
  });

  test('labels', () {
    expect([1, 2, 3, 10, 11, 100, 109, 286].map(ayahCountLabel), [
      'آية واحدة',
      'آيتان',
      '3 آيات',
      '10 آيات',
      '11 آية',
      '100 آية',
      '109 آيات',
      '286 آية',
    ]);
    expect(durationLabel(65), '1:05');
  });

  test('earlier mistakes are kept until their ayah is recited clean', () {
    String session(List<(int, int)> errors, [List<int> clean = const []]) =>
        jsonEncode({
          'date': '2026-12-01T00:00:00',
          'surah': 2,
          'clean': clean,
          'errors': [
            for (final (ayah, token) in errors)
              {'ayah': ayah, 'token': token, 'kind': 'wrong_word'},
          ],
        });
    final entries = [
      session([(2, 1)]),
      session([(3, 4)], [2]),
      session([(2, 5), (4, 0)]),
      'damaged',
    ];
    const weak = [
      (surah: 2, ayah: 2),
      (surah: 2, ayah: 3),
      (surah: 3, ayah: 4),
    ];
    // 2:5 came before ayah 2 was recited clean, and ayah 4 is no longer weak.
    expect(pastMistakes(entries, weak, 2), {
      (ayah: 2, token: 1),
      (ayah: 3, token: 4),
    });
    expect(pastMistakes(entries, weak, 3), isEmpty);
  });

  test('counts agree with their nouns', () {
    expect([0, 1, 2, 3, 10, 11, 103].map(mistakeCountLabel), [
      'لا أخطاء',
      'خطأ واحد',
      'خطآن',
      '3 أخطاء',
      '10 أخطاء',
      '11 خطأ',
      '103 أخطاء',
    ]);
    expect(doubtCountLabel(2), 'موضعان غير مؤكدين');
  });
}
