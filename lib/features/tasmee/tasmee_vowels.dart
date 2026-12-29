/// Measures how long the reader holds his long vowels, from the sounds of the
/// engine, some thirty moments in a second.
///
/// The engine measures them too, but a vowel held for long reaches it as two,
/// and it measures the first alone: the longer the vowel, the shorter it seems.
/// Here a vowel lasts until another sound comes.
class HeldVowels {
  static const _long = 'AIU', _kept = 64, _enough = 5;

  /// A vowel is asked for until so long after it ended: some four seconds.
  static const _recent = 125;

  final _said = <_Vowel>[];
  String _last = '';
  int _now = 0;

  /// One moment, in which [sound] was heard, or nothing.
  void hear(String? sound) {
    _now++;
    if (sound == null || sound == _last) return;
    if (_said.lastOrNull case final open? when open.after == null) {
      open
        ..after = sound
        ..to = _now;
    }
    if (_long.contains(sound)) {
      _said.add(_Vowel(sound, _last, _now));
      if (_said.length > _kept) _said.removeAt(0);
    }
    _last = sound;
  }

  /// Whether the vowel of a word that is to be held long was held so just now.
  /// [written] is the word as the engine writes it.
  bool heldLong(String written) {
    final lasted = [
      for (final vowel in _said)
        if (vowel.to != null && vowel.after != '|') vowel.to! - vowel.from,
    ]..sort();
    if (lasted.length < _enough) return false;
    // Most long vowels are the natural ones, by which the others are measured.
    final natural = lasted[lasted.length ~/ 2];
    final inside = [
      for (var i = 1; i < written.length - 1; i++)
        if (_long.contains(written[i])) i,
    ];
    // Before a hamza, or else before a doubled letter: that is the first one.
    final before = inside.where((i) => written[i + 1] == 'ء');
    final asked = before.isEmpty ? inside.take(1) : before;
    return asked.isNotEmpty &&
        asked.every((i) {
          final vowel = _said.reversed
              .where((v) => v.sound == written[i] && v.before == written[i - 1])
              .where((v) => v.after == null || v.after == written[i + 1])
              .firstOrNull;
          if (vowel == null || _now - (vowel.to ?? _now) > _recent) return false;
          final held = (vowel.to ?? _now) - vowel.from;
          return held >= natural * (before.isEmpty ? 2.5 : 1.6);
        });
  }
}

class _Vowel {
  _Vowel(this.sound, this.before, this.from);
  final String sound, before;
  final int from;
  String? after;
  int? to;
}
