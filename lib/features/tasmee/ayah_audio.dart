import 'dart:async';
import 'dart:convert';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

/// One ayah within a bundled recitation.
typedef AyahClip = ({String asset, Duration start, Duration end});

/// Where each ayah begins and ends in the recitations shipped with the app.
/// The times hold for those exact files only, so a downloaded copy is not used.
class AyahTimes {
  AyahTimes(String source) {
    for (final MapEntry(:key, :value)
        in (jsonDecode(source) as Map<String, dynamic>).entries) {
      final asset = value['asset'] as String;
      for (final ayah in (value['ayahs'] as Map<String, dynamic>).entries) {
        final [start, end] = (ayah.value as List).cast<int>();
        _clips[(int.parse(key), int.parse(ayah.key))] = (
          asset: asset,
          start: Duration(milliseconds: start),
          end: Duration(milliseconds: end),
        );
      }
    }
  }

  static Future<AyahTimes> load() async =>
      AyahTimes(await rootBundle.loadString('assets/data/ayah-times.json'));

  final _clips = <(int, int), AyahClip>{};

  AyahClip? clip(int surah, int ayah) => _clips[(surah, ayah)];
}

/// Short-lived audio of single ayahs, apart from the recitation player.
abstract class AyahAudio {
  /// Completes when the ayah ends or is stopped.
  Future<void> play(AyahClip clip, {required bool repeat});
  Future<void> setRepeat(bool repeat);
  Future<void> stop();

  /// How much of the ayah has been heard, 0–1.
  Stream<double> get progress;
  Future<void> dispose();
}

class BundledAyahAudio implements AyahAudio {
  final _player = AudioPlayer(
    handleAudioSessionActivation: false,
    handleInterruptions: false,
  );
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _noisy;
  int _request = 0;

  @override
  Future<void> play(AyahClip clip, {required bool repeat}) async {
    final request = ++_request;
    await _player.stop();
    if (request != _request) return;
    await _player.setLoopMode(repeat ? LoopMode.one : LoopMode.off);
    await _player.setAudioSource(
      ClippingAudioSource(
        start: clip.start,
        end: clip.end,
        child: ProgressiveAudioSource(
          Uri.parse('asset:///${clip.asset}'),
          // Without this, iOS estimates positions in a variable bit rate MP3
          // and may start in a neighbouring ayah.
          options: const ProgressiveAudioSourceOptions(
            darwinAssetOptions: DarwinAssetOptions(
              preferPreciseDurationAndTiming: true,
            ),
          ),
        ),
      ),
    );
    if (request != _request) return;
    final session = await AudioSession.instance;
    if (request != _request) return;
    _interruptions ??= session.interruptionEventStream.listen((event) {
      if (event.begin) unawaited(stop());
    });
    _noisy ??= session.becomingNoisyEventStream.listen(
      (_) => unawaited(stop()),
    );
    final active = await session.setActive(true);
    if (request != _request) return;
    if (!active) throw StateError('Audio session unavailable');
    await _player.play();
  }

  @override
  Future<void> setRepeat(bool repeat) =>
      _player.setLoopMode(repeat ? LoopMode.one : LoopMode.off);

  @override
  Future<void> stop() async {
    ++_request;
    await _player.stop();
  }

  @override
  Stream<double> get progress => _player.positionStream.map((position) {
    final total = _player.duration;
    if (total == null || total == Duration.zero) return 0;
    return (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
  });

  @override
  Future<void> dispose() async {
    ++_request;
    await _interruptions?.cancel();
    await _noisy?.cancel();
    await _player.dispose();
  }
}
