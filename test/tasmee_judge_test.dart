import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_judge.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_review.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

import 'tasmee_reader.dart';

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

/// The engine hearing them.
class _Reader extends TasmeeReader {
  _Reader([super.passage = _words, super.second]);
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

/// The last ayahs of Az-Zalzalah: two that differ in two words only.
const _alikeWords = [
  (6, 1, 'يaومaءiذ'),
  (6, 2, 'يaصدuرu'),
  (6, 3, 'نAسu'),
  (6, 4, 'ءaشتAتa'),
  (6, 5, 'لiيuرaو'),
  (6, 6, 'ءaعمAلaهuم'),
  (7, 1, 'فaمaن'),
  (7, 2, 'يaعمaل'),
  (7, 3, 'مiثقAلa'),
  (7, 4, 'ذaرaتiن'),
  (7, 5, 'خaيرa'),
  (7, 6, 'يaرaه'),
  (8, 1, 'وaمaن'),
  (8, 2, 'يaعمaل'),
  (8, 3, 'مiثقAلa'),
  (8, 4, 'ذaرaتiں'),
  (8, 5, 'شaرa'),
  (8, 6, 'يaرaه'),
];

List<String> _read(int from, int to) => [
  for (final (_, _, text) in _words.sublist(from, to)) text,
];

/// Twenty-four ayahs of eight words, none like another.
final _longer = [
  for (var i = 0; i < 192; i++)
    (
      i ~/ 8 + 1,
      i % 8 + 1,
      '${'بتجحخدرز'[i % 8]}${i < 96 ? 'a' : 'U'}${'سشصطعفقكلمنه'[i ~/ 8 % 12]}'
          '${i < 96 ? 'i' : 'A'}${'مقفعطصشسنلكد'[(i + i ~/ 8) % 12]}',
    ),
];
final _long = _longer.sublist(0, 96);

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
    expect(judge.heard, contains((ayah: 4, word: 4)));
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
      expect(
        [for (final w in told) (w.ayah, w.word, w.missed)],
        [(3, 1, true), (6, 1, true)],
      );
    });

    test('is one correction when he goes back and reads it', () {
      say(_some(0, 16));
      say(_some(24, 32));
      say(_some(16, 40));
      expect(
        [for (final w in told) (w.ayah, w.missed)],
        [(3, true), (3, false)],
      );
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

    // Farther than the words looked at, where the engine finds him again.
    void sayAt(int ayah, List<(int, int, String)> passage, {int? taken}) {
      for (final (at, word, text) in passage.where((w) => w.$1 == ayah)) {
        told.addAll(judge.hear(reader.say([text])));
        judge.follow(taken ?? at, word, since: (taken ?? at, 1));
      }
    }

    test('is told once when he jumps farther than that', () {
      reader = _Reader(_longer);
      for (final ayah in [1, 2, 20, 21, 22]) {
        sayAt(ayah, _longer);
      }
      expect(told, hasLength(1));
      expect(
        (told.single.ayah, told.single.word, told.single.kind),
        (3, 1, 'skipped_passage'),
      );
      expect(told.single.resumed, (ayah: 20, word: 1));
    });

    test('is none where he only began in the middle', () {
      reader = _Reader(_longer);
      for (final ayah in [20, 21, 22]) {
        sayAt(ayah, _longer);
      }
      expect(told, isEmpty);
      expect(judge.heard, contains((ayah: 21, word: 1)));
    });

    test('is none where one ayah is taken for another like it', () {
      final alike = [
        for (final (ayah, word, text) in _longer)
          (ayah, word, ayah == 20 ? _longer[16 + word - 1].$3 : text),
      ];
      reader = _Reader(alike);
      sayAt(1, alike);
      sayAt(2, alike);
      sayAt(3, alike, taken: 20);
      for (final ayah in [4, 5, 6]) {
        sayAt(ayah, alike);
      }
      expect(told, isEmpty);
    });

    test('is not one that was only heard unclearly', () {
      say(_some(0, 16));
      // The vowel of every word is lost.
      say([for (final word in _some(16, 24)) word.replaceFirst('a', '')]);
      say(_some(24, 40));
      expect(told.where((w) => w.kind == 'skipped_passage'), isEmpty);
    });
  });

  group('gone on to the next surah', () {
    late List<JudgedWord> told;
    setUp(() {
      reader = _Reader(_long);
      told = [];
    });
    void say(List<String> words) {
      for (final word in words) {
        told.addAll(judge.hear(reader.say([word])));
      }
    }

    /// He reads until the word [to], then goes on with [next].
    void leave(int to, {List<String>? next, bool after = true, int early = 0}) {
      say(_some(0, to));
      final at = reader.at - early;
      say(next ?? [for (final (_, _, text) in _longer.sublist(96, 100)) text]);
      told.addAll(judge.leave(at * 40, after: after));
    }

    // What stands told: a mistake, and not taken back since.
    List<(int, int, String)> standing() => [
      for (final w in told)
        if (w.missed && !told.any((o) => o.id == w.id && !o.missed))
          (w.ayah, w.word, w.kind),
    ];

    test('the end he forgot is one passage left out', () {
      leave(88);
      expect(standing(), [(12, 1, 'skipped_passage')]);
      expect(told.last.resumed, (ayah: 13, word: 1));
      expect(judge.heard, hasLength(88));
    });

    test('from the middle of an ayah too', () {
      leave(91);
      expect(standing(), [(12, 4, 'skipped_passage')]);
    });

    test('it is none where he read to the end', () {
      leave(96);
      expect(told, isEmpty);
      expect(judge.heard, hasLength(96));
    });

    test('nor where the last word blurs with what comes next', () {
      leave(96, early: 4);
      expect(told, isEmpty);
      expect(judge.heard, contains((ayah: 12, word: 8)));
    });

    test('nor where he stopped far from it, or went elsewhere', () {
      leave(48);
      expect(standing(), isEmpty);
      expect(judge.heard, hasLength(48));
      judge = TasmeeJudge();
      reader = _Reader(_long);
      leave(88, after: false);
      expect(standing(), isEmpty);
    });

    test('what the next one was taken for is undone', () {
      // It begins with words of the ayah he forgot.
      leave(88, next: _some(90, 94));
      expect(standing(), [(12, 1, 'skipped_passage')]);
      final before = told.where((w) => w.missed).toList()..removeLast();
      expect(before, isNotEmpty);
      expect(told.where((w) => !w.missed), hasLength(before.length));
      expect(told.where((w) => !w.missed).every((w) => w.undone), isTrue);
      expect(judge.heard, hasLength(88));
    });
  });

  group('the second ear', () {
    // As in the app, word by word.
    List<JudgedWord> told(
      List<String> words, {
      List<(int, int, String)> passage = _words,
      List<String>? clearly,
      bool second = true,
    }) {
      judge = TasmeeJudge();
      reader = _Reader(passage, second);
      return [
        for (var i = 0; i < words.length; i++)
          ...judge.hear(
            reader.say([
              words[i],
            ], clearly: clearly == null ? null : [clearly[i]]),
          ),
        ...judge.hear(reader.silence()),
      ];
    }

    // Three letters of a word unclear: the first ear takes it for another.
    final unclear = [..._read(0, 7), 'يaنuن', ..._read(8, 15)];

    test('clears a word that only the first heard wrong', () {
      expect(told(unclear, second: false).single.word, 2);
      expect(told(unclear, clearly: _read(0, 15)), isEmpty);
      expect(judge.heard, contains((ayah: 3, word: 2)));
    });

    test('lets a mistake stand that both hear', () {
      expect(told(unclear).single.word, 2);
      final found = told([..._read(0, 7), ..._read(8, 15)]);
      expect((found.single.ayah, found.single.word), (3, 2));
    });

    test('hears again a passage the first took for left out', () {
      final words = _some(0, 40);
      final heard = [
        ...words.sublist(0, 16),
        for (var i = 16; i < 24; i++) 'نUنUن',
        ...words.sublist(24),
      ];
      expect(told(heard, passage: _long, second: false).first.ayah, 3);
      expect(told(heard, passage: _long, clearly: words), isEmpty);
    });

    test('is not listened to where it is cut short', () {
      judge = TasmeeJudge();
      reader = _Reader(_words, true);
      final found = <JudgedWord>[];
      for (var i = 0; i < 15; i++) {
        final sounds = reader.say([unclear[i]], clearly: _read(i, i + 1));
        final event = jsonDecode(sounds) as Map<String, dynamic>;
        event['top'] = (event['top'] as String).substring(10);
        found.addAll(judge.hear(jsonEncode(event)));
      }
      expect(found.single.word, 2);
    });

    test('goes on after moments the engine never told', () {
      judge = TasmeeJudge();
      reader = _Reader(_words, true);
      judge.hear(reader.silence());
      reader.at += 100; // The isti'adha, which is no part of the passage.
      final found = [
        for (var i = 0; i < 15; i++)
          ...judge.hear(reader.say([unclear[i]], clearly: _read(i, i + 1))),
        ...judge.hear(reader.silence()),
      ];
      expect(found, isEmpty);
      expect(judge.heard, contains((ayah: 3, word: 2)));
    });
  });

  group('a word with another letter in it', () {
    late List<JudgedWord> told;
    setUp(() {
      reader = _Reader(_long, true);
      told = [];
    });
    void say(List<String> words) {
      for (final word in words) {
        told.addAll(judge.hear(reader.say([word])));
      }
    }

    // The fourth word of the second ayah: its first letter is another one.
    final right = _some(11, 12).single;
    String withLetter(String letter) => letter + right.substring(1);

    test('is a wrong word', () {
      say([..._some(0, 11), withLetter('ل'), ..._some(12, 24)]);
      expect(told, hasLength(1));
      expect(
        (told.single.ayah, told.single.word, told.single.kind),
        (2, 4, 'wrong_word'),
      );
      expect(judge.heard, isNot(contains((ayah: 2, word: 4))));
      expect(judge.heard, contains((ayah: 2, word: 5)));
    });

    test('is told after a pause too, before the next word', () {
      say([..._some(0, 11), withLetter('ل')]);
      told.addAll(judge.hear(reader.say(const [], rest: 30)));
      expect(told.single.kind, 'wrong_word');
    });

    test('is put right only by the word itself', () {
      say([..._some(0, 11), withLetter('ل'), ..._some(12, 14)]);
      expect(told, hasLength(1));
      say(_some(9, 11));
      say([withLetter('ل'), ..._some(12, 14)]);
      expect(told, hasLength(1));
      say(_some(9, 24));
      expect(told, hasLength(2));
      expect((told.last.id, told.last.missed), (told.first.id, false));
    });

    test('is let go where the second ear hears the word', () {
      say(_some(0, 11));
      told.addAll(judge.hear(reader.say([withLetter('ل')], clearly: [right])));
      say(_some(12, 24));
      expect(told, isEmpty);
    });

    test('is let go where the letters are said alike by many', () {
      final own = right[0];
      const alike = {'ج': 'ش', 'د': 'ض', 'ذ': 'ز', 'ت': 'ط', 'ث': 'س'};
      final at = [
        for (var i = 8; i < 24; i++)
          if (alike.containsKey(_long[i].$3[0])) i,
      ].first;
      expect(own, isNotEmpty);
      final word = _long[at].$3;
      say([
        ..._some(0, at),
        alike[word[0]]! + word.substring(1),
        ..._some(at + 1, 30),
      ]);
      expect(told, isEmpty);
    });

    test('and right words raise nothing', () {
      say(_some(0, 96));
      expect(told, isEmpty);
    });
  });

  test('a word he went back before is to be read yet', () {
    expect(judge.hear(reader.say([..._read(0, 7), ..._read(8, 9)])), isEmpty);
    expect(judge.hear(reader.say(_read(4, 6))), isEmpty);
    expect(judge.hear(reader.say(_read(6, 15))), isEmpty);
    expect(judge.hear(reader.silence()), isEmpty);
  });

  test('a word left out just before the last is told at once', () {
    judge.hear(reader.say([..._read(0, 13), ..._read(14, 15)]));
    final found = judge.hear(reader.silence());
    expect((found.single.ayah, found.single.word), (4, 4));
  });

  group('a pause of minutes', () {
    late TasmeeJudge judge;
    late _Reader reader;
    List<JudgedWord> say(int from, int to) => [
      for (final (_, _, text) in _long.sublist(from, to))
        ...judge.hear(reader.say([text])),
    ];

    /// Five minutes, in which another may be talking.
    void pause({bool talk = false}) {
      for (var i = 0; i < 900; i++) {
        final heard = judge.hear(
          talk && i % 3 == 0 ? reader.say(['غUغI']) : reader.silence(),
        );
        expect(heard, isEmpty);
      }
    }

    setUp(() {
      judge = TasmeeJudge();
      reader = _Reader(_long);
      expect(say(0, 20), isEmpty);
    });

    for (final talk in [false, true]) {
      test('loses nothing${talk ? ', though others talk' : ''}', () {
        final watch = Stopwatch()..start();
        pause(talk: talk);
        expect(say(20, 44), isEmpty);
        expect(judge.hear(reader.say(const [], rest: 14)), isEmpty);
        expect(judge.heard, hasLength(44));
        // Gone through anew with every sound it took minutes.
        expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
      });
    }

    test('may be followed by the last words again', () {
      pause();
      expect(say(16, 44), isEmpty);
      expect(judge.hear(reader.say(const [], rest: 14)), isEmpty);
      expect(judge.heard, hasLength(44));
    });

    test('does not hide a word left out after it', () {
      pause();
      final found = [...say(21, 30), ...judge.hear(reader.silence())];
      expect((found.single.ayah, found.single.word), (3, 5));
    });

    test('still lets a mistake before it be put right', () {
      final found = [...say(21, 24), ...judge.hear(reader.silence())];
      expect((found.single.ayah, found.single.word), (3, 5));
      pause();
      final again = [...say(18, 30), ...judge.hear(reader.silence())];
      expect(again.single.missed, isFalse);
      expect(again.single.id, found.single.id);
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
    expect([for (final w in seen) (w.ayah, w.word, w.missed)], [(1, 4, true)]);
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
        reader.say([
          'وaلA',
          'ءaںتuم',
          'عAبiدUنa',
          'وaلA',
          'نa',
          'عAبiدu',
          'مA',
        ]),
      ),
      isEmpty,
    );
    expect(judge.hear(reader.silence()), isEmpty);
    expect(judge.heard, contains((ayah: 4, word: 2)));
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

  group('two ayahs alike', () {
    late List<String> told;
    late Set<String> stay;
    setUp(() {
      reader = _Reader(_alikeWords, true);
      told = [];
      stay = {};
    });
    void hear(String event) {
      for (final word in judge.hear(event)) {
        final at = '${word.ayah}:${word.word}';
        if (word.missed) told.add(at);
        word.missed ? stay.add(at) : stay.remove(at);
      }
    }

    /// Says an ayah with [first] for its first word and [fifth] for its fifth.
    void say(int ayah, {String? first, String? fifth}) {
      for (final (a, word, text) in _alikeWords) {
        if (a != ayah) continue;
        hear(reader.say([word == 1 ? first ?? text : word == 5 ? fifth ?? text : text]));
      }
      for (var i = 0; i < 6; i++) {
        hear(reader.silence());
      }
    }

    test('the word of one said in the other is told', () {
      say(6);
      say(7);
      say(8, fifth: 'خaيرa');
      expect(told, ['8:5']);
      expect(stay, {'8:5'});
    });

    test('so are both when he changes them about', () {
      say(6);
      say(7, fifth: 'شaرa');
      say(8, fifth: 'خaيرa');
      expect(stay, {'7:5', '8:5'});
      say(7);
      say(8);
      expect(stay, isEmpty);
    });

    test('the first may be said again, and nothing of the second is told', () {
      say(6);
      say(7);
      say(7);
      say(8);
      expect(told, isEmpty);
    });

    test('and once it is put right nothing stays', () {
      say(6);
      say(7, fifth: 'شaرa');
      say(7);
      expect(told, ['7:5']);
      expect(stay, isEmpty);
    });

    test('but the second begun like the first is told once he goes on', () {
      say(6);
      say(7);
      say(8, first: 'فaمaن');
      expect(told, ['8:1']);
      expect(stay, {'8:1'});
    });

    test('who breaks off and takes up the first again is followed there', () {
      say(6);
      say(7);
      hear(reader.say(['وaمaن', 'يaعمaل', 'مiثقAلa', 'ذaرaتiں']));
      hear(reader.silence());
      say(7);
      say(8);
      expect(told, isEmpty);
    });
  });

  test('a mistake stays told of when he then takes the end of the ayah before', () {
    // Al-A'raf 8 and 9: they share two words, but do not begin alike.
    const words = [
      (8, 1, 'وaلوaزنu'),
      (8, 2, 'يaومaءiذiنi'),
      (8, 3, 'لحaققu'),
      (8, 4, 'فaمaں'),
      (8, 5, 'ثaقuلaت'),
      (8, 6, 'مaوAزIنuهU'),
      (8, 7, 'فaءuلAءiكa'),
      (8, 8, 'هuمu'),
      (8, 9, 'لمuفلiحUن'),
      (9, 1, 'وaمaن'),
      (9, 2, 'خaففaت'),
      (9, 3, 'مaوAزIنuهU'),
      (9, 4, 'فaءuلAءiكa'),
      (9, 5, 'للaذIنa'),
      (9, 6, 'خaسiرU'),
      (9, 7, 'ءaںفuسaهuم'),
    ];
    reader = _Reader(words, true);
    final right = [for (final (_, _, text) in words) text], stay = <String>{};
    void hear(String event) {
      for (final word in judge.hear(event)) {
        final at = '${word.ayah}:${word.word}';
        word.missed ? stay.add(at) : stay.remove(at);
      }
    }
    void say(Iterable<String> said, {int rest = 4}) {
      for (final word in said) {
        hear(reader.say([word]));
      }
      for (var i = 0; i < rest; i++) {
        hear(reader.silence());
      }
    }

    say([...right.take(11), 'مaوAرIنuهU', right[12]], rest: 2);
    expect(stay, {'9:3'});
    say(right.skip(7).take(2));
    expect(stay, {'9:3'});
    say(right.skip(9));
    expect(stay, isEmpty);
  });

  group('two words run together in quick reading', () {
    // Yunus 9 and 10, as a real reader said them.
    const words = [
      (9, 1, 'ءiننa'),
      (9, 2, 'لaذIنa'),
      (9, 3, 'ءAمaنU'),
      (9, 4, 'وaعaمiلU'),
      (9, 5, 'صصAلiحAتi'),
      (9, 6, 'يaهدIهiم'),
      (9, 7, 'رaببuهuم'),
      (9, 8, 'بiءIمAنiهiم'),
      (10, 1, 'دaعوAهuم'),
      (10, 2, 'فIهA'),
      (10, 3, 'سuبحAنaكa'),
      (10, 4, 'لAهuمa'),
      (10, 5, 'وaتaحiيaتuهuم'),
      (10, 6, 'فIهA'),
      (10, 7, 'سaلAم'),
      (10, 8, 'وaءAخiرu'),
      (10, 9, 'دaعوAهuم'),
    ];
    List<String> told(List<String> said) {
      reader = _Reader(words, true);
      final right = [for (final (_, _, text) in words) text];
      return [
        for (final event in [
          reader.say([...right.take(9), ...said, ...right.skip(11)]),
          for (var i = 0; i < 6; i++) reader.silence(),
        ])
          for (final word in judge.hear(event))
            if (word.missed) '${word.ayah}:${word.word}',
      ];
    }

    test('are no mistake while their letters come in order', () {
      expect(told(['فءa', 'صحAكa']), isEmpty);
    });

    test('but are one where another letter is among them', () {
      expect(told(['مaقAل', 'لحAكUت']), ['10:2', '10:3']);
    });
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
      judge.hear(
        jsonEncode({'type': 'sounds', 'start': 0, 'n': 0, 'frames': ''}),
      ),
      isEmpty,
    );
    expect(judge.isReady, isFalse);
  });

  group('in the order of the ayahs', () {
    // The third word of the first ayah stands third in the second one too.
    final same = [
      for (final (ayah, word, text) in _long)
        (ayah, word, ayah == 2 && word == 3 ? _long[2].$3 : text),
    ];
    late List<JudgedWord> told;
    setUp(() {
      reader = _Reader(same);
      told = [];
    });
    void say(List<String> words) {
      for (final word in words) {
        told.addAll(judge.hear(reader.say([word])));
      }
    }

    Set<int> ayahs() => {for (final (:ayah, word: _) in judge.heard) ayah};

    test('a word said again does not uncover it in a later ayah', () {
      say(_some(0, 8));
      say([_long[2].$3]);
      told.addAll(judge.hear(reader.silence()));
      told.addAll(judge.hear(reader.silence()));
      expect(ayahs(), {1});
      expect(judge.cameTo(2), isFalse);
      expect(told, isEmpty);
      // He goes on, and nothing is missing.
      say([for (final (_, _, text) in same.sublist(8, 24)) text]);
      expect(judge.cameTo(3), isTrue);
      expect(judge.heard, containsAll([for (var word = 1; word < 9; word++) (ayah: 2, word: word)]));
      expect(told, isEmpty);
    });

    test('an ayah he jumped to and left again waits until he comes to it', () {
      reader = _Reader(_long);
      say(_some(0, 16));
      say(_some(40, 44));
      told.addAll(judge.hear(reader.silence()));
      expect(ayahs(), contains(6));
      say(_some(16, 28));
      expect(ayahs(), isNot(contains(6)));
      say(_some(28, 41));
      expect(judge.heard, isNot(contains((ayah: 6, word: 4))));
      say(_some(41, 48));
      expect(judge.heard, contains((ayah: 6, word: 4)));
      expect({for (final word in told) if (!word.missed) word.id},
          {for (final word in told) if (word.missed) word.id});
    });

    test('words of another ayah said in the middle are told', () {
      reader = _Reader(_long);
      say(_some(0, 11));
      say([for (final (_, _, text) in _longer.sublist(150, 156)) text]);
      say(_some(11, 24));
      expect(told, hasLength(1));
      expect((told.single.ayah, told.single.word, told.single.kind), (2, 4, 'added_word'));
      expect(told.single.missed, isTrue);
    });

    test('and at once, though he does not come back', () {
      reader = _Reader(_long);
      say(_some(0, 11));
      say([for (final (_, _, text) in _longer.sublist(150, 164)) text]);
      expect(
        [for (final w in told) (w.ayah, w.word, w.kind, w.missed)],
        [(2, 4, 'added_word', true)],
      );
      // It stays told, once, when he does.
      say(_some(11, 24));
      expect(told, hasLength(1));
    });

    test('but not at the end, where another surah may follow', () {
      reader = _Reader(_long);
      say(_some(0, 96));
      say([for (final (_, _, text) in _longer.sublist(150, 164)) text]);
      expect(told, isEmpty);
    });

    test('nor when that surah was found, whatever he left', () {
      reader = _Reader(_long);
      say(_some(0, 11));
      final left = reader.at * 40;
      say([for (final (_, _, text) in _longer.sublist(150, 164)) text]);
      expect(told, hasLength(1));
      final after = judge.leave(left, after: false);
      expect(after.where((w) => w.id == told.single.id).single.undone, isTrue);
    });

    test('but not when he says his own words again', () {
      reader = _Reader(_long);
      say(_some(0, 13));
      say(_some(8, 13));
      say(_some(9, 24));
      expect(told, isEmpty);
    });
  });

  group('left out, then', () {
    late List<JudgedWord> told;
    setUp(() {
      reader = _Reader(_long);
      told = [];
    });
    void say(List<String> words) {
      for (final word in words) {
        told.addAll(judge.hear(reader.say([word])));
      }
    }

    List<(int, int, String)> standing() => [
      for (final w in told)
        if (w.missed && !told.any((o) => o.id == w.id && !o.missed))
          (w.ayah, w.word, w.kind),
    ];

    test('the passage is no mistake once he goes back and reads it', () {
      say(_some(0, 16));
      say(_some(40, 56));
      expect(standing(), [(3, 1, 'skipped_passage')]);
      say(_some(16, 18));
      expect(standing(), hasLength(1));
      // He need not come to its end for that.
      say(_some(18, 24));
      expect(standing(), isEmpty);
      expect(told.last.undone, isFalse);
    });

    test('and what he leaves out of it now is told by itself', () {
      say(_some(0, 16));
      say(_some(40, 56));
      say([..._some(16, 24), ..._some(25, 34)]);
      expect(standing(), [(4, 1, 'omitted_word')]);
    });

    // As the engine follows him: every word but those of the third ayah.
    bool followed(int ayah, int word) => ayah != 3;

    /// Sounds that are of no word near, for more than four seconds.
    void sayOther() => say([for (var i = 0; i < 20; i++) 'ضIغUظ']);

    test('other words said in its place do not hide it', () {
      say(_some(0, 16));
      sayOther();
      expect(standing(), isEmpty);
      expect(judge.follow(4, 1, followed: followed), isEmpty);
      final left = judge.follow(4, 3, followed: followed);
      expect(
        (left.single.ayah, left.single.word, left.single.kind),
        (3, 1, 'skipped_passage'),
      );
      expect(left.single.resumed, (ayah: 4, word: 1));
      expect(judge.follow(4, 4, followed: followed), isEmpty);
    });

    test('words of another place said there are one mistake with it', () {
      say(_some(0, 16));
      say([for (final (_, _, text) in _longer.sublist(150, 175)) text]);
      expect(standing(), [(3, 1, 'added_word')]);
      told.addAll(judge.follow(4, 1, followed: followed));
      told.addAll(judge.follow(4, 3, followed: followed));
      expect(standing(), [(3, 1, 'skipped_passage')]);
      expect(told.where((word) => !word.missed).single.undone, isTrue);
    });

    test('but it is told only where he was followed around it alone', () {
      say(_some(0, 16));
      expect(judge.follow(4, 3, followed: followed), isEmpty);
      sayOther();
      expect(judge.follow(4, 3, followed: (_, _) => true), isEmpty);
      expect(
        judge.follow(4, 3, followed: (ayah, word) => ayah != 3 || word > 3),
        isEmpty,
      );
    });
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
    TasmeeProgress start() => TasmeeProgress(
      quran,
      const Passage(surah: 112, fromAyah: 1, toAyah: 4),
    );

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
      p.apply(TilawaEvent.parse(reader.say([..._read(0, 7), ..._read(8, 12)])));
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

    group('in the order of the ayahs', () {
      void silences(TasmeeProgress p) {
        for (var i = 0; i < 4; i++) {
          p.apply(TilawaEvent.parse(reader.silence()));
        }
      }

      test('a later ayah is not gone to, and he is told where he left', () {
        final p = start();
        p.apply(TilawaEvent.parse(reader.say(_read(0, 4))));
        p.apply(at(1, 4));
        expect(p.strayed, isNull);
        p.apply(TilawaEvent.parse(reader.say(_read(10, 15))));
        p.apply(at(4, 4));
        p.apply(at(4, 5));
        silences(p);
        expect(p.strayed, (ayah: 2, to: 4));
        expect(p.currentAyah, 1);
        expect(p.revealed.where((w) => w.ayah > 1), isEmpty);
        expect(p.errors.values.single.ayah, 2);

        // Back at the one he left, it goes on, and nothing shows before it is
        // said.
        p.apply(TilawaEvent.parse(reader.say(_read(4, 6))));
        p.apply(at(2, 2));
        expect(p.strayed, isNull);
        silences(p);
        expect(p.revealed.where((w) => w.ayah > 2), isEmpty);
        p.apply(TilawaEvent.parse(reader.say(_read(6, 10))));
        p.apply(at(3, 4));
        p.apply(TilawaEvent.parse(reader.say(_read(10, 15))));
        p.apply(at(4, 5));
        silences(p);
        expect(p.currentAyah, 4);
        expect(p.isComplete, isTrue);
        expect(p.errors, isEmpty);
      });

      test('he may begin at any ayah, and go back to any', () {
        final p = start();
        p.apply(TilawaEvent.parse(reader.say(_read(6, 10))));
        p.apply(at(3, 4));
        silences(p);
        expect(p.currentAyah, 3);
        expect(p.strayed, isNull);
        p.apply(TilawaEvent.parse(reader.say(_read(0, 4))));
        p.apply(at(1, 4));
        silences(p);
        expect(p.currentAyah, 1);
        expect(p.strayed, isNull);
      });

      test('who reads of another surah is told so until he comes back', () {
        TilawaEvent far(int word) {
          final ref = {'surah': 2, 'ayah': 255, 'word': word};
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

        final p = start();
        // Nothing of the passage was heard yet: it is no leaving of it.
        for (var word = 1; word < 6; word++) {
          p.apply(far(word));
        }
        expect(p.strayed, isNull);
        p.apply(TilawaEvent.parse(reader.say(_read(0, 4))));
        p.apply(at(1, 4));
        p.apply(far(40));
        p.apply(far(41));
        expect(p.strayed, isNull);
        final revision = p.revision;
        p.apply(far(42));
        expect(p.strayed, (ayah: 2, to: null));
        expect(p.revision, greaterThan(revision));
        expect(p.currentAyah, 1);
        p.apply(TilawaEvent.parse(reader.say(_read(4, 6))));
        p.apply(at(2, 2));
        expect(p.strayed, isNull);
        expect(p.currentAyah, 2);
        // Alike words are heard elsewhere too, while he reads on here.
        p.apply(far(40));
        p.apply(far(41));
        p.apply(TilawaEvent.parse(reader.say(_read(6, 10))));
        p.apply(far(42));
        expect(p.strayed, isNull);
      });

      test('a word left out on the way is no leaving of the order', () {
        final p = start();
        p.apply(TilawaEvent.parse(reader.say([..._read(0, 7), ..._read(8, 10)])));
        p.apply(at(3, 4));
        silences(p);
        expect(p.errors.values.single.kind, 'omitted_word');
        p.apply(TilawaEvent.parse(reader.say(_read(10, 15))));
        p.apply(at(4, 5));
        silences(p);
        expect(p.strayed, isNull);
        expect(p.currentAyah, 4);
        expect(p.reachedEnd, isTrue);
      });

      test('words of the ayah after next are not written', () {
        final p = start();
        p.apply(TilawaEvent.parse(reader.say(_read(0, 4))));
        p.apply(at(1, 4));
        // The engine takes the first sound after an ayah for the next one.
        p.apply(at(2, 1));
        p.apply(TilawaEvent.parse(reader.say(_read(6, 9))));
        p.apply(at(3, 2));
        p.apply(at(3, 3));
        silences(p);
        expect(p.revealed.where((w) => w.ayah > 2), isEmpty);
        expect(p.currentAyah, lessThan(3));
        p.apply(TilawaEvent.parse(reader.say(_read(4, 6))));
        p.apply(at(2, 2));
        p.apply(TilawaEvent.parse(reader.say(_read(6, 10))));
        p.apply(at(3, 4));
        silences(p);
        expect(p.currentAyah, 3);
        expect(p.revealed, contains((ayah: 3, token: 3)));
      });

      test('the next ayah waits for one left in its middle', () {
        final p = start();
        p.apply(TilawaEvent.parse(reader.say(_read(0, 8))));
        p.apply(at(1, 4));
        p.apply(at(2, 2));
        p.apply(at(3, 2));
        p.apply(TilawaEvent.parse(reader.say(_read(11, 15))));
        p.apply(at(4, 4));
        p.apply(at(4, 5));
        silences(p);
        expect(p.currentAyah, 3);
        expect(p.revealed.where((w) => w.ayah > 3), isEmpty);
        expect(p.strayed, (ayah: 3, to: 4));
        p.apply(TilawaEvent.parse(reader.say(_read(6, 15))));
        p.apply(at(3, 4));
        p.apply(at(4, 5));
        silences(p);
        expect(p.currentAyah, 4);
        expect(p.strayed, isNull);
        expect(p.errors, isEmpty);
      });

      test('one word left out at the end is marked, and he goes on', () {
        final p = start();
        p.apply(TilawaEvent.parse(reader.say(_read(0, 5))));
        p.apply(at(1, 4));
        // Of an ayah of two words, the second.
        p.apply(TilawaEvent.parse(reader.say(_read(6, 10))));
        p.apply(at(3, 4));
        silences(p);
        expect(p.errors.values.single.kind, 'omitted_word');
        expect(p.errors.values.single.ayah, 2);
        expect(p.currentAyah, 3);
        expect(p.strayed, isNull);
      });

      test('a later ayah said with a word missing is not gone to either', () {
        final p = start();
        p.apply(TilawaEvent.parse(reader.say(_read(0, 4))));
        p.apply(at(1, 4));
        p.apply(TilawaEvent.parse(reader.say([..._read(10, 12), ..._read(13, 15)])));
        p.apply(at(4, 5));
        silences(p);
        expect(p.currentAyah, 1);
        expect(p.revealed.where((w) => w.ayah > 1), isEmpty);
        // The word he left out there is no mistake of his place.
        expect(p.errors.values.where((m) => m.ayah > 2), isEmpty);
      });
    });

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

    test('so it does where our judge hears nothing of it', () {
      final p = start();
      p.apply(TilawaEvent.parse(reader.say(_read(0, 3))));
      p.apply(at(1, 3));
      p.apply(at(1, 4));
      p.apply(TilawaEvent.parse(reader.silence()));
      p.apply(TilawaEvent.parse(reader.silence()));
      p.apply(TilawaEvent.parse(reader.silence()));
      p.apply(TilawaEvent.parse(reader.silence()));
      p.settle();
      expect(p.shows((ayah: 1, token: 7)), isTrue);
    });

    group('after a rest', () {
      const next = (ayah: 2, token: 0);
      TasmeeProgress rested() {
        final p = start();
        p.apply(TilawaEvent.parse(reader.say(_read(0, 4))));
        p.apply(at(1, 4));
        p.apply(TilawaEvent.parse(reader.silence()));
        p.apply(TilawaEvent.parse(reader.silence()));
        // The first sound he says is enough for the engine to go on.
        p.apply(at(2, 1));
        return p;
      }

      test('the next word waits while the ayah is said again', () {
        final p = rested();
        expect(p.shows(next), isFalse);
        // Not even a long vowel shows it.
        expect(p.settle(), isFalse);
        expect(p.shows(next), isFalse);
        p.apply(TilawaEvent.parse(reader.say(_read(0, 2))));
        expect(p.shows(next), isFalse);
        p.apply(at(1, 2));
        expect(p.coming, isNull);
        expect(p.revealed, isNot(contains(next)));
        p.apply(TilawaEvent.parse(reader.say(_read(2, 4))));
        p.apply(at(1, 4));
        p.apply(TilawaEvent.parse(reader.say(_read(4, 5))));
        p.apply(at(2, 1));
        expect(p.shows(next), isTrue);
      });

      test('it shows once he goes on with it', () {
        final p = rested();
        p.apply(TilawaEvent.parse(reader.say(_read(4, 5))));
        expect(p.shows(next), isTrue);
      });

      test('the engine alone does not go past an ayah nothing is heard of', () {
        final p = rested();
        p.apply(at(2, 2));
        p.apply(at(3, 1));
        expect(p.shows(next), isFalse);
        // The first of them is the one to say, after the last that shows.
        expect(p.coming, next);
        expect(p.place, (ayah: 1, token: 7));
        p.apply(at(3, 2));
        expect(p.currentAyah, 2);
        expect(p.revealed.where((w) => w.ayah > 2), isEmpty);
        p.apply(TilawaEvent.parse(reader.say(_read(4, 6))));
        p.apply(at(2, 2));
        expect(p.shows(next), isTrue);
      });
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

    test('what the engine takes for left out is not asked', () {
      // It looks for the reader from the beginning on, wherever he begins.
      final p = start();
      p.apply(TilawaEvent.parse(reader.say(_read(6, 9))));
      expect(p.apply(skip(1)), isFalse);
      expect(p.apply(skip(2)), isFalse);
      expect(p.apply(skip(4)), isFalse);
      p.apply(TilawaEvent.parse(reader.say(_read(9, 15))));
      p.apply(TilawaEvent.parse(reader.silence()));
      p.apply(TilawaEvent.parse(reader.silence()));
      expect(p.errors, isEmpty);
      expect(p.corrected, isEmpty);
      expect(p.followed, 9);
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

    test('an end forgotten is one mistake, until he goes back to it', () {
      final p = start();
      p.apply(TilawaEvent.parse(reader.say(_read(0, 10))));
      final left = reader.at * 40;
      p.apply(TilawaEvent.parse(reader.say(['زuلزiلaت', 'لءaرضu'])));
      expect(p.errors, isEmpty);
      expect(p.close(leftMs: left, after: true), isTrue);
      expect(p.errors.values.single, (
        ayah: 4,
        token: 0,
        kind: 'skipped_passage',
      ));
      expect(p.revealed, hasLength(10));
      expect(p.score, 66);

      p.continueFrom(4, back: true);
      expect(p.errors, hasLength(1));
      reader = _Reader(_words.sublist(10));
      p.apply(TilawaEvent.parse(reader.say(_read(10, 15))));
      p.apply(TilawaEvent.parse(reader.silence()));
      p.apply(TilawaEvent.parse(reader.silence()));
      Map<String, int> at(int word) => {'surah': 112, 'ayah': 4, 'word': word};
      // The engine may take the first word for one of the ayah before.
      p.apply(
        TilawaEvent.parse(
          jsonEncode({
            'type': 'position',
            'timeMs': 10,
            'state': 'locked',
            'referenceVersion': 'ref-v3',
            'observed': [
              {
                'word': at(5),
                'span': {'start': at(2), 'end': at(5)},
                'confidence': .9,
                'cost': 0,
                'per': 0,
              },
            ],
          }),
        ),
      );
      expect(p.errors, isEmpty);
      expect(p.corrected, hasLength(1));
      expect((p.isComplete, p.score), (true, 100));
    });

    test('an end he had read before he listened is not forgotten', () {
      final p = start();
      p.apply(TilawaEvent.parse(reader.say(_read(0, 15), rest: 16)));
      p.continueFrom(1);
      reader = _Reader();
      p.apply(TilawaEvent.parse(reader.say(_read(0, 10))));
      final left = reader.at * 40;
      p.apply(TilawaEvent.parse(reader.say(['زuلزiلaت', 'لءaرضu'])));
      expect(p.close(leftMs: left, after: true), isFalse);
      expect(p.isComplete, isTrue);
    });

    test('a new round after listening starts a new judge', () {
      final p = start();
      p.apply(TilawaEvent.parse(reader.say([..._read(0, 7), ..._read(8, 10)])));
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
        allOf(
          contains('type: "sounds"'),
          contains('type: "place"'),
          contains('CLOSEST = '),
        ),
      );
    } else {
      expect(
        File('.github/workflows/ios-ipa.yml').readAsStringSync(),
        contains('tooling/tilawa/patch_engine.py'),
      );
    }
    final lock = File('pubspec.lock').readAsStringSync().replaceAll('\r', '');
    expect(
      RegExp(
        r'name: tilawa_sdk\n(?:.*\n){3}\s+version: "(.*)"',
      ).firstMatch(lock)?.group(1),
      '2.4.0',
      reason: 'patch the new engine too: tooling/tilawa/patch_engine.py',
    );
  });
}
