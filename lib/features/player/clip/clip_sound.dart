import 'dart:math' as math;
import 'dart:typed_data';

/// What the picture needs to know of the sound: when each ayah gives way to the
/// next, and how high the bars stand in every frame.
class ClipSound {
  ClipSound._(this.frames, this.levels, this.changes);

  static const fps = 30, bars = 17;
  static const _half = bars ~/ 2 + 1, _size = 2048;

  /// How long an ayah takes to leave, and the next one to come in after it.
  static const _fade = .2, _leaves = -.12, _comes = .1;

  final int frames;

  /// [bars] heights for each frame, 0 to 255.
  final Uint8List levels;

  /// The seconds at which the second ayah and those after it begin.
  final List<double> changes;

  /// Measures [samples], which hold [channels] side by side. [starts] are where
  /// the recording says that each ayah begins; the change is moved into the
  /// pause beside it.
  factory ClipSound(Int16List samples, int rate, int channels, List<double> starts) {
    // A third of the usual rate still holds all that the bars show.
    final step = math.max(1, rate ~/ 14000), hertz = rate / step;
    final x = Float64List(samples.length ~/ channels ~/ step);
    for (var i = 0; i < x.length; i++) {
      var sum = 0;
      for (var k = 0; k < step * channels; k++) {
        sum += samples[i * step * channels + k];
      }
      x[i] = sum / (step * channels * 32768);
    }
    final frames = math.max(1, x.length * fps ~/ hertz);
    return ClipSound._(frames, _levels(x, hertz, frames), [
      for (final start in starts.skip(1)) _pause(x, hertz, start) - .05,
    ]);
  }

  /// The quietest moment within half a second of [near].
  static double _pause(Float64List x, double hertz, double near) {
    final width = (hertz * .08).round(), hop = (hertz * .02).round();
    var best = double.infinity, at = near;
    for (var i = math.max(0, ((near - .6) * hertz).round()); i + width < x.length && i < (near + .6) * hertz; i += hop) {
      var sum = 0.0;
      for (var k = i; k < i + width; k++) {
        sum += x[k] * x[k];
      }
      if (sum < best) {
        best = sum;
        at = (i + width / 2) / hertz;
      }
    }
    return at;
  }

  static Uint8List _levels(Float64List x, double hertz, int frames) {
    final width = math.min(_size, (hertz * .1).round());
    final window = [for (var i = 0; i < width; i++) .5 - .5 * math.cos(2 * math.pi * i / (width - 1))];
    // From the depth of a voice to its sharpest letters.
    int bin(int band) => (110 * math.pow(4200 / 110, band / _half) * _size / hertz).round();
    final edges = [for (var band = 0; band <= _half; band++) bin(band)];
    final bands = [for (var band = 0; band < _half; band++) Float64List(frames)], loud = Float64List(frames);
    final re = Float64List(_size), im = Float64List(_size);
    for (var frame = 0; frame < frames; frame++) {
      final from = (frame * hertz / fps - width / 2).round();
      var sum = 0.0;
      re.fillRange(0, _size, 0);
      im.fillRange(0, _size, 0);
      for (var i = 0; i < width; i++) {
        final at = from + i;
        if (at < 0 || at >= x.length) continue;
        re[i] = x[at] * window[i];
        sum += x[at] * x[at];
      }
      loud[frame] = math.sqrt(sum / width);
      _transform(re, im);
      for (var band = 0; band < _half; band++) {
        final end = math.max(edges[band] + 1, edges[band + 1]);
        var power = 0.0;
        for (var k = edges[band]; k < end; k++) {
          power += re[k] * re[k] + im[k] * im[k];
        }
        bands[band][frame] = 10 * math.log(power / (end - edges[band]) + 1e-9) / math.ln10;
      }
    }
    double top(Float64List values, double part) =>
        (Float64List.fromList(values)..sort())[((frames - 1) * part).round()];
    final loudest = math.max(top(loud, .9), 1e-4);
    final out = Uint8List(frames * bars);
    for (var band = 0; band < _half; band++) {
      final high = top(bands[band], .95);
      var now = 0.0;
      for (var frame = 0; frame < frames; frame++) {
        // Each band against its own loud moments; up quickly and down gently.
        final wanted = math.pow(((bands[band][frame] - high + 30) / 30).clamp(0.0, 1.0), 1.5);
        now += (wanted - now) * (wanted > now ? .3 : .12);
        var near = 0.0, count = 0;
        for (var k = math.max(0, frame - 4); k <= math.min(frames - 1, frame + 4); k++) {
          near += math.pow((loud[k] / loudest).clamp(0.0, 1.0), .6);
          count++;
        }
        // Tall in the middle, and as tall as he is loud.
        final height = now * (1 - .58 * band / (_half - 1)) * (.35 + .65 * near / count);
        final value = ((.12 + .88 * height) * 255).round();
        out[frame * bars + bars ~/ 2 - band] = out[frame * bars + bars ~/ 2 + band] = value;
      }
    }
    return out;
  }

