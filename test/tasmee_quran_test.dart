import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';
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
    },
  );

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
}
