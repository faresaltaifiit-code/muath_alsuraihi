import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'tasmee_vowels.dart';

typedef JudgedWord = ({
  String id,
  int ayah,
  int word,

  /// False once it has been read after all.
  bool missed,

  /// Whether it never was a mistake, so that nothing was corrected either.
  bool undone,
  String kind,
  String expected,
  String heard,

  /// The word the reader went on from, after a whole passage left out.
  ({int ayah, int word}) resumed,
});

/// From the moment a voice was heard again after a rest, in moments of 40 ms.
typedef Breath = ({int from, int to});

/// Decides by itself which words of the passage were read.
///
/// The engine says how likely each sound is in every 40 ms. Over those the
/// judge looks for the best single way through the passage, in which a word is
/// read, left out, or replaced by something else, and in which the reader may
/// go back. A word is missed only when leaving it out explains the sounds much
/// better than reading it does.
///
/// On 195 minutes of 57 ordinary recordings with 496 known mistakes, half of
/// them never used in choosing the costs, it raised a small part of the false
/// alerts the engine raises and missed fewer mistakes. In 26 minutes of one
/// quick reader the second ear took its unfair marks from about 53 to 16.
class TasmeeJudge {
  /// How long the reader holds his long vowels.
  final vowels = HeldVowels();

  static const _symbols = 38;
  static const _tokens = '|ءبتثجحخدذرزسشصضطظعغفقكلمنهويںaiuAIU~';

  List<_Word>? _words;
  late _Path _path;
  final _rows = <Float32List>[]; // One more column: the likeliest sound.

  /// The same moments as a second ear hears them: the last layer of the
  /// engine's model. Where sounds blur it hears more, but also what should have
  /// been said and was not. So it finds no mistakes: it is asked before one is
  /// told.
  final _again = <Float32List>[];

  /// How much had been heard when each was found to have been read after all.
  final _cleared = <int, int>{};
  int _next = 0;
  int? _offset;
  final _open = <int, JudgedWord>{};
  final _index = <(int, int), int>{};

  /// How much had been heard when each was first held missed.
  final _since = <int, int>{};

  /// How much had been heard when each first seemed missed.
  final _seen = <int, int>{};

  /// How much more must be heard before a word that seems missed is.
  static const _sure = 6;

  /// Passages left out that the reader was told of.
  final _passages = <_Passage>[];

  /// Words said that are not of the passage, by the word he went on with.
  final _added = <int, JudgedWord>{};

  /// How near each such stretch is to the text around it.
  final _nearness = <String, double>{};

  /// Words of an ayah he jumped to and left again, until he comes to them.
  var _aside = const <int>{};

  /// Words read, and gone well past.
  final _read = <int>{};
  int _ids = 0, _away = 0;

  /// How long after a word it counts as read though none has followed it.
  static const _settled = 12; // About half a second.

  /// The words read, once the reader has gone on past them or paused.
  final heard = <({int ayah, int word})>{};

  bool get isReady => _words != null;

  /// Whether a `sounds` event holds a voice and not silence alone: the engine
  /// sends them all the while the microphone is open.
  static bool hasVoice(String json) {
    final event = jsonDecode(json) as Map<String, dynamic>;
    final text = event['frames'] as String;
    var voiced = 0;
    for (var from = 0; from + _symbols <= text.length; from += _symbols) {
      // The smaller the number, the likelier the sound.
      final quiet = math.min(text.codeUnitAt(from), text.codeUnitAt(from + 1));
      for (var j = 2; j < _symbols; j++) {
        if (text.codeUnitAt(from + j) < quiet) {
          if (++voiced == 3) return true;
          break;
        }
      }
    }
    return false;
  }

  /// Takes one `sounds` event of the engine and returns what changed.
  List<JudgedWord> hear(String json) {
    final event = jsonDecode(json) as Map<String, dynamic>;
    if (event['words'] case final List<dynamic> words when _words == null) {
      final list = <_Word>[];
      for (final [ayah as int, word as int, forms as List]
          in words.cast<List<dynamic>>()) {
        _index[(ayah, word)] = list.length;
        list.add(_Word(ayah, word, _forms(forms.cast<String>())));
      }
      if (list.isEmpty) return const [];
      final written = <String, int>{};
      for (final (at, word) in list.indexed) {
        // Its end may be read otherwise before another word.
        final forms = word.forms.map((form) => _text(form).replaceAll('ں', 'ن'));
        word.like = forms.map((form) => written[form]).nonNulls.firstOrNull ?? at;
        for (final form in forms) {
          written[form] ??= word.like;
        }
      }
      _words = list;
      _path = _Path(list, _rows);
    }
    if (_words == null) return const [];
    final text = event['frames'] as String;
    final start = event['start'] as int, count = event['n'] as int;
    final top = switch (event['top']) {
      final String top when top.length == count * _kept * 2 => top,
      _ => '',
    };
    _offset ??= start;
    for (var k = 0; k < count; k++) {
      final at = start + k - _offset!;
      if (at < _next) continue; // Heard already.
      while (_next < at) {
        _add(null, '', 0); // Nothing is known of these.
      }
      _add(text, top, k);
    }
    final changes = _changes();
    _letGo();
    return changes;
  }

  /// Forgets the sounds behind the stretch the path looks at, which are not
  /// asked for again: a long surah would fill the phone's memory with them.
  void _letGo() {
    final until = math.min(_path.start, _rows.length - _recent) - _around;
    for (; _gone < until; _gone++) {
      _rows[_gone] = _forgotten;
      if (_gone < _again.length) _again[_gone] = _forgotten;
    }
  }

  int _gone = 0;
  static final _forgotten = Float32List(_symbols + 1)
    ..fillRange(0, _symbols + 1, -9);

  /// Where the reader is looked for anew: in the last ten seconds. And how much
  /// before a gap is laid over the words around it too.
  static const _recent = 250, _around = 24;

  /// The engine's place, and the first word it heard there. The path sees a
  /// stretch of the passage only, so a reader who jumps far beyond it is found
  /// again by the engine.
  /// [followed] tells the words it has followed him through so far.
  List<JudgedWord> follow(
    int ayah,
    int word, {
    (int, int)? since,
    bool Function(int ayah, int word)? followed,
  }) {
    final at = _index[(ayah, word)];
    if (at == null || _words == null) return const [];
    if (_path.sees(at)) {
      _away = 0;
      if (followed != null) return _lost(at, followed);
    } else if (++_away >= 2) {
      _away = 0;
      _leaveOut(at);
      _left = at > _path.place ? _leftOff() : null;
      _weighed = 0;
      // Where he went on tells what he left out. Who only began there may have
      // begun with any word of it.
      final first = _left == null ? at : _index[since] ?? at;
      final near = first <= at && at - first < 40;
      _path.seat(
        math.max(0, _rows.length - _recent),
        math.max(0, (near ? first : at) - 2),
        jumped: true,
      );
    }
    return const [];
  }

  /// So long without a word of the passage, the path has lost the reader.
  static const _long = 120; // About four seconds.

  /// The passage left out by a reader who says other words in its place, so
  /// many that the path takes all since then for something else. The engine
  /// found him again [at] a word further on, and never followed him through
  /// what is between.
  List<JudgedWord> _lost(int at, bool Function(int ayah, int word) followed) {
    final row = _path.last[_path.place];
    if (row == null || at <= _path.place || _rows.length - row < _long) {
      return const [];
    }
    bool known(int i) => followed(_words![i].ayah, _words![i].word);
    var to = at;
    while (to > _path.place && known(to)) {
      to--;
    }
    var from = to++;
    if (at - to < _onward - 1) return const [];
    while (from > _path.place && !known(from)) {
      from--;
    }
    from++;
    if (to - from < 4 ||
        _passages.any((old) => from < old.to && to > old.from)) {
      return const [];
    }
    final gap = (
      from: from,
      to: to,
      heard: '',
      opening: false,
      start: row,
      end: _rows.length,
    );
    if (_again.length == _rows.length && _readThrough(gap)) return const [];
    // So quick, the sounds blur until none of his own words are known.
    final said = _path.said(math.max(row, _gone), _rows.length);
    if (said.length > (_rows.length - row) * _Path._quickest) return const [];
    _passages.add(_Passage(from, from, to));
    _since[from] = _rows.length;
    _path.seat(math.max(0, _rows.length - _recent), to, jumped: true);
    return [
      for (var i = from; i < to; i++) ...[
        if (_open.containsKey(i)) _corrected(i, undone: true),
        // Told already of what he said in its place: that is one mistake.
        if (_strayed.contains(i) && _added.containsKey(i))
          _corrected(i, from: _added, undone: true),
      ],
      _open[from] = _missed(
        _words![from],
        'skipped_passage',
        resumed: _ref(to),
      ),
    ];
  }

