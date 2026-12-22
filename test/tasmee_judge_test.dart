import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_judge.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_review.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

const _tokens = '|ءبتثجحخدذرزسشصضطظعغفقكلمنهويںaiuAIU~';

/// Al-Ikhlas as the engine writes it.
const _words = [
  (1, 1, 'قuل'),
  (1, 2, 'هuوa'),
  (1, 3, 'لAهu'),
  (1, 4, 'ءaحaد'),
  (2, 1, 'ءaلAهu'),
  (2, 2, 'صaمaد'),
  (3, 1, 'لaم'),
  (3, 2, 'يaلiد'),
  (3, 3, 'وaلaم'),
  (3, 4, 'يUلaد'),
  (4, 1, 'وaلaم'),
  (4, 2, 'يaكuل'),
  (4, 3, 'لaهU'),
  (4, 4, 'كuفuوaن'),
  (4, 5, 'ءaحaد'),
];

/// The engine hearing [words] clearly: each sound for one frame, then silence.
class _Reader {
  _Reader([this._passage = _words]);
  final List<(int, int, String)> _passage;
  int _at = 0;
  bool _named = false;

  String silence() => say(const [], rest: 8);

  String say(List<String> words, {int rest = 0}) {
    final frames = StringBuffer();
    var count = 0;
    void frame(int sound) {
      for (var j = 0; j < 38; j++) {
        frames.writeCharCode(256 + (j == sound ? 1 : 700));
      }
      count++;
    }

    for (final word in words) {
      for (final letter in word.split('')) {
        frame(_tokens.indexOf(letter) + 1);
        frame(0);
      }
      frame(0);
    }
    for (var i = 0; i < rest; i++) {
      frame(0);
    }
    final event = {
      'type': 'sounds',
      'start': _at,
      'n': count,
      'frames': '$frames',
      if (!_named)
        'words': [
          for (final (ayah, word, text) in _passage) [ayah, word, [text]],
        ],
    };
    _named = true;
    _at += count;
    return jsonEncode(event);
  }
}

/// Al-Kafirun from its third ayah.
const _joinedWords = [
  (3, 1, 'وaلA'),
  (3, 2, 'ءaںتuم'),
  (3, 3, 'عAبiدUنa'),
  (4, 1, 'وaلA'),
  (4, 2, 'ءaنa'),
  (4, 3, 'عAبiدu'),
  (4, 4, 'مA'),
  (4, 5, 'عaبaتuم'),
];

List<String> _read(int from, int to) => [
  for (final (_, _, text) in _words.sublist(from, to)) text,
];

/// Twelve ayahs of eight words, none like another.
final _long = [
  for (var i = 0; i < 96; i++)
    (
      i ~/ 8 + 1,
      i % 8 + 1,
      '${'بتجحخدرز'[i % 8]}a${'سشصطعفقكلمنه'[i ~/ 8]}i${'مقفعطصشسنلكد'[(i + i ~/ 8) % 12]}',
    ),
];

List<String> _some(int from, int to) => [
  for (final (_, _, text) in _long.sublist(from, to)) text,
];