  /// The usual fast Fourier transform, in place.
  static void _transform(Float64List re, Float64List im) {
    for (var i = 1, j = 0; i < _size; i++) {
      var bit = _size >> 1;
      for (; j & bit != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final r = re[i], m = im[i];
        re[i] = re[j];
        im[i] = im[j];
        re[j] = r;
        im[j] = m;
      }
    }
    for (var length = 2; length <= _size; length <<= 1) {
      final turn = _size ~/ length, half = length >> 1;
      for (var i = 0; i < _size; i += length) {
        for (var k = 0; k < half; k++) {
          final c = _cos[k * turn], s = _sin[k * turn], a = i + k, b = a + half;
          final r = re[b] * c - im[b] * s, m = re[b] * s + im[b] * c;
          re[b] = re[a] - r;
          im[b] = im[a] - m;
          re[a] += r;
          im[a] += m;
        }
      }
    }
  }

  static final _cos = [for (var i = 0; i < _size ~/ 2; i++) math.cos(-2 * math.pi * i / _size)];
  static final _sin = [for (var i = 0; i < _size ~/ 2; i++) math.sin(-2 * math.pi * i / _size)];

  /// Which ayah is on the picture at [second], and how much of it shows. One
  /// has gone before the next comes, so that two are never read together.
  ({int verse, double alpha}) shown(double second) {
    var verse = 0;
    while (verse < changes.length && second >= changes[verse] + _comes) {
      verse++;
    }
    var alpha = 1.0;
    if (verse > 0) alpha = (second - changes[verse - 1] - _comes) / _fade;
    if (verse < changes.length) {
      alpha = math.min(alpha, 1 - (second - changes[verse] - _leaves) / _fade);
    }
    return (verse: verse, alpha: alpha.clamp(0.0, 1.0));
  }

  /// How many seconds the introduction of the app stands after the recitation.
  static const ending = 5;
  static const film = 3;

  int get allFrames => frames + ending * fps;

  /// [shown] with the ending: the last ayah and the bars go, and the picture
  /// after the ayahs comes in their place.
  ({int verse, double alpha, double bars}) seen(double second) {
    final after = second - frames / fps;
    if (after < 0) {
      final now = shown(second);
      return (verse: now.verse, alpha: now.alpha, bars: 1);
    }
    final left = (1 - after / .3).clamp(0.0, 1.0);
    if (left > 0) return (verse: changes.length, alpha: left, bars: left);
    return (verse: changes.length + 1, alpha: ((after - .3) / .4).clamp(0.0, 1.0), bars: 0);
  }

  /// [seen] for every frame, as the phone's video maker takes it: [film]
  /// numbers each, the picture, how much of it, and how much of the bars.
  Int32List get shows {
    final out = Int32List(allFrames * film);
    for (var frame = 0; frame < allFrames; frame++) {
      final now = seen(frame / fps);
      out[frame * film] = now.verse;
      out[frame * film + 1] = (now.alpha * 255).round();
      out[frame * film + 2] = (now.bars * 255).round();
    }
    return out;
  }

  /// The heights of the bars, which stay as they were while they go.
  Uint8List get allLevels {
    final out = Uint8List(allFrames * bars)..setAll(0, levels);
    for (var at = levels.length; at < out.length; at++) {
      out[at] = out[at - bars];
    }
    return out;
  }
}
