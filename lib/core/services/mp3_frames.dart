import 'dart:typed_data';

/// Reads where time passes in [bytes] of MP3 without decoding it.
///
/// [start] is the first byte of sound, behind any tag or index frame: an index
/// of the whole recording would mislead the player about a part of it.
/// [at] answers each of [offsets] with the time reached there.
({int start, List<Duration> at, Duration length}) mp3Times(Uint8List bytes, List<int> offsets) {
  var i = 0;
  if (bytes.length > 10 && bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
    i = 10 + (bytes[6] << 21 | bytes[7] << 14 | bytes[8] << 7 | bytes[9]);
  }
  int? start;
  var micros = 0.0;
  final at = <Duration>[];
  Duration now() => Duration(microseconds: micros.round());
  while (i + 4 <= bytes.length) {
    final frame = _frame(bytes, i);
    if (frame == null) {
      i++;
      continue;
    }
    if (start == null && _isIndex(bytes, i, frame.size)) {
      i += frame.size;
      continue;
    }
    start ??= i;
    while (at.length < offsets.length && offsets[at.length] <= i) {
      at.add(now());
    }
    micros += frame.micros;
    i += frame.size;
  }
  while (at.length < offsets.length) {
    at.add(now());
  }
  return (start: start ?? 0, at: at, length: now());
}

const _rates = [44100, 48000, 32000];
const _bitrates1 = [32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320];
const _bitrates2 = [8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160];

/// The layer III frame at [i], if there is one.
({int size, double micros})? _frame(Uint8List bytes, int i) {
  if (bytes[i] != 0xFF || bytes[i + 1] & 0xE6 != 0xE2) return null;
  final version = bytes[i + 1] >> 3 & 3, bitrate = bytes[i + 2] >> 4, rate = bytes[i + 2] >> 2 & 3;
  if (version == 1 || bitrate == 0 || bitrate == 15 || rate == 3) return null;
  final first = version == 3;
  final hertz = _rates[rate] ~/ (first ? 1 : version == 2 ? 2 : 4);
  final kbps = (first ? _bitrates1 : _bitrates2)[bitrate - 1];
  return (
    size: (first ? 144 : 72) * kbps * 1000 ~/ hertz + (bytes[i + 2] >> 1 & 1),
    micros: (first ? 1152 : 576) * 1000000 / hertz,
  );
}

bool _isIndex(Uint8List bytes, int i, int size) {
  final end = i + size < bytes.length ? i + size : bytes.length;
  for (var j = i + 4; j + 4 <= end && j < i + 40; j++) {
    final tag = String.fromCharCodes(bytes, j, j + 4);
    if (tag == 'Xing' || tag == 'Info' || tag == 'VBRI') return true;
  }
  return false;
}

/// [sound] behind a frame that tells players how long it really lasts. They
/// would otherwise guess from its first frame, and these recordings change
/// their rate as they go.
Uint8List mp3WithIndex(Uint8List sound) {
  final starts = <int>[];
  for (var i = 0; i + 4 <= sound.length;) {
    final frame = _frame(sound, i);
    if (frame == null) {
      i++;
      continue;
    }
    starts.add(i);
    i += frame.size;
  }
  if (starts.isEmpty) return sound;
  final first = starts.first;
  final version1 = sound[first + 1] >> 3 & 3 == 3, mono = sound[first + 3] >> 6 == 3;
  final header = [
    0xFF,
    sound[first + 1] | 1,
    // 128 kbps has room for the table at every rate.
    (version1 ? 9 : 12) << 4 | sound[first + 2] & 0x0C,
    sound[first + 3],
  ];
  final index = Uint8List(_frame(Uint8List.fromList(header), 0)!.size)..setAll(0, header);
  final data = ByteData.sublistView(index);
  final at = 4 + (version1 ? (mono ? 17 : 32) : (mono ? 9 : 17));
  final total = index.length + sound.length;
  index.setAll(at, 'Xing'.codeUnits);
  data
    ..setUint32(at + 4, 7)
    ..setUint32(at + 8, starts.length)
    ..setUint32(at + 12, total);
  for (var percent = 0; percent < 100; percent++) {
    final byte = index.length + starts[starts.length * percent ~/ 100];
    index[at + 16 + percent] = (byte * 256 ~/ total).clamp(0, 255);
  }
  return Uint8List(total)..setAll(0, index)..setAll(index.length, sound);
}
