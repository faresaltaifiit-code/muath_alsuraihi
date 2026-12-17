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

/// What to hear again and again while memorising.
class HifzPlan {
  const HifzPlan({
    required this.surah,
    required this.name,
    required this.first,
    required this.last,
    this.each = 3,
    this.rounds = endless,
    this.pause = HifzPause.ayah,
  }) : assert(first >= 1 && last >= first && each >= 1 && rounds >= 0);

  static const endless = 0;

  final int surah;
  final String name;
  final int first, last;

  /// How many times each ayah is heard, and then the whole range.
  final int each, rounds;
  final HifzPause pause;

  String get title =>
      first == last ? '$name · الآية $first' : '$name · الآيات $first إلى $last';
}

/// Where the repetition is now.
class HifzState {
  const HifzState({
    required this.ayah,
    this.time = 1,
    this.round = 1,
    this.held = false,
    this.loading = false,
    this.failed = false,
    this.done = false,
  });

  final int ayah, time, round;

  /// The listener asked to stay on this ayah.
  final bool held;
  final bool loading, failed, done;

  HifzState copyWith({int? time, bool? held, bool? loading, bool? failed, bool? done}) =>
      HifzState(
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

/// A running repetition. [ayahs] are those of the range that have their own
/// recording, in order.
class HifzSession {
  HifzSession(this.plan, this.ayahs, this._find) : assert(ayahs.isNotEmpty);

  final HifzPlan plan;
  final List<int> ayahs;
  final Future<HifzClip> Function(int ayah) _find;
  final _clips = <int, Future<HifzClip>>{};

  /// Asks for each ayah once, and again only after a failure.
  Future<HifzClip> clip(int ayah) => _clips[ayah] ??= _fetch(ayah);

  Future<HifzClip> _fetch(int ayah) async {
    try {
      return await _find(ayah);
    } catch (_) {
      _clips.remove(ayah);
      rethrow;
    }
  }

  /// The next ayahs are brought early, so nothing waits between them.
  Future<void> prepareAfter(int ayah) async {
    final index = ayahs.indexOf(ayah);
    try {
      for (final next in ayahs.skip(index + 1).take(2)) {
        await clip(next);
      }
    } catch (_) {
      // Its own turn asks again.
    }
  }

  /// What follows [state] once its ayah has been heard; null at the end.
  HifzState? after(HifzState state) {
    if (state.held) {
      return HifzState(ayah: state.ayah, round: state.round, held: true);
    }
    final index = ayahs.indexOf(state.ayah);
    if (index + 1 < ayahs.length) {
      return HifzState(ayah: ayahs[index + 1], round: state.round);
    }
    if (plan.rounds != HifzPlan.endless && state.round >= plan.rounds) {
      return null;
    }
    return HifzState(ayah: ayahs.first, round: state.round + 1);
  }

  /// A step chosen by the listener. It stays within the round.
  HifzState? step(HifzState state, int by) {
    final index = ayahs.indexOf(state.ayah) + by;
    if (index < 0 || index >= ayahs.length) return null;
    return HifzState(ayah: ayahs[index], round: state.round, held: state.held);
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