  /// Mistakes asked about again, each by the moment he went back.
  final _asked = <(int, int)>{};

  /// Mistakes said right by a reader who went back to them, where the path
  /// heard him only from the next words on. The second ear is asked whether it
  /// heard the word itself.
  Iterable<JudgedWord> _saidAgain() sync* {
    if (_again.length < _rows.length) return;
    for (final (:word, :row) in _path.returns) {
      for (var at = word - 1; at >= word - 3; at--) {
        if (_open[at]?.kind case null || 'skipped_passage') continue;
        if ((_since[at] ?? row) >= row || !_asked.add((at, row))) continue;
        final path = _Path(
          _words!,
          _again,
          from: math.max(_since[at]!, row - _long),
          first: math.max(0, at - 1),
        )..read((_) => true);
        if (!path.last.containsKey(at)) continue;
        _cleared[at] = _rows.length;
        yield _corrected(at);
      }
    }
  }

  /// The word after the last one read when the reader was found far ahead of
  /// it, and the moment, until it is sure that he goes on there.
  ({int word, int row})? _left;
  int _weighed = 0;

  /// Who chose a whole surah may begin in the middle of it. Until then a word
  /// here and there seemed read, but never several in a row.
  ({int word, int row})? _leftOff() {
    final read = _path.inOrder;
    for (var k = read.length - 1; k >= _inRow - 1; k--) {
      if (!_follow(read, k)) continue;
      final word = _words![read[k].word].word;
      // They may be the first words of the ayah he jumped to.
      final last = word > 4 ? k : k - word;
      if (last < 0 || read[last].word != read[k].word - (k - last)) return null;
      return (word: read[last].word + 1, row: read[last].to);
    }
    return null;
  }

  static const _inRow = 4;

  /// So many in a row tell that he reads on in another ayah.
  static const _onward = 3;

  /// Whether the word heard at [k] was the last of several in a row.
  static bool _follow(List<_Heard> read, int k) {
    for (var i = 1; i < _inRow; i++) {
      if (read[k - i].word != read[k].word - i) return false;
    }
    return true;
  }

  /// The passage left out by a jump the path did not see, once several words
  /// are read after it. What was read of it before is not left out.
  List<JudgedWord> _jumpedOver() {
    if (_left == null) return const [];
    final read = _path.inOrder;
    final k = [
      for (var k = _inRow - 1; k < read.length; k++)
        if (_follow(read, k)) k,
    ].firstOrNull;
    if (k == null || read.length <= _weighed) return const [];
    _weighed = read.length;
    final (word: from, :row) = _left!;
    final to = read[k].word - _inRow + 1;
    // Two ayahs may be alike: he may be reading on where he was.
    final on = _Path(
      _words!,
      _again.length < _rows.length ? _rows : _again,
      from: math.max(0, row - _around),
      first: math.max(0, from - 2),
    )..read((_) => true);
    final here = read.length - k + _inRow - 1;
    final there = on.last.keys.where((i) => i >= from && i < from + here * 2);
    if (there.length * 2 > here) return const [];
    _left = null;
    final left = {
      for (var i = from; i < to; i++)
        if (!heard.contains(_ref(i))) i,
    };
    if (left.length < 4 ||
        _passages.any((old) => left.first >= old.from && left.first < old.to)) {
      return const [];
    }
    final at = left.first, word = _words![at], after = _words![to];
    // What he went on with was first taken for the next words, said wrong.
    final taken = [
      for (final i in left)
        if (_open.containsKey(i)) _corrected(i, undone: true),
    ];
    _passages.add(_Passage(at, at, to)..left.retainAll(left));
    _since[at] = _rows.length;
    return [
      ...taken,
      _open[at] = _missed(
        word,
        'skipped_passage',
        resumed: (ayah: after.ayah, word: after.word),
      ),
    ];
  }

  JudgedWord _missed(
    _Word word,
    String kind, {
    String heard = '',
    required ({int ayah, int word}) resumed,
  }) => (
    id: 'judge${_ids++}',
    ayah: word.ayah,
    word: word.word,
    missed: true,
    undone: false,
    kind: kind,
    expected: _text(word.forms.first),
    heard: heard,
    resumed: resumed,
  );

  /// The reader has gone on to another surah, [ms] into the recording, without
  /// reading this one to its end. What was taken since then for words of it is
  /// given back. To the surah [after] it he went on by heart: an end that is
  /// short, and shorter than what he read, was forgotten. Who stops far from it
  /// chose to.
  List<JudgedWord> leave(num ms, {required bool after}) {
    final words = _words;
    if (words == null) return const [];
    final row = ms ~/ 40 - _offset!;
    final later = {
      for (final MapEntry(key: at, value: until) in _path.last.entries)
        if (until > row) at,
    };
    // Without a pause the end of the one blurs with the start of the next.
    final until = row + _settled;
    if (until > _path.start && until < _rows.length) {
      _rows.length = _next = until;
      if (_again.length > until) _again.length = until;
      _path.again();
    }
    final read = _path.inOrder;
    if (read.isNotEmpty && !_path.ended) read.removeLast();
    while (read.isNotEmpty && read.last.from > row - _sure ~/ 2) {
      read.removeLast();
    }
    var top = _path.before;
    for (final (:word, from: _, to: _) in read) {
      top = math.max(top, word + 1);
      if (!_open.containsKey(word)) heard.add(_ref(word));
    }
    final out = [
      for (final at in _open.keys.toList())
        if (at >= top && (_since[at] ?? 0) > row) _corrected(at, undone: true),
      // What was no word of this one was already of the other.
      for (final at in _strayed)
        if (_added.containsKey(at) && _since[at]! > row)
          _corrected(at, from: _added, undone: true),
    ];
    for (final at in later) {
      if (at >= top) heard.remove(_ref(at));
    }
    var from = words.length;
    while (from > top && !heard.contains(_ref(from - 1))) {
      from--;
    }
    if (from == words.length ||
        words.length - from >= heard.length ||
        words.last.ayah - words[from].ayah >= 3) {
      return out;
    }
    final start = read.isEmpty ? _path.start : read.last.to;
    final gap = (
      from: from,
      to: words.length,
      heard: _path.said(start, _rows.length),
      opening: false,
      start: start,
      end: _rows.length,
    );
    if (_blurred(gap) || _misheard(gap)) {
      heard.addAll([for (var i = from; i < words.length; i++) _ref(i)]);
    } else if (after) {
      out.add(
        _missed(
          words[from],
          'skipped_passage',
          resumed: (ayah: words.last.ayah + 1, word: 1),
        ),
      );
    }
    return out;
  }

  ({int ayah, int word}) _ref(int at) =>
      (ayah: _words![at].ayah, word: _words![at].word);

  /// The few words heard of an ayah he then jumped away from were those of the
  /// ayah he jumped to.
  void _leaveOut(int to) {
    final words = _words!, ayah = words[_path.place].ayah;
    if (to <= _path.place || words[to].ayah == ayah) return;
    if (words[_path.place].word > 4) return;
    for (var i = _path.place; i >= 0 && words[i].ayah == ayah; i--) {
      _path.last.remove(i);
      heard.remove((ayah: ayah, word: words[i].word));
    }
  }

  /// Whether this word has been said to its end. The engine names a word from
  /// its first sound, and often with the end of the one before it.
  bool saidWhole(int ayah, int word) {
    final at = _index[(ayah, word)];
    if (at == null || _words == null) return true;
    if (_path.astray.contains(_path.place) && !_path.last.containsKey(at)) return false;
    if (at != _path.place) return at < _path.place;
    // Its last sound may be swallowed: then the pause after it tells.
    return _path.last.containsKey(at) && (_path.ended || _quiet >= _paused);
  }

