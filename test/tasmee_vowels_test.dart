import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_vowels.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

import 'tasmee_reader.dart';

/// Al-Fatihah from its fifth ayah, as the engine writes it.
const _words = [
  (6, 1, 'ءiهدiنa'),
  (6, 2, 'صصiرAطa'),
  (6, 3, 'لمuستaقIم'),
  (7, 1, 'صiرAطa'),
  (7, 2, 'لaذIنa'),
  (7, 3, 'ءaنعaمتa'),
  (7, 4, 'عaلaيهiم'),
  (7, 5, 'غaيرi'),
  (7, 6, 'لمaغضUبi'),
  (7, 7, 'عaلaيهiم'),
  (7, 8, 'وaلa'),
  (7, 9, 'ضضAللIن'),
];

void main() {
  /// Says [word], each long vowel for [natural] moments, the first for [first].
  void say(HeldVowels vowels, String word, {int natural = 7, int? first}) {
    var held = first;
    for (final letter in word.split('')) {
      final long = 'AIU'.contains(letter);
      for (var i = 0; i < (long ? held ?? natural : 2); i++) {
        vowels.hear(letter);
      }
      if (long) held = null;
      vowels.hear(null);
    }
  }

  HeldVowels reader() {
    final vowels = HeldVowels();
    for (final word in ['صiرAطa', 'لaذIنa', 'مaغضUبi', 'قAلa', 'كAنU', 'فIهA']) {
      say(vowels, word);
    }
    return vowels;
  }

  test('a vowel is long beside the others of the same reader', () {
    for (final (held, long) in [(7, false), (12, false), (20, true), (60, true)]) {
      final vowels = reader();
      say(vowels, 'ضضAللIن', first: held);
      expect(vowels.heldLong('ضضAللIن'), long, reason: '$held moments');
    }
  });

  test('a vowel heard as several is one, until another sound comes', () {
    final vowels = reader();
    for (final letter in ['ض', null, 'A', null, null, 'A', 'A', null, 'A']) {
      for (var i = 0; i < 4; i++) {
        vowels.hear(letter);
      }
    }
    // Asked while it is still being held, too.
    expect(vowels.heldLong('ضضAللIن'), isTrue);
    vowels.hear('ل');
    expect(vowels.heldLong('ضضAللIن'), isTrue);
  });

  test('before a hamza it need not be held as long', () {
    for (final (held, long) in [(8, false), (13, true)]) {
      final vowels = reader();
      say(vowels, 'جAءa', first: held);
      expect(vowels.heldLong('جAءa'), long);
    }
  });

  test('another word, or one said long ago, is not taken for it', () {
    final vowels = reader();
    say(vowels, 'ضضAللIن', first: 40);
    expect(vowels.heldLong('حAققaتu'), isFalse);
    expect(vowels.heldLong(''), isFalse);
    for (var i = 0; i < 200; i++) {
      vowels.hear(null);
    }
    expect(vowels.heldLong('ضضAللIن'), isFalse);
  });

  test('of a reader hardly heard yet nothing is said', () {
    final vowels = HeldVowels();
    say(vowels, 'ضضAللIن', first: 40);
    expect(vowels.heldLong('ضضAللIن'), isFalse);
  });

  test('in the session a vowel held long is not told as shortened', () {
    final quran = TasmeeQuran(
      File('assets/data/quran-uthmani.txt').readAsBytesSync(),
      File('assets/data/tasmee-word-index.json').readAsStringSync(),
    );
    for (final held in [true, false]) {
      final session = TasmeeProgress(
        quran,
        const Passage(surah: 1, fromAyah: 6, toAyah: 7),
        tajweed: true,
      );
      final reader = TasmeeReader(_words);
      for (final (_, _, text) in _words) {
        // Here every sound lasts two moments, so a held one is said again.
        final word = held ? text.replaceFirst('ضضA', 'ضضAAAAAAAAAAAA') : text;
        session.apply(TilawaEvent.parse(reader.say([word])));
      }
      final told = session.apply(
        TilawaEvent.parse(
          jsonEncode({
            'type': 'checker',
            'state': 'confirmed',
            'id': 'p',
            'timeMs': 50,
            'confidence': .95,
            'errorClass': 'madd_natural',
            'expected': 'ضضAللIن',
            'location': {'surah': 1, 'ayah': 7, 'word': 9},
          }),
        ),
      );
      expect(told, !held);
      expect(session.errors.isEmpty, held);
    }
  });
}
