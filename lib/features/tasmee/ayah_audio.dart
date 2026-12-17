import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/services/audio_download_service.dart';
import '../../data/models/surah_model.dart';

/// The bytes of one ayah, [start] to [end], within the recording of [size]
/// bytes whose SHA-256 is [sha256]. [asset] is set when the app ships it.
typedef AyahClip = ({
  String? asset,
  String sha256,
  int size,
  int start,
  int end,
  Duration duration,
});

/// Where each ayah lies in the recitations. MP3 frames stand alone, so whole
/// frames cut from a recording play as they are: no player has to find a time
/// in a long file, and only the ayah itself is ever downloaded.
class AyahTimes {
  AyahTimes(String source) {
    for (final MapEntry(:key, :value)
        in (jsonDecode(source) as Map<String, dynamic>).entries) {
      for (final ayah in (value['ayahs'] as Map<String, dynamic>).entries) {
        final [start, end, ms] = (ayah.value as List).cast<int>();
        _clips[(int.parse(key), int.parse(ayah.key))] = (
          asset: value['asset'] as String?,
          sha256: value['sha256'] as String,
          size: value['size'] as int,
          start: start,
          end: end,
          duration: Duration(milliseconds: ms),
        );
      }
    }
  }

  static Future<AyahTimes> load() async =>
      AyahTimes(await rootBundle.loadString('assets/data/ayah-times.json'));

  final _clips = <(int, int), AyahClip>{};

  AyahClip? clip(int surah, int ayah) => _clips[(surah, ayah)];

  /// The clip, unless the catalog now offers another recording of the surah.
  AyahClip? clipFor(SurahModel surah, int ayah) {
    final clip = this.clip(surah.number, ayah);
    if (clip == null || clip.asset != null) return clip;
    return surah.checksum?.toLowerCase() == clip.sha256 ? clip : null;
  }

  /// The whole surah in pieces that follow each other as they were recited:
  /// the first one brings the basmala, and an ayah that was not told apart
  /// comes with its neighbour. Each piece has the number of its first ayah.
  List<({int ayah, AyahClip clip})> flow(SurahModel surah) {
    final known = [
      for (final (number, ayah) in _clips.keys)
        if (number == surah.number) ayah,
    ]..sort();
    final pieces = <({int ayah, AyahClip clip})>[];
    var at = 0, expected = 1;
    for (final (index, ayah) in known.indexed) {
      final clip = clipFor(surah, ayah);
      if (clip == null) return const [];
      AyahClip piece(int start, int end) => (
        asset: clip.asset,
        sha256: clip.sha256,
        size: clip.size,
        start: start,
        end: end,
        duration: clip.duration * ((end - start) / (clip.end - clip.start)),
      );
      var start = at == 0 ? 0 : clip.start;
      // Less than a second holds no ayah.
      if (ayah > expected && clip.start - at > 20000) {
        pieces.add((ayah: expected, clip: piece(at, clip.start)));
        start = clip.start;
      }
      final next = index + 1 < known.length && known[index + 1] == ayah + 1
          ? this.clip(surah.number, ayah + 1)
          : null;
      at = next?.start ?? clip.end;
      pieces.add((ayah: ayah, clip: piece(start, at)));
      expected = ayah + 1;
    }
    return pieces;
  }
}

/// Cuts a clip out of the shipped or downloaded recording, or fetches just its
/// bytes, and keeps it for the next time.
class AyahRecordings {
  AyahRecordings({
    http.Client Function()? client,
    Future<File?> Function(String id)? downloaded,
    Future<Directory> Function()? cache,
  }) : _client = client ?? http.Client.new,
       _downloaded = downloaded ?? AudioDownloadService.localFileFor,
       _cache = cache ?? getTemporaryDirectory;

  final http.Client Function() _client;
  final Future<File?> Function(String id) _downloaded;
  final Future<Directory> Function() _cache;

  Future<Uri> find(AyahClip clip, SurahModel surah) async {
    final length = clip.end - clip.start;
    final kept = File(
      '${(await _cache()).path}/ayah_${clip.sha256}_${clip.start}_${clip.end}.mp3',
    );
    if (await kept.exists() && await kept.length() == length) return kept.uri;
    final bytes = await _read(clip, surah);
    if (bytes.length != length) throw const HttpException('Incomplete ayah');
    // Renamed once whole, so that an interrupted write is never played.
    final partial = File('${kept.path}.part');
    await partial.writeAsBytes(bytes, flush: true);
    await partial.rename(kept.path);
    return kept.uri;
  }

  Future<Uint8List> _read(AyahClip clip, SurahModel surah) async {
    if (clip.asset case final asset?) {
      final data = await rootBundle.load(asset);
      return data.buffer.asUint8List(
        data.offsetInBytes + clip.start,
        clip.end - clip.start,
      );
    }
    final own = await _downloaded(surah.id);
    if (own != null && await own.length() == clip.size) {
      final file = await own.open();
      try {
        await file.setPosition(clip.start);
        return await file.read(clip.end - clip.start);
      } finally {
        await file.close();
      }
    }
    final url = surah.remoteAudioUrl;
    if (url == null || url.isEmpty) throw const HttpException('No recording');
    final client = _client();
    try {
      final response = await client
          .get(
            Uri.parse(url),
            headers: {
              HttpHeaders.rangeHeader: 'bytes=${clip.start}-${clip.end - 1}',
            },
          )
          .timeout(const Duration(seconds: 30));
      final range = response.headers[HttpHeaders.contentRangeHeader];
      if (response.statusCode != HttpStatus.partialContent ||
          range != 'bytes ${clip.start}-${clip.end - 1}/${clip.size}') {
        throw const HttpException('Unexpected recording');
      }
      return response.bodyBytes;
    } finally {
      client.close();
    }
  }
}

/// Short-lived audio of single ayahs, apart from the recitation player.
abstract class AyahAudio {
  /// Completes when the ayah ends or is stopped. Calls [onReady] once the
  /// recording is at hand, which may take a download.
  Future<void> play(
    AyahClip clip, {
    required SurahModel surah,
    required bool repeat,
    required VoidCallback onReady,
  });
  Future<void> setRepeat(bool repeat);
  Future<void> stop();

  /// How much of the ayah has been heard, 0–1.
  Stream<double> get progress;
  Future<void> dispose();
}

class RecitedAyahAudio implements AyahAudio {
  final _recordings = AyahRecordings();
  final _player = AudioPlayer(
    handleAudioSessionActivation: false,
    handleInterruptions: false,
  );
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _noisy;
  int _request = 0;
  Duration _duration = Duration.zero;

  @override
  Future<void> play(
    AyahClip clip, {
    required SurahModel surah,
    required bool repeat,
    required VoidCallback onReady,
  }) async {
    final request = ++_request;
    await _player.stop();
    if (request != _request) return;
    final recording = await _recordings.find(clip, surah);
    if (request != _request) return;
    await _player.setLoopMode(repeat ? LoopMode.one : LoopMode.off);
    _duration = clip.duration;
    await _player.setAudioSource(AudioSource.uri(recording));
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
    onReady();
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
    if (_duration == Duration.zero) return 0;
    return (position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0);
  });

  @override
  Future<void> dispose() async {
    ++_request;
    await _interruptions?.cancel();
    await _noisy?.cancel();
    await _player.dispose();
  }
}