  /// Whether the reader may be saying something again, and not going on with
  /// this word, which he was followed to in that [breath]: nothing of it was
  /// heard, nor, until then, of the words before it.
  bool doubts(int ayah, int word, Breath breath) {
    final at = _index[(ayah, word)];
    if (at == null || _words == null) return false;
    if (_path.last.containsKey(at)) return false;
    // The word he said again stands after this one too.
    if (strays) return true;
    if (at < _path.place) return false;
    bool heard(int before) {
      final last = _path.last[before] ?? 0;
      return last > breath.from && last <= breath.to;
    }

    return !heard(at - 1) && !heard(at - 2);
  }

  /// Whether the reader has really come to this ayah, and did not only say
  /// again a word that stands in it too.
  bool cameTo(int ayah) => _words == null || _path.cameTo >= ayah;
  int get lastAyah => _words == null ? 0 : _path.cameTo;

  /// Whether what was heard last may be a word of an ayah he has not come to.
  bool get strays => _words != null && _path.astray.isNotEmpty;

  /// The breath the reader is in as he is followed to this [word] of an ayah.
  Breath breath(int word) {
    // Within an ayah a long vowel may leave as long without a sound.
    final rest = word == 1 ? 10 : 25;
    var from = 0, quiet = 0;
    for (var i = _rows.length - 1; i >= _gone && quiet < rest; i--) {
      quiet = _rows[i][_symbols] > _rows[i][0] ? 0 : quiet + 1;
      if (quiet == rest) from = i + rest;
    }
    // The end of a word may be heard in the first sounds after the rest.
    return (from: from + 5, to: _rows.length);
  }

  /// A pause longer than a long vowel leaves without a sound.
  static const _paused = 38; // One and a half seconds.
  int _quiet = 0;

  /// Whether something was added beside this word, as the engine claims.
  bool heardMore(int ayah, int word) {
    final at = _index[(ayah, word)];
    return at != null &&
        !_added.containsKey(at) &&
        (_path.extra.contains(at) || _path.extra.contains(at + 1));
  }

  void _add(String? text, String top, int k) {
    final row = Float32List(_symbols + 1);
    if (text == null) {
      row.fillRange(1, _symbols, -9);
    } else {
      var likeliest = 0;
      for (var j = 0; j < _symbols; j++) {
        row[j] = (256 - text.codeUnitAt(k * _symbols + j)) / 100;
        if (row[j] > row[likeliest]) likeliest = j;
      }
      vowels.hear(likeliest == 0 ? null : _tokens[likeliest - 1]);
      _close(row);
      _quiet = row[_symbols] > row[0] ? 0 : _quiet + 1;
    }
    // Of moments never told the second ear knows as little.
    if (text == null && _again.length == _rows.length) _again.add(row);
    _rows.add(row);
    if (top.isNotEmpty) _again.add(_fromTop(top, k * _kept * 2));
    _next++;
    _path.step();
  }

  /// Silence and the pause between two words are one.
  static void _close(Float32List row) {
    row[0] = math.log(math.exp(row[0]) + math.exp(row[1]));
    row[1] = -9;
    var best = row[0];
    for (var j = 2; j < _symbols; j++) {
      if (row[j] > best) best = row[j];
    }
    row[_symbols] = best;
  }

  /// The second ear names the likeliest sounds of a moment only, each with its
  /// chance. What is left of the chance is shared among the others.
  static const _kept = 5, _least = 5e-5;

  static Float32List _fromTop(String top, int from) {
    final told = <int, double>{};
    var left = 1.0;
    for (var c = from; c < from + _kept * 2; c += 2) {
      final chance = (top.codeUnitAt(c + 1) - 256) / 10000;
      told[top.codeUnitAt(c) - 256] = chance;
      left -= chance;
    }
    final other = math.log(math.max(left / (_symbols - _kept), _least));
    final row = Float32List(_symbols + 1)..fillRange(0, _symbols, other);
    for (final MapEntry(key: sound, value: chance) in told.entries) {
      if (sound < _symbols) row[sound] = math.log(math.max(chance, _least));
    }
    _close(row);
    return row;
  }

  /// Whether the words of a gap were read after all, only unclear. Both ears
  /// are asked how much better the sounds go with leaving them out than with
  /// reading them. The quicker the reader, the more the second one counts, and
  /// the more must speak against him.
  bool _misheard(_Gap gap) {
    if (_again.length < _rows.length) return false;
    if (gap.to - gap.from >= 4) return _readThrough(gap);
    final quick = _path.hurry / _Path._mercy;
    final first = _against(_rows, gap), second = _against(_again, gap);
    return first + second * (1 + quick) <
        quick * (_unsure + _unsureMore * (gap.to - gap.from - 1));
  }

  static const _unsure = 14.0, _unsureMore = 12.0;

  /// Whether a passage that seems left out was read after all: from the word
  /// before it on, all is laid over the text anew as the second ear heard it.
  ///
  /// It is asked for each word of the gap, and is long work where many were left
  /// out, so the answer stands until the next sound.
  bool _readThrough(_Gap gap) {
    final at = (_rows.length, _again.length);
    if (_throughAt != at) {
      _throughAt = at;
      _through.clear();
    }
    return _through[gap] ??= _laidThrough(gap);
  }

  final _through = <_Gap, bool>{};
  (int, int)? _throughAt;

  bool _laidThrough(_Gap gap) {
    final path = _Path(
      _words!,
      _again,
      from: math.max(0, gap.start - _around),
      first: math.max(0, gap.from - 2),
    )..read((_) => true);
    var read = 0;
    for (var i = gap.from; i < gap.to; i++) {
      if (path.last.containsKey(i)) read++;
    }
    return read >= (gap.to - gap.from) * .6;
  }

  /// How much better the sounds go with a gap left out than with it read.
  double _against(List<Float32List> rows, _Gap gap) =>
      _fit(rows, gap, read: false) - _fit(rows, gap, read: true);

  /// How well the sounds go with the words around a gap, its own words [read]
  /// or not, or another word [instead]. What comes before and after is free, and
  /// [alone] the word after is not asked for. The costs are the path's.
  double _fit(
    List<Float32List> rows,
    _Gap gap, {
    required bool read,
    _Word? instead,
    bool alone = false,
  }) {
    const none = _Path._none;
    final words = _words!;
    final parts = [
      if (gap.from > 0) words[gap.from - 1],
      if (instead != null)
        instead
      else if (read)
        ...words.getRange(gap.from, gap.to)
      else
        null,
      if (gap.to < words.length && !alone) words[gap.to],
    ];
    // Each form of a word: its sounds, with the silence that may follow each.
    final sounds = <int>[], chains = <List<(int, int)>>[];
    for (final word in parts) {
      final forms = <(int, int)>[];
      for (final form in word?.forms ?? const <List<int>>[]) {
        final start = sounds.length;
        for (final sound in form) {
          if (sounds.length > start) sounds.add(0);
          sounds.add(sound);
        }
        forms.add((start, sounds.length));
      }
      chains.add(forms);
    }
    var now = Float64List(sounds.length)..fillRange(0, sounds.length, none);
    var then = Float64List(sounds.length);
    // Before each part: a pause, or at either end anything at all.
    final before = Float64List(parts.length + 1)
      ..fillRange(1, parts.length + 1, none);
    final enter = Float64List(parts.length + 1);
    var other = none;
    double leave(int part) {
      var best = none;
      for (final (_, end) in chains[part]) {
        if (now[end - 1] > best) best = now[end - 1];
      }
      return best;
    }

    final until = math.min(rows.length, gap.end + _sure);
    for (var t = math.max(0, gap.start - _around); t < until; t++) {
      final row = rows[t], silence = row[0], anything = row[_symbols];
      for (var i = 0; i <= parts.length; i++) {
        enter[i] = before[i];
        if (i == 0) continue;
        final over = parts[i - 1] == null
            ? math.max(
                other,
                enter[i - 1] -
                    _Path._skip -
                    _Path._more * (gap.to - gap.from - 1),
              )
            : leave(i - 1);
        if (over > enter[i]) enter[i] = over;
      }
      for (var i = 0; i < parts.length; i++) {
        if (parts[i] == null) {
          other =
              math.max(other, enter[i] - _Path._other) + anything - _Path._leak;
        }
        for (final (start, end) in chains[i]) {
          for (var s = start; s < end; s++) {
            var best = now[s];
            final k = s - start, sound = sounds[s];
            if (k == 0) {
              if (enter[i] > best) best = enter[i];
            } else {
              if (now[s - 1] > best) best = now[s - 1];
              if (k.isEven) {
                if (sound != sounds[s - 2] && now[s - 2] > best) {
                  best = now[s - 2];
                }
                if (k >= 4 && _Path._isShortVowel(sounds[s - 2])) {
                  final swallowed = sound != sounds[s - 4]
                      ? math.max(now[s - 3], now[s - 4])
                      : now[s - 3];
                  if (swallowed - _Path._swallow > best) {
                    best = swallowed - _Path._swallow;
                  }
                }
              }
            }
            then[s] =
                best + (k.isOdd ? silence : math.max(row[sound], _Path._floor));
          }
        }
      }
      for (var i = 0; i <= parts.length; i++) {
        before[i] =
            enter[i] + (i == 0 || i == parts.length ? anything : silence);
      }
      (now, then) = (then, now);
    }
    return math.max(
      before.last,
      parts.last == null ? other : leave(parts.length - 1),
    );
  }

