import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

typedef JudgedWord = ({
  String id,
  int ayah,
  int word,

  /// False once it has been read after all.
  bool missed,
  String kind,
  String expected,
  String heard,

  /// The word the reader went on from, after a whole passage left out.
  ({int ayah, int word}) resumed,
});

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
/// alerts the engine raises and missed fewer mistakes.
class TasmeeJudge {
  static const _symbols = 38;
  static const _tokens = '|ءبتثجحخدذرزسشصضطظعغفقكلمنهويںaiuAIU~';

  List<_Word>? _words;
  late _Path _path;
  final _rows = <Float32List>[]; // One more column: the likeliest sound.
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
      _words = list;
      _path = _Path(list, _rows);
    }
    if (_words == null) return const [];
    final text = event['frames'] as String;
    final start = event['start'] as int, count = event['n'] as int;
    _offset ??= start;
    for (var k = 0; k < count; k++) {
      final at = start + k - _offset!;
      if (at < _next) continue; // Heard already.
      while (_next < at) {
        _add(null, 0); // Nothing is known of these.
      }
      _add(text, k * _symbols);
    }
    return _changes();
  }

  /// The engine's place. The path sees a stretch of the passage only, so a
  /// reader who jumps far beyond it is found again by the engine.
  void follow(int ayah, int word) {
    final at = _index[(ayah, word)];
    if (at == null || _words == null) return;
    if (_path.sees(at)) {
      _away = 0;
    } else if (++_away >= 2) {
      _away = 0;
      _leaveOut(at);
      _path.seat(
        math.max(0, _rows.length - 250),
        math.max(0, at - 2),
        jumped: true,
      );
    }
  }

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

  /// Whether the judge heard this word or holds it missed, so the engine's
  /// opinion is not needed.
  bool covers(int ayah, int word) {
    final at = _index[(ayah, word)];
    return at != null &&
        (_open.containsKey(at) || isReady && _path.last.containsKey(at));
  }

  /// Whether the reader has gone on past this word, read or not.
  bool isPast(int ayah, int word) => _within(ayah, word, -1);

  /// Whether he has at least come close before it.
  bool isNear(int ayah, int word) => _within(ayah, word, _near);

  bool _within(int ayah, int word, int ahead) {
    final at = _index[(ayah, word)];
    return at == null || at <= _path.place + ahead;
  }

  static const _near = 4;

  /// Whether this word has been said to its end. The engine names a word from
  /// its first sound, and often with the end of the one before it.
  bool saidWhole(int ayah, int word) {
    final at = _index[(ayah, word)];
    if (at == null || _words == null) return true;
    if (at != _path.place) return at < _path.place;
    // Its last sound may be swallowed: then the pause after it tells.
    return _path.last.containsKey(at) && (_path.ended || _quiet >= _paused);
  }

  /// A pause longer than a long vowel leaves without a sound.
  static const _paused = 38; // One and a half seconds.
  int _quiet = 0;

  /// Whether something was added beside this word, as the engine claims.
  bool heardMore(int ayah, int word) {
    final at = _index[(ayah, word)];
    return at != null &&
        (_path.extra.contains(at) || _path.extra.contains(at + 1));
  }

  void _add(String? text, int from) {
    final row = Float32List(_symbols + 1);
    if (text == null) {
      row.fillRange(1, _symbols, -9);
    } else {
      for (var j = 0; j < _symbols; j++) {
        row[j] = (256 - text.codeUnitAt(from + j)) / 100;
      }
      // Silence and the pause between two words are one.
      row[0] = math.log(math.exp(row[0]) + math.exp(row[1]));
      row[1] = -9;
      var best = row[0];
      for (var j = 2; j < _symbols; j++) {
        if (row[j] > best) best = row[j];
      }
      row[_symbols] = best;
      _quiet = best > row[0] ? 0 : _quiet + 1;
    }
    _rows.add(row);
    _next++;
    _path.step();
  }

  List<JudgedWord> _changes() {
    final out = <JudgedWord>[];
    for (final MapEntry(key: at, value: gap)
        in _path
        .read(
          (at) =>
              !_open.containsKey(at) &&
              !_read.contains(at) &&
              _rows.length - (_seen[at] ?? _rows.length) < _sure,
        )
        .entries) {
      final old = _open[at];
      // Before the first word heard, the microphone may have opened late.
      final missed = gap != null && !gap.opening;
      final ref = (ayah: _words![at].ayah, word: _words![at].word);
      if (gap == null &&
          (_path.place - at >= 2 ||
              _rows.length - (_path.last[at] ?? _rows.length) >= _settled)) {
        heard.add(ref);
      } else if (missed && !_read.contains(at)) {
        heard.remove(ref);
      }
      if (!missed) {
        _seen.remove(at);
        if (old == null && _path.place - at >= 6) _read.add(at);
      }
      if (_passageOf(at, missed ? gap : null) case final passage?) {
        if (!missed) {
          passage.left.remove(at);
        } else if (!_read.contains(at)) {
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
          !(gap != null && gap.to - gap.from >= 4 && _path.sees(gap.from - 1)) &&
          (missed || (_path.last[at] ?? 0) <= (_since[at] ?? 0))) {
        continue;
      }
      // Going back over words already read need not take in all of them.
      if (missed &&
          _read.contains(at) &&
          (gap.to - gap.from >= 4 || !_replaced(gap))) {
        continue;
      }
      // The next sounds often show that the word was only being said.
      if (missed && _rows.length - (_seen[at] ??= _rows.length) < _sure) {
        continue;
      }
      if (missed && gap.to - gap.from >= 4 && _blurred(gap)) continue;
      if (missed) _since[at] = _rows.length;
      if (!missed) {
        // Its id ends here: read wrong again, it is another mistake.
        out.add(_corrected(at));
        continue;
      }
      // Many words in a row are one passage left out, named by its first.
      final long = gap.to - gap.from >= 4;
      if (long && at != gap.from) continue;
      final word = _words![at],
          after = _words![math.min(gap.to, _words!.length - 1)];
      final judged = (
        id: 'judge${_ids++}',
        ayah: word.ayah,
        word: word.word,
        missed: true,
        kind: long
            ? 'skipped_passage'
            : _replaced(gap)
            ? 'wrong_word'
            : 'omitted_word',
        expected: _text(word.forms.first),
        heard: gap.heard,
        resumed: (ayah: after.ayah, word: after.word),
      );
      _open[at] = judged;
      out.add(judged);
      if (long) _passages.add(_Passage(at, gap.from, gap.to));
    }
    _passages.removeWhere((passage) {
      // Read back, but for a few words: those are told of by themselves.
      final done =
          passage.left.isEmpty ||
          passage.left.length < 4 &&
              !passage.left.contains(passage.at) &&
              _path.place >= passage.to;
      if (done) out.add(_corrected(passage.at));
      return done;
    });
    return out;
  }

  JudgedWord _corrected(int at) {
    final old = _open.remove(at)!;
    return (
      id: old.id,
      ayah: old.ayah,
      word: old.word,
      missed: false,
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
      for (var i = gap.from; i < gap.to; i++) ..._text(_words![i].forms.first).split(''),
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
}

/// Words `from` until `to` were not read; `heard` is what was said there.
/// `opening`: nothing before it was read either.
typedef _Gap = ({int from, int to, String heard, bool opening});

/// One best path, kept up to date sound by sound.
class _Path {
  _Path(this.words, this.rows) {
    seat(0, 0);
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
  static const _quick = .45, _quickest = .6, _mercy = 3.0;
  double _ease = 0;
  static const _reach = 90,
      _ahead = 64,
      _more = 4.0,
      _back = 8.0,
      _leap = 12.0,
      _floor = -8.0,
      _none = -1e30;

  /// The stretch looked at: rows from [_row], words from [_first].
  int _row = 0, _first = 0, _count = 0;
  bool _jumped = false;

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

  /// Whether the word at [place] has been said to its last sound.
  bool ended = false;

  int get until => _first + _count;
  bool sees(int word) =>
      word >= _first && (word < until - 4 || until == words.length);

  void seat(int row, int first, {bool jumped = false}) {
    _row = row;
    _first = first;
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
    _now[_pause] = 0;
    _now[_else] = -_other / 2;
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
    var back = _none, backAt = -1;
    for (var j = _count - 1; j >= 0; j--) {
      if (_exit[j + 1] - _back > back) {
        back = _exit[j + 1] - _back;
        backAt = _exitAt[j + 1];
      }
      if (back > _enter[j]) {
        _enter[j] = back;
        _enterAt[j] = backAt;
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
    _ease = _mercy * ((rate - _quick) / (_quickest - _quick)).clamp(0.0, 1.0);
  }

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
      if (_from.length > 1000) seat(rows.length - 250, _first, jumped: _jumped);
      return const {};
    }
    _pace(heard);
    final got = {for (final h in heard) h.word};
    final top = got.reduce(math.max), low = got.reduce(math.min);
    final out = <int, _Gap?>{};
    final begin = _jumped || _first == 0 && low > 2 ? low : 0;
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
      var start = 0, end = heard.firstWhere((h) => h.word == to).from;
      for (var k = 1; k < heard.length; k++) {
        if (heard[k - 1].word < from && heard[k].word >= to) {
          start = heard[k - 1].to;
          end = heard[k].from;
        }
      }
      final gap = (
        from: _first + from,
        to: _first + to,
        heard: _said(start, end),
        opening: _first == 0 && to == low,
      );
      for (; i < to; i++) {
        out[_first + i] = gap;
      }
      out[_first + to] = null;
    }
    place = _first + heard.last.word;
    for (final h in heard) {
      last[_first + h.word] = _row + h.to;
    }
    for (var k = 1; k < heard.length; k++) {
      if (heard[k].word == heard[k - 1].word + 1 &&
          _said(heard[k - 1].to, heard[k].from).length > 2) {
        extra.add(_first + heard[k].word);
      }
    }
    final waits = out.entries.any(
      (e) => e.value != null && !e.value!.opening && undecided(e.key),
    );
    if (!waits || _from.length > 700) _slide(heard, top);
    return out;
  }

  String _said(int start, int end) {
    final out = StringBuffer();
    var last = 0;
    for (var t = start; t < end; t++) {
      final row = rows[_row + t];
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
    if (_from.length > 1200) {
      final keep = heard[math.max(0, heard.length - 3)];
      seat(_row + keep.from, _first + keep.word);
    }
  }
}