void main() {
  late TasmeeJudge judge;
  late _Reader reader;
  setUp(() {
    judge = TasmeeJudge();
    reader = _Reader();
  });

  test('a right recitation raises nothing', () {
    expect(judge.hear(reader.say(_read(0, 15))), isEmpty);
    expect(judge.covers(4, 5), isTrue);
  });

  test('a word left out is certain as soon as the next is read', () {
    expect(judge.hear(reader.say(_read(0, 7))), isEmpty);
    // One more moment, as the word may only be being said.
    expect(judge.hear(reader.say(_read(8, 9))), isEmpty);
    final found = judge.hear(reader.silence());
    expect(
      (found.single.ayah, found.single.word, found.single.missed),
      (3, 2, true),
    );
    expect(found.single.kind, 'omitted_word');
  });

  test('another word in its place is a wrong word', () {
    judge.hear(reader.say([..._read(0, 5), 'رaحIم', ..._read(6, 9)]));
    final found = judge.hear(reader.silence());
    expect(
      (found.single.ayah, found.single.word, found.single.kind),
      (2, 2, 'wrong_word'),
    );
  });

  group('an ayah left out', () {
    late List<JudgedWord> told;
    setUp(() {
      reader = _Reader(_long);
      told = [];
    });
    // As in the app, word by word.
    void say(List<String> words) {
      for (final word in words) {
        told.addAll(judge.hear(reader.say([word])));
      }
    }

    test('is told once, at its first word, however far he reads on', () {
      say(_some(0, 16));
      say(_some(24, 30));
      expect(told, hasLength(1));
      say(_some(30, 80));
      expect(told, hasLength(1));
      expect(
        (told.single.ayah, told.single.word, told.single.kind),
        (3, 1, 'skipped_passage'),
      );
      expect(told.single.missed, isTrue);
    });

    test('and two are told once each', () {
      say(_some(0, 16));
      say(_some(24, 40));
      say(_some(48, 64));
      expect([for (final w in told) (w.ayah, w.word, w.missed)], [
        (3, 1, true),
        (6, 1, true),
      ]);
    });

    test('is one correction when he goes back and reads it', () {
      say(_some(0, 16));
      say(_some(24, 32));
      say(_some(16, 40));
      expect([for (final w in told) (w.ayah, w.missed)], [
        (3, true),
        (3, false),
      ]);
      expect(told.last.id, told.first.id);
    });

    test('is seen too when he jumps far ahead', () {
      say(_some(0, 16));
      say(_some(64, 80));
      expect(
        (told.single.ayah, told.single.word, told.single.kind),
        (3, 1, 'skipped_passage'),
      );
    });

    test('is not one that was only heard unclearly', () {
      say(_some(0, 16));
      // The vowel of every word is lost.
      say([
        for (final word in _some(16, 24)) word.replaceFirst('a', ''),
      ]);
      say(_some(24, 40));
      expect(told.where((w) => w.kind == 'skipped_passage'), isEmpty);
    });
  });

  test('a word read after going back is no longer missed', () {
    judge.hear(reader.say([..._read(0, 7), ..._read(8, 10)]));
    final first = judge.hear(reader.silence());
    final again = judge.hear(reader.say(_read(6, 12)));
    expect(first.single.missed, isTrue);
    expect(again.single.id, first.single.id);
    expect(again.single.missed, isFalse);
  });

  test('a settled mistake stays, however long the reading goes on', () {
    final seen = <JudgedWord>[];
    seen.addAll(judge.hear(reader.say([..._read(0, 3), ..._read(4, 8)])));
    for (var i = 8; i < 15; i++) {
      seen.addAll(judge.hear(reader.say(_read(i, i + 1))));
      judge.follow(_words[i].$1, _words[i].$2);
      judge.follow(_words[i].$1, _words[i].$2);
    }
    expect([for (final w in seen) (w.ayah, w.word, w.missed)], [
      (1, 4, true),
    ]);
  });

  test('a microphone that opened late raises nothing', () {
    expect(judge.hear(reader.say(_read(1, 5))), isEmpty);
    expect(judge.hear(reader.silence()), isEmpty);
  });

  test('going back over words already read need not take in all of them', () {
    expect(judge.hear(reader.say(_read(0, 14))), isEmpty);
    expect(judge.hear(reader.say([..._read(1, 3), ..._read(5, 9)])), isEmpty);
    expect(judge.hear(reader.silence()), isEmpty);
  });

  test('a short vowel swallowed in quick recitation is no mistake', () {
    // Wa-lam yakun lahu: the vowel after the waw is not heard.
    judge.hear(reader.say([..._read(0, 8), 'ولaم', ..._read(9, 15)]));
    expect(judge.hear(reader.silence()).where((w) => w.missed), isEmpty);
    judge.hear(reader.silence());
    expect(judge.heard, contains((ayah: 3, word: 3)));
  });

  test('a hamza joined to the long vowel before it is no mistake', () {
    reader = _Reader(_joinedWords);
    expect(
      judge.hear(
        reader.say(['وaلA', 'ءaںتuم', 'عAبiدUنa', 'وaلA', 'نa', 'عAبiدu', 'مA']),
      ),
      isEmpty,
    );
    expect(judge.hear(reader.silence()), isEmpty);
    expect(judge.covers(4, 2), isTrue);
  });

  test('but the word left out there still is', () {
    reader = _Reader(_joinedWords);
    judge.hear(
      reader.say(['وaلA', 'ءaںتuم', 'عAبiدUنa', 'وaلA', 'عAبiدu', 'مA']),
    );
    final found = judge.hear(reader.silence());
    expect(found.single.ayah, 4);
    expect(found.single.word, 2);
  });

  test('a word is said whole only after its last sound', () {
    judge.hear(reader.say(_read(0, 5)));
    expect(judge.saidWhole(2, 1), isTrue);
    expect(judge.saidWhole(2, 2), isFalse);
    judge.hear(reader.say(['صa']));
    expect(judge.saidWhole(2, 2), isFalse);
    judge.hear(reader.say(['مaد']));
    expect(judge.saidWhole(2, 2), isTrue);
  });

  test('sounds that come twice are heard once', () {
    final event = reader.say(_read(0, 9));
    expect(judge.hear(event), isEmpty);
    expect(judge.hear(event), isEmpty);
  });

  test('an event without the words is left alone', () {
    expect(
      judge.hear(jsonEncode({'type': 'sounds', 'start': 0, 'n': 0, 'frames': ''})),
      isEmpty,
    );
    expect(judge.isReady, isFalse);
  });

  group('in the session', () {
    final quran = TasmeeQuran(
      File('assets/data/quran-uthmani.txt').readAsBytesSync(),
      File('assets/data/tasmee-word-index.json').readAsStringSync(),
    );
    TilawaEvent engineMistake() => TilawaEvent.parse(
      jsonEncode({
        'type': 'checker',
        'id': 'x#1',
        'timeMs': 1,
        'state': 'confirmed',
        'errorClass': 'wrong_word',
        'location': {'surah': 112, 'ayah': 2, 'word': 1},
        'confidence': .9,
      }),
    );
    TasmeeProgress start() =>
        TasmeeProgress(quran, const Passage(surah: 112, fromAyah: 1, toAyah: 4));

    test('the judge decides on the words where its sounds arrive', () {
      final p = start();
      expect(p.apply(TilawaEvent.parse(reader.say(_read(0, 6)))), isFalse);
      expect(p.apply(engineMistake()), isFalse);
      expect(p.errors, isEmpty);
      p.apply(TilawaEvent.parse(reader.say([..._read(6, 7), ..._read(8, 10)])));
      expect(p.apply(TilawaEvent.parse(reader.silence())), isTrue);
      expect(p.errors.values.single.ayah, 3);
      expect(p.errors.values.single.kind, 'omitted_word');
    });

    test('a word the judge heard shows, though the engine never named it', () {
      final p = start();
      p.apply(TilawaEvent.parse(reader.say(_read(0, 6))));
      expect(p.revealed, contains((ayah: 1, token: 4)));
      // The last word shows after a moment, with nothing said after it.
      p.apply(TilawaEvent.parse(reader.say(_read(6, 15))));
      p.apply(TilawaEvent.parse(reader.silence()));
      p.apply(TilawaEvent.parse(reader.silence()));
      expect(p.isComplete, isTrue);
      expect(p.reachedEnd, isTrue);
      expect(p.errors, isEmpty);
    });

    test('a word left out stays hidden until it is read', () {
      final p = start();
      p.apply(
        TilawaEvent.parse(reader.say([..._read(0, 7), ..._read(8, 12)])),
      );
      p.apply(TilawaEvent.parse(reader.silence()));
      p.apply(TilawaEvent.parse(reader.silence()));
      expect(p.followed, 11);
      expect(p.revealed, isNot(contains((ayah: 3, token: 1))));
    });

    TilawaEvent at(int ayah, int word) {
      final ref = {'surah': 112, 'ayah': ayah, 'word': word};
      return TilawaEvent.parse(
        jsonEncode({
          'type': 'position',
          'timeMs': 1,
          'referenceVersion': TasmeeQuran.reference,
          'state': 'locked',
          'observed': [
            {
              'word': ref,
              'span': {'start': ref, 'end': ref},
              'confidence': 1,
              'cost': 0,
              'per': 0,
            },
          ],
        }),
      );
    }

    test('the word being said shows once it has been said', () {
      final p = start();
      const next = (ayah: 2, token: 0), before = (ayah: 1, token: 7);
      p.apply(TilawaEvent.parse(reader.say(_read(0, 4))));
      p.apply(at(1, 4));
      expect(p.place, before);
      // The engine names the next ayah as this one ends.
      p.apply(at(2, 1));
      expect(p.revealed, contains(next));
      expect(p.shows(next), isFalse);
      expect(p.coming, next);
      expect(p.place, before);
      final revision = p.revision;
      p.apply(TilawaEvent.parse(reader.say(_read(4, 5))));
      expect(p.shows(next), isTrue);
      expect(p.place, next);
      expect(p.revision, greaterThan(revision));
      // Going back over it hides nothing.
      p.apply(at(1, 1));
      expect(p.shows(next), isTrue);
      expect(p.coming, isNull);
    });

    test('a silence shows the word reached', () {
      final p = start();
      p.apply(TilawaEvent.parse(reader.say(_read(0, 4))));
      p.apply(at(1, 4));
      expect(p.settle(), isFalse);
      p.apply(at(2, 1));
      expect(p.settle(), isTrue);
      expect(p.shows((ayah: 2, token: 0)), isTrue);
    });

    TilawaEvent skip(int ayah, {String state = 'confirmed'}) =>
        TilawaEvent.parse(
          jsonEncode({
            'type': 'checker',
            'id': '112:$ayah:1#7',
            'timeMs': 1,
            'state': state,
            'errorClass': 'skipped_passage',
            'location': {'surah': 112, 'ayah': ayah, 'word': 1},
            'confidence': .9,
          }),
        );

    test('a skip claimed far ahead of the reader waits, and falls once read', () {
      final p = start();
      p.apply(TilawaEvent.parse(reader.say(_read(0, 3))));
      expect(p.apply(skip(4)), isFalse);
      expect(p.errors, isEmpty);
      for (var i = 3; i < 15; i += 3) {
        expect(
          p.apply(TilawaEvent.parse(reader.say(_read(i, i + 3)))),
          isFalse,
        );
        expect(p.errors, isEmpty);
      }
      expect(p.apply(TilawaEvent.parse(reader.silence())), isFalse);
      expect(p.errors, isEmpty);
      expect(p.corrected, isEmpty);
    });

    test('a skip claimed where the reader is counts until he reads it', () {
      final p = start();
      p.apply(TilawaEvent.parse(reader.say(_read(0, 5))));
      expect(p.apply(skip(3)), isTrue);
      expect(p.errors.values.single.ayah, 3);
      p.apply(TilawaEvent.parse(reader.say(_read(5, 12))));
      p.apply(TilawaEvent.parse(reader.silence()));
      expect(p.errors, isEmpty);
      expect(p.corrected.values.single.ayah, 3);
    });

    test('a waiting skip the engine takes back is forgotten', () {
      final p = start();
      p.apply(TilawaEvent.parse(reader.say(_read(0, 3))));
      p.apply(skip(4));
      p.apply(skip(4, state: 'resolved'));
      p.apply(TilawaEvent.parse(reader.say(_read(3, 9))));
      p.apply(TilawaEvent.parse(reader.silence()));
      expect(p.errors, isEmpty);
    });

    test('silence holds no voice', () {
      final silence = jsonDecode(reader.silence()) as Map;
      expect(TasmeeJudge.hasVoice(jsonEncode(silence)), isFalse);
      expect(TasmeeJudge.hasVoice(reader.say(_read(0, 1))), isTrue);
    });

    test('the engine decides where they do not', () {
      final p = start();
      expect(p.apply(engineMistake()), isTrue);
      expect(p.errors, hasLength(1));
    });

    test('a new round after listening starts a new judge', () {
      final p = start();
      p.apply(
        TilawaEvent.parse(reader.say([..._read(0, 7), ..._read(8, 10)])),
      );
      expect(p.apply(TilawaEvent.parse(reader.silence())), isTrue);
      p.continueFrom(3);
      p.apply(TilawaEvent.parse(_Reader().say(_read(6, 11))));
      expect(p.errors.keys.every((id) => id.startsWith('r0/')), isTrue);
    });
  });

  test('the engine in the app is the patched one, of the same version', () {
    // Android ships it patched; the iPhone build patches it.
    final android = File(
      'android/app/src/main/assets/tilawa/tilawa-embedded.js',
    );
    if (android.existsSync()) {
      expect(
        android.readAsStringSync(),
        allOf(contains('type: "sounds"'), contains('type: "place"')),
      );
    } else {
      expect(
        File('.github/workflows/ios-ipa.yml').readAsStringSync(),
        contains('tooling/tilawa/patch_engine.py'),
      );
    }
    final lock = File('pubspec.lock').readAsStringSync().replaceAll('\r', '');
    expect(
      RegExp(r'name: tilawa_sdk\n(?:.*\n){3}\s+version: "(.*)"')
          .firstMatch(lock)
          ?.group(1),
      '2.4.0',
      reason: 'patch the new engine too: tooling/tilawa/patch_engine.py',
    );
  });
}