  /// Words said to their end: when each began, and the gap it is in where it
  /// had another letter in it.
  final _spelled = <int, ({int from, _Gap? wrong})>{};

  /// Words told of for a letter.
  final _misspelled = <int>{};

  /// The letters that make one word another. The short vowels are asked about
  /// elsewhere.
  static const _letters = 'ءبتثجحخدذرزسشصضطظعغفقكلمنهوي', _drawn = 'AIU';

  /// Letters many readers say alike: no other word is meant by them.
  static const _alike = ['ثستصط', 'ذزدظض', 'قغك', 'جش', 'صسز'];

  /// How much better both ears must hear the other word, the more so the
  /// quicker he reads.
  static const _clear = 3.5, _clearer = 1.2, _clearest = 7.5;

  /// Whether the word last said there has not been heard to its end yet, so
  /// that nothing is known of its letters.
  bool _unspelled(int at) {
    final me = _path.spans[at], known = _spelled[at];
    if (me == null || known != null && (known.from - me.from).abs() < 8) {
      return false;
    }
    final on = _path.place - at, like = _likeBefore(at);
    return on < 0 ||
        on < 2 && !(_quiet >= _settled && _path.ended) ||
        like > 0 && on <= like;
  }

  /// How many words after the first one of an ayah are those of the ayah before
  /// it. Until he is past them he may be saying that one again.
  int _likeBefore(int at) {
    final words = _words!, before = _index[(words[at].ayah - 1, 1)];
    if (words[at].word > 1 || before == null) return 0;
    var like = 0;
    while (before + like + 1 < at &&
        at + like + 1 < words.length &&
        words[at + like + 1].isLike(words[before + like + 1])) {
      like++;
    }
    return like;
  }

  /// The gap of a word that passed for read though another letter was in it.
  /// The way through the passage lets one go, or a mistake would be told
  /// wherever the sounds blur. Here the word is laid over its own sounds
  /// alone, as it is and with each letter heard there in place of its own.
  ///
  /// With one letter of the text changed over 279 right recitations, 68 in 100
  /// such words are told instead of 5, for some four unclear marks in 14000.
  _Gap? _misspoken(int at) {
    final me = _path.spans[at];
    if (me == null || _unspelled(at)) return null;
    final known = _spelled[at];
    if (known != null && (known.from - me.from).abs() < 8) return known.wrong;
    final before = _path.spans[at - 1], next = _path.spans[at + 1];
    final alone =
        _path.place == at || next == null || next.from < me.from;
    final gap = (
      from: at,
      to: at + 1,
      heard: _path.said(me.from, me.to),
      opening: false,
      start: math.max(
        before != null && before.from < me.from ? before.to : 0,
        me.from - _settled,
      ),
      // The costs take in a few moments more.
      end: alone ? me.to : next.to,
    );
    final kept =
        _again.length == _rows.length &&
        (_gone == 0 || gap.start - _around >= _gone);
    final wrong = kept && _otherWord(gap, me, alone: alone) ? gap : null;
    _spelled[at] = (from: me.from, wrong: wrong);
    return wrong;
  }

  bool _otherWord(
    _Gap gap,
    ({int from, int to}) said, {
    required bool alone,
  }) {
    final word = _words![gap.from], form = word.forms.first;
    Set<int> likeliest(List<Float32List> rows, int beside) => {
      for (
        var t = math.max(_gone, said.from - beside);
        t < math.min(rows.length, said.to + beside);
        t++
      )
        _likeliest(rows[t]),
    };
    final heard = likeliest(_rows, 4).union(likeliest(_again, 4))..remove(0);
    final both = likeliest(_rows, 0).intersection(likeliest(_again, 0));
    final enough = _path.hurry >= _Path._mercy
        ? _clearest
        : _clear + _clearer * _path.hurry;
    String letter(int sound) => _tokens[sound - 1];
    bool isLetter(int sound) =>
        _letters.contains(letter(sound)) || _drawn.contains(letter(sound));
    double? first, second;
    for (var k = 0; k < form.length; k++) {
      final own = letter(form[k]);
      // A hamza to begin with is joined to what came before.
      if (!isLetter(form[k]) || k == 0 && own == 'ء') continue;
      // Both ears heard it: nothing need be laid over the sounds.
      if (both.contains(form[k]) &&
          form.where((sound) => sound == form[k]).length == 1) {
        continue;
      }
      final others = _drawn.contains(own) ? _drawn : _letters;
      // The end of a word changes where he stops, or with the one after it.
      final last = !form.skip(k + 1).any(isLetter);
      if (last && own == 'ن') continue;
      for (final sound in heard) {
        final other = letter(sound);
        if (sound == form[k] || !others.contains(other)) continue;
        if (last && 'هت'.contains(own) && 'هت'.contains(other)) continue;
        if (_alike.any((set) => set.contains(own) && set.contains(other))) {
          continue;
        }
        final changed = _Word(word.ayah, word.word, [
          for (final form in word.forms)
            if (k < form.length && form[k] == word.forms.first[k])
              [...form]..[k] = sound,
        ]);
        double fit(List<Float32List> rows, [_Word? instead]) =>
            _fit(rows, gap, read: true, instead: instead, alone: alone);
        first ??= fit(_rows);
        if (fit(_rows, changed) - first <= enough) continue;
        second ??= fit(_again);
        if (fit(_again, changed) - second > enough) return true;
      }
    }
    return false;
  }

  static int _likeliest(Float32List row) {
    var best = 0;
    for (var j = 2; j < _symbols; j++) {
      if (row[j] > row[best]) best = j;
    }
    return best;
  }

  /// He went on after saying several words that are neither here nor anywhere
  /// near: words of another ayah, most often.
  Iterable<JudgedWord> _strange() sync* {
    for (final MapEntry(key: at, value: text) in _path.beside.entries) {
      if (_strayed.contains(at)) continue;
      final old = _added[at];
      if ((old != null) == _isStrange(at, text)) continue;
      yield old == null
          ? _added[at] = _missed(_words![at], 'added_word', heard: text, resumed: _ref(at))
          : _corrected(at, from: _added);
    }
  }

  /// He says words of another place in the middle of the passage and has not
  /// come back: he is told at once. At its end he may be going on to the next.
  Iterable<JudgedWord> _elsewhere() sync* {
    if (_rows.length - _wondered < _settled) return;
    _wondered = _rows.length;
    final next = _path.place + 1, last = _path.last[_path.place];
    if (last == null ||
        heard.length < _inRow ||
        next >= _words!.length - 3 ||
        _rows.length - last < _long ~/ 2 ||
        _added.containsKey(next) ||
        _open.containsKey(next)) {
      return;
    }
    // Where the sounds blur the second ear may still know his own words.
    final from = math.max(last, _gone);
    final said = _path.said(from, _rows.length);
    if (!_isFar(next, said) || _knownAgain(next, from)) return;
    _strayed.add(next);
    _since[next] = _rows.length;
    yield _added[next] = _missed(
      _words![next],
      'added_word',
      heard: said,
      resumed: _ref(next),
    );
  }

