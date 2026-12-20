import 'dart:typed_data';

/// Packs 16 kHz mono speech to a quarter of its size, as a WAV file every
/// audio tool opens (IMA ADPCM), without a codec of the phone.
class ImaWav {
  static const rate = 16000, blockBytes = 256, blockSamples = 505;
  static const headerBytes = 60;

  final _waiting = Int16List(blockSamples);
  int _held = 0, _index = 0;
  int samples = 0, _blocks = 0;

  /// The whole blocks that [pcm] completes.
  Uint8List add(Int16List pcm) {
    final out = BytesBuilder(copy: false);
    samples += pcm.length;
    for (var at = 0; at < pcm.length;) {
      final take = (blockSamples - _held).clamp(0, pcm.length - at);
      _waiting.setRange(_held, _held + take, pcm, at);
      _held += take;
      at += take;
      if (_held == blockSamples) out.add(_block());
    }
    return out.takeBytes();
  }

  /// The last block, filled up with silence.
  Uint8List end() {
    if (_held == 0) return Uint8List(0);
    _waiting.fillRange(_held, blockSamples, 0);
    return _block();
  }

  Uint8List header() {
    final data = _blocks * blockBytes;
    final h = ByteData(headerBytes);
    void text(int at, String s) {
      for (var i = 0; i < 4; i++) {
        h.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    void u32(int at, int v) => h.setUint32(at, v, Endian.little);
    void u16(int at, int v) => h.setUint16(at, v, Endian.little);
    text(0, 'RIFF');
    u32(4, headerBytes - 8 + data);
    text(8, 'WAVE');
    text(12, 'fmt ');
    u32(16, 20);
    u16(20, 0x11);
    u16(22, 1);
    u32(24, rate);
    u32(28, rate * blockBytes ~/ blockSamples);
    u16(32, blockBytes);
    u16(34, 4);
    u16(36, 2);
    u16(38, blockSamples);
    text(40, 'fact');
    u32(44, 4);
    u32(48, samples);
    text(52, 'data');
    u32(56, data);
    return h.buffer.asUint8List();
  }

  Uint8List _block() {
    final out = Uint8List(blockBytes);
    var predicted = _waiting[0];
    ByteData.sublistView(out).setInt16(0, predicted, Endian.little);
    out[2] = _index;
    for (var i = 1; i < blockSamples; i++) {
      var step = _steps[_index];
      var diff = _waiting[i] - predicted;
      var code = 0;
      if (diff < 0) {
        code = 8;
        diff = -diff;
      }
      var change = step >> 3;
      for (var bit = 4; bit > 0; bit >>= 1) {
        if (diff >= step) {
          code |= bit;
          diff -= step;
          change += step;
        }
        step >>= 1;
      }
      predicted = (code & 8 != 0 ? predicted - change : predicted + change)
          .clamp(-32768, 32767);
      _index = (_index + _turns[code & 7]).clamp(0, 88);
      final at = 4 + ((i - 1) >> 1);
      out[at] |= (i - 1).isEven ? code : code << 4;
    }
    _held = 0;
    _blocks++;
    return out;
  }

  static const _turns = [-1, -1, -1, -1, 2, 4, 6, 8];
  static const _steps = [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, //
    45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209,
    230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876,
    963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749,
    3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630,
    9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623,
    27086, 29794, 32767,
  ];
}
