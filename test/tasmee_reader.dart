import 'dart:convert';

const _tokens = '|ءبتثجحخدذرزسشصضطظعغفقكلمنهويںaiuAIU~';

/// The engine hearing [words] clearly: each sound for one frame, then silence.
class TasmeeReader {
  TasmeeReader(this.passage, [this.second = false]);

  /// Each word with its ayah and its place there, as the engine writes it.
  final List<(int, int, String)> passage;

  /// Whether the last layer of the engine's model is told too.
  final bool second;

  /// How many moments of 40 ms were heard.
  int at = 0;
  bool _named = false;

  String silence() => say(const [], rest: 8);

  /// [clearly]: the same words, letter for letter, as the second ear hears
  /// them. Without it that ear tells nothing.
  String say(List<String> words, {int rest = 0, List<String>? clearly}) {
    final frames = StringBuffer(), top = StringBuffer();
    var count = 0;
    void frame(int sound, [int? second]) {
      for (var j = 0; j < 38; j++) {
        frames.writeCharCode(256 + (j == sound ? 1 : 700));
      }
      for (var c = 0; c < 5; c++) {
        top
          ..writeCharCode(256 + ((second ?? sound) + c) % 38)
          ..writeCharCode(256 + (c == 0 ? 9900 : 10));
      }
      count++;
    }

    for (final (n, word) in words.indexed) {
      for (final (k, letter) in word.split('').indexed) {
        frame(
          _tokens.indexOf(letter) + 1,
          _tokens.indexOf(clearly?[n][k] ?? letter) + 1,
        );
        frame(0);
      }
      frame(0);
    }
    for (var i = 0; i < rest; i++) {
      frame(0);
    }
    final event = {
      'type': 'sounds',
      'start': at,
      'n': count,
      'frames': '$frames',
      if (second) 'top': '$top',
      if (!_named)
        'words': [
          for (final (ayah, word, text) in passage)
            [
              ayah,
              word,
              [text],
            ],
        ],
    };
    _named = true;
    at += count;
    return jsonEncode(event);
  }
}