  int _wondered = 0;

  /// The words he was to say when he was told so. That stays told.
  final _strayed = <int>{};

  /// Whether no part of it is like the words around, nor like what is said
  /// before a recitation. He may say his own words more than once.
  bool _isFar(int next, String text) {
    final said = _bones(text);
    // A noise is not words.
    if (said.length < _far || said.split('').toSet().length < 7) return false;
    return _isStrange(next, text) &&
        _parts(next, said).every((like) => like < .62);
  }

  /// How like each part of it is to one of these.
  List<double> _parts(int next, String said) {
    final texts = [
      _around40(next),
      _openings,
      // Who has ended an ayah may go on to Al-Fatihah.
      if (_words![next].word == 1) _praise,
    ];
    return [
      for (var from = 0; from + _far <= said.length; from += _far ~/ 2)
        [
          for (final text in texts)
            _likeness(said.substring(from, from + _far), text),
        ].reduce(math.max),
    ];
  }

  /// The second ear knows his own words by nine letters in ten, and those of
  /// another place by some half of them.
  bool _knownAgain(int next, int from) {
    if (_again.length < _rows.length) return false;
    final parts = _parts(
      next,
      _bones(_Path.saidIn(_again, from, _again.length)),
    );
    return parts.isNotEmpty &&
        parts.reduce((a, b) => a + b) > parts.length * .68;
  }

  static const _far = 16, _praise = 'ءلحمدلAهربلعAلمIنرحمAنرحIم';

  static const _several = 12;

  bool _isStrange(int at, String text) {
    final said = _bones(text);
    if (said.length < _several) return false;
    return (_nearness['$at $text'] ??= math.max(
          _likeness(said, _around40(at)),
          _likeness(said, _openings),
        )) <
        .5;
  }

  static const _openings = 'ءعذبلAهمنشيطAنرجIمبسملAهرحمAنرحIم';
  static final _short = RegExp('[aiu~|]');

  /// The sounds without the short vowels, which are alike everywhere.
  static String _bones(String text) => text.replaceAll(_short, '');

  String _around40(int at) => [
    for (var i = math.max(0, at - 40); i < math.min(_words!.length, at + 40); i++)
      _bones(_text(_words![i].forms.first)),
  ].join();

  /// How much of what was said comes in its order in some stretch of a text.
  static double _likeness(String said, String text) {
    // Its first part tells enough of a long one.
    final part = said.length > 60 ? said.substring(0, 60) : said;
    final span = part.length * 5 ~/ 4 + 1;
    var best = 0;
    for (var from = 0; from == 0 || from + part.length <= text.length; from += 2) {
      var row = List.filled(span + 1, 0);
      for (final letter in part.split('')) {
        final next = List.filled(span + 1, 0);
        for (var k = 1; k <= span; k++) {
          next[k] = from + k <= text.length && letter == text[from + k - 1]
              ? row[k - 1] + 1
              : math.max(row[k], next[k - 1]);
        }
        row = next;
      }
      best = math.max(best, row.last);
    }
    return best / part.length;
  }

  List<JudgedWord> _changes() {
    final out = _jumpedOver().toList();
    for (final MapEntry(key: at, value: found)
        in _path
            .read(
              (at) =>
                  !_open.containsKey(at) &&
                  !_read.contains(at) &&
                  _rows.length - (_seen[at] ?? _rows.length) < _sure,
            )
            .entries) {
      final old = _open[at];
      // Said again after a wrong letter, it is asked for its letters anew.
      if (old == null) {
        _misspelled.remove(at);
      } else if (found == null && _misspelled.contains(at) && _unspelled(at)) {
        continue;
      }
      final misspoken = found == null ? _misspoken(at) : null;
      final gap = found != null && found.start < (_cleared[at] ?? -1)
          ? null
          : misspoken ?? found;
      // It was said to its end: no sounds to come change it.
      if (misspoken != null && old == null) {
        _seen[at] ??= _rows.length - _sure;
      }
      // Before the first word heard, the microphone may have opened late.
      final missed = gap != null && !gap.opening;
      final ref = _ref(at);
      // Said again, a word may stand in a later ayah too. Until he reads on
      // there he has not come to it, nor left out what is before it.
      if (gap == null ? _path.astray.contains(at) : _path.astray.contains(gap.to)) {
        gap == null ? _seen.remove(at) : _seen[at] ??= _rows.length;
        continue;
      }
      if (gap == null &&
          !_path.aside.contains(at) &&
          (_path.place - at >= 2 ||
              _rows.length - (_path.last[at] ?? _rows.length) >= _settled)) {
        heard.add(ref);
      }
      if (!missed) {
        _seen.remove(at);
        if (old == null && _path.place - at >= 6) _read.add(at);
      }
      if (_passageOf(at, missed ? gap : null) case final passage?) {
        if (!missed) {
          passage.left.remove(at);
        } else if (!_read.contains(at)) {
          heard.remove(ref);
          passage.left.add(at);
          _seen[at] ??= _rows.length;
        }
        continue;
      }
      if ((old != null) == missed) continue;
      // A word well behind the reader is settled. Only reading it again
      // changes it: the stretch looked at has moved on, and shows it worse.
      if (!_seen.containsKey(at) &&
          _path.place - (gap?.to ?? at) >= 6 &&
          !(gap != null &&
              gap.to - gap.from >= 4 &&
              _path.sees(gap.from - 1)) &&
          (missed || (_path.last[at] ?? 0) <= (_since[at] ?? 0))) {
        continue;
      }
      // Going back over words already read need not take in all of them.
      if (missed &&
          _read.contains(at) &&
          (gap.to - gap.from >= 4 || !_replaced(gap))) {
        continue;
      }
      // He went back before it: it is to be read yet.
      if (missed && gap.from > _path.place) {
        heard.remove(ref);
        _seen.remove(at);
        continue;
      }
      // The next sounds often show that the word was only being said.
      if (missed && _rows.length - (_seen[at] ??= _rows.length) < _sure) {
        continue;
      }
      if (missed && gap.to - gap.from >= 4 && _blurred(gap)) continue;
      if (missed && misspoken == null && (_misheard(gap) || _slurred(gap))) {
        for (var i = gap.from; i < gap.to; i++) {
          _cleared[i] = _rows.length;
        }
        continue;
      }
      if (missed) _since[at] = _rows.length;
      if (!missed) {
        // Its id ends here: read wrong again, it is another mistake.
        out.add(_corrected(at));
        continue;
      }
      // Many words in a row are one passage left out, named by its first.
      final long = gap.to - gap.from >= 4;
      if (long && at != gap.from) continue;
      final judged = _missed(
        _words![at],
        long
            ? 'skipped_passage'
            : _replaced(gap)
            ? 'wrong_word'
            : 'omitted_word',
        heard: gap.heard,
        resumed: _ref(math.min(gap.to, _words!.length - 1)),
      );
      // A word that shows is hidden only now, when it is sure.
      for (var i = at; i < (long ? gap.to : at + 1); i++) {
        heard.remove(_ref(i));
      }
      _open[at] = judged;
      if (misspoken != null) _misspelled.add(at);
      out.add(judged);
      if (long) _passages.add(_Passage(at, gap.from, gap.to));
    }
    for (final at in _path.untrue) {
      // Only the ayah before it, begun alike, can have been taken for this one.
      if (_likeBefore(at) == 0) continue;
      if (_misspelled.remove(at) && _open.containsKey(at)) {
        out.add(_corrected(at, undone: true));
      }
    }
    out.addAll(_saidAgain().toList());
    out.addAll(_strange());
    out.addAll(_elsewhere());
    for (final at in _aside.difference(_path.aside)) {
      if (!_open.containsKey(at)) heard.add(_ref(at));
    }
    _aside = {..._path.aside};
    for (final at in _aside) {
      heard.remove(_ref(at));
    }
    _passages.removeWhere((passage) {
      // Read back, but for a few words: those are told of by themselves.
      final done =
          passage.left.isEmpty ||
          passage.left.length < 4 &&
              !passage.left.contains(passage.at) &&
              _path.place >= passage.to ||
          _readBack(passage);
      if (done) out.add(_corrected(passage.at));
      return done;
    });
    return out;
  }

