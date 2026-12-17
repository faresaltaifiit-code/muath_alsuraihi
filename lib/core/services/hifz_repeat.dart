import 'dart:async';
import 'dart:typed_data';

/// Silence after each ayah, for saying it before the next one.
enum HifzPause {
  none('بدون'),
  short('قصيرة'),
  ayah('بطول الآية');

  const HifzPause(this.label);
  final String label;

  Duration after(Duration ayah) => switch (this) {
    none => Duration.zero,
    short => const Duration(seconds: 2),
    HifzPause.ayah => ayah,
  };
}

/// One ayah: its surah, then its number.
typedef AyahKey = (int, int);

/// What to hear: ayahs again and again while memorising, or a range from any
/// ayah to any later one, heard as one recitation.
class HifzPlan {
  const HifzPlan({
    required this.surah,
    required this.name,
    required this.first,
    required this.last,
    this.each = 3,
    this.rounds = endless,
    this.pause = HifzPause.ayah,
  }) : lastSurah = surah, names = const {}, flows = false,
       assert(first >= 1 && last >= first && each >= 1 && rounds >= 0);

  /// [names] holds every surah from [surah] to [lastSurah].
  HifzPlan.range({
    required this.surah,
    required this.first,
    required this.lastSurah,
    required this.last,
    required this.names,
    this.rounds = 1,
  }) : name = names[surah]!, each = 1, pause = HifzPause.none, flows = true,
       assert(lastSurah > surah || lastSurah == surah && last >= first);

  static const endless = 0;

  final int surah, lastSurah;
  final String name;
  final Map<int, String> names;

  /// The first ayah in [surah] and the last one in [lastSurah].
  final int first, last;

  /// The ayahs follow each other without a stop.
  final bool flows;

  /// How many times each ayah is heard, and then the whole range.
  final int each, rounds;
  final HifzPause pause;

  String nameOf(int surah) => names[surah] ?? name;

  String get title => lastSurah != surah
      ? 'من $name $first إلى ${nameOf(lastSurah)} $last'
      : first == last ? '$name · الآية $first' : '$name · الآيات $first إلى $last';
}

/// Where the repetition is now.
class HifzState {
  const HifzState({
    required this.surah,
    required this.ayah,
    this.time = 1,
    this.round = 1,
    this.held = false,
    this.loading = false,
    this.failed = false,
    this.done = false,
  });

  HifzState.at(AyahKey key, {int round = 1, bool held = false})
      : this(surah: key.$1, ayah: key.$2, round: round, held: held);

  final int surah, ayah, time, round;
  AyahKey get key => (surah, ayah);

  /// The listener asked to stay on this ayah.
  final bool held;
  final bool loading, failed, done;

  HifzState copyWith({int? time, bool? held, bool? loading, bool? failed, bool? done}) =>
      HifzState(
        surah: surah,
        ayah: ayah,
        round: round,
        time: time ?? this.time,
        held: held ?? this.held,
        loading: loading ?? this.loading,
        failed: failed ?? this.failed,
        done: done ?? this.done,
      );
}

/// One ayah on the device.
typedef HifzClip = ({Uri uri, Duration duration});

/// Ayahs of a range as they were recited, uncut, and when each one begins.
typedef HifzPassage = ({Uri uri, Duration duration, List<(Duration, AyahKey)> marks});

/// A running repetition. [ayahs] are those of the range that have their own
/// recording, in order.
class HifzSession {
  HifzSession(this.plan, this.ayahs, this._find, {Future<HifzPassage> Function(AyahKey from)? passage})
      : _findPassage = passage, assert(ayahs.isNotEmpty), assert(!plan.flows || passage != null);

  final HifzPlan plan;
  final List<AyahKey> ayahs;
  final Future<HifzClip> Function(AyahKey ayah) _find;
  final Future<HifzPassage> Function(AyahKey from)? _findPassage;
  final _clips = <AyahKey, Future<HifzClip>>{};
  final _passages = <AyahKey, Future<HifzPassage>>{};

  /// Asks for each ayah once, and again only after a failure.
  Future<HifzClip> clip(AyahKey ayah) => _fetch(_clips, ayah, _find);

  /// The same for the ayahs of a range that begin with [from].
  Future<HifzPassage> passage(AyahKey from) => _fetch(_passages, from, _findPassage!);

  static Future<T> _fetch<T>(Map<AyahKey, Future<T>> kept, AyahKey ayah, Future<T> Function(AyahKey) find) =>
      kept[ayah] ??= () async {
        try {
          return await find(ayah);
        } catch (_) {
          unawaited(kept.remove(ayah));
          rethrow;
        }
      }();

  /// The next ayahs are brought early, so nothing waits between them.
  Future<void> prepareAfter(AyahKey ayah) async {
    final index = ayahs.indexOf(ayah);
    try {
      for (final next in ayahs.skip(index + 1).take(2)) {
        await clip(next);
      }
    } catch (_) {
      // Its own turn asks again.
    }
  }

  /// Brings what follows a passage that ends with [last].
  Future<void> prepareAfterPassage(HifzState last) async {
    final next = after(last);
    if (next == null) return;
    try {
      await passage(next.key);
    } catch (_) {
      // Its own turn asks again.
    }
  }

  /// What follows [state] once its ayah has been heard; null at the end.
  HifzState? after(HifzState state) {
    if (state.held) {
      return HifzState.at(state.key, round: state.round, held: true);
    }
    final index = ayahs.indexOf(state.key);
    if (index + 1 < ayahs.length) {
      return HifzState.at(ayahs[index + 1], round: state.round);
    }
    if (plan.rounds != HifzPlan.endless && state.round >= plan.rounds) {
      return null;
    }
    return HifzState.at(ayahs.first, round: state.round + 1);
  }

  /// A step chosen by the listener. It stays within the round.
  HifzState? step(HifzState state, int by) {
    final index = ayahs.indexOf(state.key) + by;
    if (index < 0 || index >= ayahs.length) return null;
    return HifzState.at(ayahs[index], round: state.round, held: state.held);
  }
}

/// A silent WAV. Playing silence, unlike waiting, keeps the app running while
/// the screen is locked.
Uint8List silentWav(Duration length) {
  const rate = 8000;
  final data = length.inMilliseconds * rate ~/ 1000 * 2;
  final bytes = ByteData(44 + data);
  void text(int at, String value) {
    for (var i = 0; i < value.length; i++) {
      bytes.setUint8(at + i, value.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  bytes.setUint32(4, 36 + data, Endian.little);
  text(8, 'WAVEfmt ');
  bytes
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  text(36, 'data');
  bytes.setUint32(40, data, Endian.little);
  return bytes.buffer.asUint8List();
}