  /// Whether he went back to where he left out this passage and reads it. What
  /// he leaves out of it now is a mistake of its own.
  bool _readBack(_Passage passage) {
    final from = passage.from, last = from + _inRow - 1;
    if (passage.to - from <= _inRow || _path.place < last) return false;
    for (var i = from; i <= last; i++) {
      if (passage.left.contains(i)) return false;
    }
    return _path.place < passage.to;
  }

  JudgedWord _corrected(int at, {bool undone = false, Map<int, JudgedWord>? from}) {
    final old = (from ?? _open).remove(at)!;
    return (
      id: old.id,
      ayah: old.ayah,
      word: old.word,
      missed: false,
      undone: undone,
      kind: old.kind,
      expected: old.expected,
      heard: old.heard,
      resumed: old.resumed,
    );
  }

  /// The passage left out that this word is of. It is one mistake, told once,
  /// from its first word until the whole of it has been read back.
  _Passage? _passageOf(int at, _Gap? gap) {
    for (final passage in _passages) {
      if (at >= passage.from && at < passage.to) return passage;
      if (gap != null &&
          gap.to - gap.from >= 4 &&
          gap.from < passage.to &&
          gap.to > passage.from) {
        passage.from = math.min(passage.from, at);
        passage.to = math.max(passage.to, at + 1);
        return passage;
      }
    }
    return null;
  }

  /// Whether what was said there is these very words, only unclear: most of
  /// their letters come in their order. Another ayah in their place does not.
  bool _blurred(_Gap gap) {
    final said = gap.heard.split('');
    final want = [
      for (var i = gap.from; i < gap.to; i++)
        ..._text(_words![i].forms.first).split(''),
    ];
    if (said.length < want.length * .6) return false;
    var row = List.filled(want.length + 1, 0);
    for (final letter in said) {
      final next = List.filled(want.length + 1, 0);
      for (var k = 1; k <= want.length; k++) {
        next[k] = letter == want[k - 1]
            ? row[k - 1] + 1
            : math.max(row[k], next[k - 1]);
      }
      row = next;
    }
    return row.last >= said.length * .72 && row.last >= want.length * .6;
  }

  /// Whether two or three words were run together in quick reading: nothing was
  /// heard there but letters of theirs in their order, and most of them.
  bool _slurred(_Gap gap) {
    if (gap.to - gap.from < 2 ||
        gap.to - gap.from > 3 ||
        _path.hurry < _Path._mercy / 2) {
      return false;
    }
    final want = [
      for (var i = gap.from; i < gap.to; i++)
        ..._text(_words![i].forms.first).split('').where(_letters.contains),
    ];
    var at = 0, found = 0;
    for (final letter in gap.heard.split('').where(_letters.contains)) {
      final next = want.indexWhere(
        (own) =>
            own == letter ||
            // A soft h is hardly heard, and any vowel may seem to have a hamza.
            letter == 'ء' && own == 'ه' ||
            _alike.any((set) => set.contains(own) && set.contains(letter)),
        at,
      );
      if (next < 0) {
        if (letter == 'ء') continue;
        return false;
      }
      at = next + 1;
      found++;
    }
    return found >= 4 && found >= want.length * .6;
  }

  /// Whether something else was said where the words are missing.
  bool _replaced(_Gap gap) {
    var letters = 0;
    for (var i = gap.from; i < gap.to; i++) {
      letters += _words![i].forms.first.length;
    }
    return gap.heard.length >= math.max(2, letters * .4);
  }

  static String _text(List<int> form) =>
      [for (final id in form) _tokens[id - 1]].join();

  static List<List<int>> _forms(List<String> texts) {
    final all = {
      ...texts,
      for (final text in texts)
        if (text.length > 2 && 'aiu'.contains(text[text.length - 1]))
          text.substring(0, text.length - 1),
    };
    return [
      for (final text in all)
        if (text.isNotEmpty)
          [for (var i = 0; i < text.length; i++) _tokens.indexOf(text[i]) + 1],
    ];
  }
}

class _Passage {
  _Passage(this.at, this.from, this.to)
    : left = {for (var i = from; i < to; i++) i};

  /// The word it is told at, and the words of it not read yet.
  final int at;
  final Set<int> left;
  int from, to;
}

class _Word {
  _Word(this.ayah, this.word, this.forms);
  final int ayah, word;

  /// Every accepted way of saying it, as the engine's sounds.
  final List<List<int>> forms;

  /// The first word of the passage that is written like this one.
  int like = -1;
  bool isLike(_Word other) => like == other.like;
}

/// Words `from` until `to` were not read; `heard` is what was said there.
/// `opening`: nothing before it was read either. `start`, `end`: the moments
/// the word before it, and the one after it, were last heard.
typedef _Gap = ({
  int from,
  int to,
  String heard,
  bool opening,
  int start,
  int end,
});

typedef _Heard = ({int word, int from, int to});

/// One best path, kept up to date sound by sound.
class _Path {
  _Path(this.words, this.rows, {int from = 0, int first = 0}) {
    seat(from, first, jumped: first > 0);
  }
  final List<_Word> words;
  final List<Float32List> rows;

  // Costs, in nats: passing over a word, something else said in its place,
  // and each moment of that something.
  static const _skip = 3.0, _other = 4.0, _leak = .4;

  // A short vowel inside a word swallowed in quick recitation.
  static const _swallow = 2.0;

  // A hamza with a fatha joined to the long vowel before it: wa la ana, wa
  // lana. Not with a kasra: a left out «illa» would pass for one.
  static const _join = 2.0;

  // Sounds blur in quick recitation, so there a word is missed only when more
  // speaks for it. In sounds a frame ordinary readers stay below [_quick].
  // Measured on right recitation played 2.2 times as fast: 2 false alerts in
  // 1101 words instead of 9, and ordinary recitation is judged as before.
  // Who reads the whole Quran in six hours needs half as much again.
  static const _quick = .45, _quickest = .6, _mercy = 3.0, _most = 1.5;
  double _ease = 0;

  /// The same, but slow to fall: a pause makes no quick reader a slow one.
  double hurry = 0;

  /// The same over about the last minute, that he keeps up between his rests.
  double _habit = 0;

  // From one ayah into the middle of one before it, where both have the same
  // word: a reader who mixes them up says a wrong word, and did not go back.
  static const _glide = 8.0;
  static const _reach = 90,
      _ahead = 64,
      _more = 4.0,
      _back = 8.0,
      _leap = 12.0,
      _floor = -8.0,
      _none = -1e30;

  /// The stretch looked at: rows from [_row], words from [_first]. Of these
  /// words the first [_done] were read before it.
  int _row = 0, _first = 0, _count = 0, _done = 0;
  bool _jumped = false;
  int get start => _row;

  /// The word up to which all was read, or passed, before that stretch.
  int get before => _first + _done;

  /// Lays the same stretch anew, now that some of its last rows are gone.
  void again() => seat(_row, _first, jumped: _jumped, done: _done);

  // A state is a sound of a word or the silence after one (_form: which, with
  // 0 for silence), then the pauses after each word, then anything else there.
  late int _chains, _states;
  late Int16List _chainWord, _chainStart, _chainLength, _sound, _owner;
  late List<List<int>> _ends;

  /// Whether each form can lose its first hamza to the word before it.
  late List<bool> _joins;
  late Float64List _now, _then, _exit, _enter;
  late Int32List _exitAt, _enterAt;
  final _from = <Int16List>[];
  int get _pause => _chains;
  int get _else => _chains + _count + 1;

  /// Words that something foreign to the passage was said before.
  final extra = <int>{};

  /// Where the reader is, and when each word was last heard.
  int place = 0;
  final last = <int, int>{};

  /// The moments each word was last said in.
  final spans = <int, ({int from, int to})>{};

  /// Words of a later ayah that he did not come to in order, with too few read
  /// there one after the other to say that he went on to it.
  final astray = <int>{};

  /// The last ayah he came to otherwise.
  int cameTo = 0;

  /// Words he jumped ahead to, then went back from to what is before them. He
  /// has not come to them yet, unless he goes on after them.
  final aside = <int>{};
  final _aside = <int>{};

  /// Words that seemed read, until what came after showed that he said others.
  final untrue = <int>{};

  /// What else was said before a word, when he went on with it and the next.
  final beside = <int, String>{};

  /// Where he went back and read on from, several words in a row, and when.
  final returns = <({int word, int row})>[];

  void _follow(List<({int word, int from, int to})> heard) {
    returns.clear();
    for (var k = 1; k + TasmeeJudge._onward <= heard.length; k++) {
      if (heard[k].word > heard[k - 1].word) continue;
      if (heard[k + 1].word == heard[k].word + 1 &&
          heard[k + 2].word == heard[k].word + 2) {
        returns.add((word: _first + heard[k].word, row: _row + heard[k].from));
      }
    }
    astray.clear();
    aside
      ..clear()
      ..addAll(_aside);
    ({int after, int first, int last})? jump;
    final sure = <int>{};
    int? front = _jumped ? -1 : null;
    for (var k = 0, next = 0; k < heard.length; k = next) {
      for (next = k + 1; next < heard.length; next++) {
        if (heard[next].word != heard[next - 1].word + 1) break;
      }
      final first = heard[k].word, last = heard[next - 1].word;
      final came = front == null ||
          first <= front + 1 ||
          front >= 0 && words[_first + first].ayah == words[_first + front].ayah ||
          next - k >= TasmeeJudge._onward ||
          _first + last == words.length - 1 && first > last - TasmeeJudge._onward + 1;
      final run = [for (var i = first; i <= last; i++) _first + i];
      if (!came) {
        astray.addAll(run);
        continue;
      }
      aside.removeWhere((word) => word <= _first + last);
      if (jump != null && first > jump.after && first < jump.first && next - k >= TasmeeJudge._onward) {
        aside.addAll([for (var i = math.max(last + 1, jump.first); i <= jump.last; i++) _first + i]);
        front = last;
        jump = null;
        cameTo = 0;
      } else if (front != null &&
          front >= 0 &&
          first > front + 1 &&
          words[_first + first].ayah != words[_first + front].ayah) {
        jump = (after: front, first: first, last: last);
      } else if (jump != null) {
        jump = (after: jump.after, first: jump.first, last: math.max(jump.last, last));
      }
      front = math.max(front ?? 0, last);
      sure.addAll(run);
    }
    astray.removeAll(sure);
    if (front != null && front >= 0) cameTo = math.max(cameTo, words[_first + front].ayah);
  }

  /// Whether the word at [place] has been said to its last sound.
  bool ended = false;

  int get until => _first + _count;
  bool sees(int word) =>
      word >= _first && (word < until - 4 || until == words.length);

  void seat(int row, int first, {bool jumped = false, int done = 0}) {
    _row = row;
    _first = first;
    _done = done;
    _jumped = jumped;
    _count = math.min(_reach, words.length - first);
    final chainWord = <int>[], chainStart = <int>[], chainLength = <int>[];
    final sound = <int>[], owner = <int>[];
    _ends = [for (var i = 0; i < _count; i++) []];
    _joins = [];
    for (var i = 0; i < _count; i++) {
      for (final form in words[first + i].forms) {
        chainWord.add(i);
        chainStart.add(sound.length);
        chainLength.add(form.length * 2 - 1);
        _joins.add(
          first + i > 0 &&
              form.length > 2 &&
              form.first == _hamza &&
              form[1] == _fatha &&
              _longVowels.contains(words[first + i - 1].forms.first.last),
        );
        for (var k = 0; k < form.length; k++) {
          if (k > 0) sound.add(0);
          sound.add(form[k]);
        }
        while (owner.length < sound.length) {
          owner.add(i);
        }
        _ends[i].add(sound.length - 1);
      }
    }
    _chainWord = Int16List.fromList(chainWord);
    _chainStart = Int16List.fromList(chainStart);
    _chainLength = Int16List.fromList(chainLength);
    _sound = Int16List.fromList(sound);
    _owner = Int16List.fromList(owner);
    _chains = sound.length;
    _states = _chains + 2 * (_count + 1);
    _now = Float64List(_states)..fillRange(0, _states, _none);
    _then = Float64List(_states);
    _exit = Float64List(_count + 1);
    _exitAt = Int32List(_count + 1);
    _enter = Float64List(_count);
    _enterAt = Int32List(_count);
    _now[_pause + done] = 0;
    _now[_else + done] = -_other / 2;
    _from.clear();
    for (var at = row; at < rows.length; at++) {
      _advance(rows[at]);
    }
  }

  void step() => _advance(rows.last);

  void _advance(Float32List row) {
    final now = _now, then = _then;
    final from = Int16List(_states);
    final silence = row[0], anything = row[TasmeeJudge._symbols] - _leak;
    final skipping = _skip + _ease, replacing = _other + _ease;
    for (var i = 0; i <= _count; i++) {
      var best = now[_pause + i], at = _pause + i;
      if (now[_else + i] > best) best = now[at = _else + i];
      if (i > 0) {
        for (final end in _ends[i - 1]) {
          if (now[end] > best) best = now[at = end];
        }
      }
      _exit[i] = best;
      _exitAt[i] = at;
    }
    // Into a word from the one before it, or past some, or back from a later.
    // Going on from the start of an ayah costs the same however far it is.
    var skip = _none, skipAt = -1, leap = _none, leapAt = -1;
    for (var j = 0; j < _count; j++) {
      _enter[j] = _exit[j];
      _enterAt[j] = _exitAt[j];
      if (skip > _enter[j]) {
        _enter[j] = skip;
        _enterAt[j] = skipAt;
      }
      if (leap > _enter[j] && words[_first + j].word == 1) {
        _enter[j] = leap;
        _enterAt[j] = leapAt;
      }
      if (_exit[j] - skipping - _leap > leap) {
        leap = _exit[j] - skipping - _leap;
        leapAt = _exitAt[j];
      }
      skip -= _more;
      if (_exit[j] - skipping > skip) {
        skip = _exit[j] - skipping;
        skipAt = _exitAt[j];
      }
    }
    var back = _none, backFrom = -1;
    for (var j = _count - 1; j >= 0; j--) {
      if (_exit[j + 1] - _back > back) {
        back = _exit[j + 1] - _back;
        backFrom = j + 1;
      }
      if (back <= _enter[j]) continue;
      if (!_glides(backFrom, j)) {
        _enter[j] = back;
        _enterAt[j] = _exitAt[backFrom];
        continue;
      }
      for (var i = j + 1; i <= _count; i++) {
        final on = _exit[i] - _back - (_glides(i, j) ? _glide + 2 * _ease : 0);
        if (on > _enter[j]) {
          _enter[j] = on;
          _enterAt[j] = _exitAt[i];
        }
      }
    }
    for (var c = 0; c < _chainWord.length; c++) {
      final start = _chainStart[c], length = _chainLength[c];
      for (var k = 0; k < length; k++) {
        final s = start + k;
        var best = now[s], at = s;
        if (k == 0) {
          final word = _chainWord[c];
          if (_enter[word] > best) {
            best = _enter[word];
            at = _enterAt[word];
          }
        } else {
          if (now[s - 1] > best) best = now[at = s - 1];
          // Straight to the next sound, unless it is the same one again.
          if (k.isEven && _sound[s] != _sound[s - 2] && now[s - 2] > best) {
            best = now[at = s - 2];
          }
          if (k == 4 && _joins[c]) {
            final word = _chainWord[c];
            if (_exit[word] - _join > best) {
              best = _exit[word] - _join;
              at = _exitAt[word];
            }
          }
          if (k >= 4 && k.isEven && _isShortVowel(_sound[s - 2])) {
            for (final before in [
              s - 3,
              if (_sound[s] != _sound[s - 4]) s - 4,
            ]) {
              if (now[before] - _swallow > best) {
                best = now[before] - _swallow;
                at = before;
              }
            }
          }
        }
        final heard = k.isOdd ? silence : row[_sound[s]];
        then[s] = best + (k.isEven && heard < _floor ? _floor : heard);
        from[s] = at;
      }
    }
    for (var i = 0; i <= _count; i++) {
      then[_pause + i] = _exit[i] + silence;
      from[_pause + i] = _exitAt[i];
      final s = _else + i;
      if (_exit[i] - replacing > now[s]) {
        then[s] = _exit[i] - replacing + anything;
        from[s] = _exitAt[i];
      } else {
        then[s] = now[s] + anything;
        from[s] = s;
      }
    }
    _now = then;
    _then = now;
    _from.add(from);
  }

  /// Whether going back to [to] after the word before [next] is no more than
  /// taking the words of one ayah for those of another.
  bool _glides(int next, int to) {
    next += _first;
    to += _first;
    return words[to].word > 1 &&
        words[next - 1].ayah > words[to].ayah &&
        (words[next - 1].isLike(words[to - 1]) ||
            next < words.length && words[next].isLike(words[to]));
  }

  static final _shortVowels = {
    for (final vowel in ['a', 'i', 'u']) TasmeeJudge._tokens.indexOf(vowel) + 1,
  };
  static final _longVowels = {
    for (final vowel in ['A', 'I', 'U']) TasmeeJudge._tokens.indexOf(vowel) + 1,
  };
  static final _hamza = TasmeeJudge._tokens.indexOf('ء') + 1;
  static final _fatha = TasmeeJudge._tokens.indexOf('a') + 1;
  static bool _isShortVowel(int sound) => _shortVowels.contains(sound);

  /// How much gentler to judge at the pace of the last words.
  void _pace(List<({int word, int from, int to})> heard) {
    var sounds = 0, frames = 0;
    if (heard.length >= 4) {
      // The last one may still be being said.
      final end = heard.length - 1;
      for (final h in heard.sublist(math.max(0, end - 6), end)) {
        sounds += words[_first + h.word].forms.first.length;
        frames += h.to - h.from;
      }
    }
    final rate = frames == 0 ? 0.0 : sounds / frames;
    _ease =
        _mercy * ((rate - _quick) / (_quickest - _quick)).clamp(0.0, _most);
    _habit += (_ease - _habit) * .01;
    hurry = math.max(_ease, math.max(hurry * .98, _habit));
  }

  /// The words read, in the order heard, and when.
  List<_Heard> get inOrder => [
    for (final h in _trace())
      (word: _first + h.word, from: _row + h.from, to: _row + h.to),
  ];

  /// The words read on the best path so far, in the order heard.
  List<({int word, int from, int to})> _trace() {
    var best = _none, at = 0;
    for (var i = 0; i <= _count; i++) {
      for (final s in [_pause + i, _else + i, if (i > 0) ..._ends[i - 1]]) {
        if (_now[s] > best) best = _now[at = s];
      }
    }
    ended = at >= _chains || _ends[_owner[at]].contains(at);
    final path = Int16List(_from.length);
    for (var t = _from.length - 1; t >= 0; t--) {
      path[t] = at;
      at = _from[t][at];
    }
    final out = <({int word, int from, int to})>[];
    var before = -1;
    for (var t = 0; t < path.length; t++) {
      final s = path[t];
      if (s < _chains) {
        final word = _owner[s];
        final same = before >= 0 && before < _chains && _owner[before] == word;
        if (out.isNotEmpty && same) {
          out.last = (word: word, from: out.last.from, to: t + 1);
        } else {
          out.add((word: word, from: t, to: t + 1));
        }
      }
      before = s;
    }
    return out;
  }

  /// For each word in sight that the reader has passed: null when read, else
  /// the gap it is in. Moves the stretch on when enough of it is settled.
  Map<int, _Gap?> read(bool Function(int word) undecided) {
    final heard = _trace();
    if (heard.isEmpty) {
      // A long silence, or something else altogether.
      if (_from.length > 1000) {
        seat(
          rows.length - TasmeeJudge._recent,
          _first,
          jumped: _jumped,
          done: _done,
        );
      }
      return const {};
    }
    _pace(heard);
    _follow(heard);
    final got = {for (final h in heard) h.word};
    final top = got.reduce(math.max), low = got.reduce(math.min);
    final out = <int, _Gap?>{};
    final begin = _done > 0
        ? math.min(_done, low)
        : _jumped || _first == 0 && low > 2
        ? low
        : 0;
    for (var i = begin; i <= top; i++) {
      if (got.contains(i)) {
        out[_first + i] = null;
        continue;
      }
      var from = i, to = i;
      while (from > begin && !got.contains(from - 1)) {
        from--;
      }
      while (!got.contains(to)) {
        to++;
      }
      // What was said where the reader passed over them, the last time.
      final after = heard.firstWhere((h) => h.word == to);
      var start = 0, end = after.from, on = after.to;
      for (var k = 1; k < heard.length; k++) {
        if (heard[k - 1].word < from && heard[k].word >= to) {
          start = heard[k - 1].to;
          end = heard[k].from;
          on = heard[k].to;
        }
      }
      final gap = (
        from: _first + from,
        to: _first + to,
        heard: said(_row + start, _row + end),
        opening: _first == 0 && _done == 0 && to == low,
        start: _row + start,
        end: _row + on,
      );
      for (; i < to; i++) {
        out[_first + i] = gap;
      }
      out[_first + to] = null;
    }
    // What came after shows that these were not read here after all.
    untrue.clear();
    for (var i = _first + top + 1; i < until; i++) {
      if ((last[i] ?? -1) > _row) untrue.add(i);
    }
    aside.addAll(untrue);
    place = _first + heard.last.word;
    for (final h in heard) {
      last[_first + h.word] = _row + h.to;
      spans[_first + h.word] = (from: _row + h.from, to: _row + h.to);
    }
    beside.clear();
    for (var k = 1; k < heard.length; k++) {
      if (heard[k].word != heard[k - 1].word + 1) continue;
      final text = said(_row + heard[k - 1].to, _row + heard[k].from);
      if (text.length > 2) extra.add(_first + heard[k].word);
      // At the beginning he may be coming from another place, or be talking.
      if (k >= TasmeeJudge._inRow && heard.length - k >= TasmeeJudge._onward) {
        beside[_first + heard[k].word] = text;
      }
    }
    final waits = out.entries.any(
      (e) => e.value != null && !e.value!.opening && undecided(e.key),
    );
    if (!waits || _from.length > 700) _slide(heard, top);
    return out;
  }

  /// The likeliest sounds from one row until another.
  String said(int start, int end) => saidIn(rows, start, end);

  static String saidIn(List<Float32List> rows, int start, int end) {
    final out = StringBuffer();
    var last = 0;
    for (var t = start; t < end; t++) {
      final row = rows[t];
      var best = 0;
      for (var j = 2; j < TasmeeJudge._symbols; j++) {
        if (row[j] > row[best]) best = j;
      }
      if (best != 0 && best != last) out.write(TasmeeJudge._tokens[best - 1]);
      last = best;
    }
    return out.toString();
  }

  void _slide(List<({int word, int from, int to})> heard, int top) {
    _aside
      ..clear()
      ..addAll(aside);
    final long =
        _from.length > 500 || top > _reach - _ahead && until < words.length;
    if (long && heard.length > 12) {
      final tail = heard.sublist(heard.length - 9);
      var onward = true;
      for (var k = 1; k < tail.length; k++) {
        onward &= tail[k].word > tail[k - 1].word;
      }
      if (onward) return seat(_row + tail.first.from, _first + tail.first.word);
    }
    if (_from.length <= 1200) return;
    final keep = heard[math.max(0, heard.length - 3)], at = heard.last;
    if (_from.length - keep.from <= 900) {
      seat(_row + keep.from, _first + keep.word);
    } else if (_from.length - at.to < TasmeeJudge._recent) {
      seat(_row + at.from, _first + at.word);
    } else {
      // A long pause after the last word. All of it would be gone through again
      // with every sound, so only its end is, and the words said stay said.
      final word = _first + at.word, first = math.max(0, word - 8);
      seat(rows.length - TasmeeJudge._recent, first, done: word + 1 - first);
    }
  }
}
