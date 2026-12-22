import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/services/audio_download_service.dart';
import '../../core/services/mp3_frames.dart';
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
  List<AyahPiece> flow(SurahModel surah) {
    final known = [
      for (final (number, ayah) in _clips.keys)
        if (number == surah.number) ayah,
    ]..sort();
    final pieces = <AyahPiece>[];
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

/// One piece of a surah as [AyahTimes.flow] gives it.
typedef AyahPiece = ({int ayah, AyahClip clip});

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
    // Another name than the cuts of older versions, which had no index.
    final kept = File(
      '${(await _cache()).path}/verse_${clip.sha256}_${clip.start}_${clip.end}.mp3',
    );
    if (await kept.exists()) return kept.uri;
    final bytes = await _read(clip, surah);
    if (bytes.length != clip.end - clip.start) throw const HttpException('Incomplete ayah');
    // Renamed once whole, so that an interrupted write is never played.
    final partial = File('${kept.path}.part');
    // Without an index the player guesses a longer ayah and waits in silence.
    await partial.writeAsBytes(
        mp3WithIndex(Uint8List.sublistView(bytes, mp3Times(bytes, const []).start)), flush: true);
    await partial.rename(kept.path);
    return kept.uri;
  }

  /// Passages already on the device, so that a step inside one is immediate.
  final _passages = <({String sha256, int start, int end, File file})>[];

  static const _shortest = 1000000, _longest = 6000000;

  /// How long the passage after another one may be, by its first byte.
  final _growth = <(String, int), int>{};

  /// [pieces] of one surah, from the first one on, in a single file that holds
  /// the recitation as it is: nothing is joined, so nothing can be heard
  /// between two ayahs. The first passage is short, to start soon; the ones
  /// after it grow while it plays. [until] is how many pieces it holds.
  Future<({Uri uri, Duration length, List<Duration> at, int until})> passage(
    List<AyahPiece> pieces, SurahModel surah) async {
    final first = pieces.first.clip;
    final kept = _passages.where((item) => item.sha256 == first.sha256 &&
        item.start <= first.start && item.end >= first.end).firstOrNull;
    final size = _growth[(first.sha256, first.start)] ?? _shortest;
    var until = 1;
    while (until < pieces.length &&
        (kept != null ? pieces[until].clip.end <= kept.end : pieces[until - 1].clip.end - first.start < size)) {
      until++;
    }
    final clip = (
      asset: first.asset, sha256: first.sha256, size: first.size,
      start: first.start, end: pieces[until - 1].clip.end, duration: Duration.zero,
    );
    final file = File('${(await _cache()).path}/range_${clip.sha256}_${clip.start}_${clip.end}.mp3');
    if (!await file.exists()) {
      final bytes = await _read(clip, surah);
      if (bytes.length != clip.end - clip.start) throw const HttpException('Incomplete passage');
      final partial = File('${file.path}.part');
      await partial.writeAsBytes(
          mp3WithIndex(Uint8List.sublistView(bytes, mp3Times(bytes, const []).start)), flush: true);
      await partial.rename(file.path);
    }
    final bytes = await file.readAsBytes();
    // Counted from the end, which no tag or index has moved.
    final times = mp3Times(bytes, [
      for (final piece in pieces.take(until)) bytes.length - (clip.end - piece.clip.start),
    ]);
    if (kept == null) {
      _passages.add((sha256: clip.sha256, start: clip.end - (bytes.length - times.start), end: clip.end, file: file));
      _growth[(clip.sha256, clip.end)] = (size * 2).clamp(_shortest, _longest);
    }
    return (uri: file.uri, length: times.length, at: times.at, until: until);
  }

  Future<Uint8List> _slice(File source, int start, int length) async {
    final file = await source.open();
    try {
      await file.setPosition(start);
      return await file.read(length);
    } finally {
      await file.close();
    }
  }

  Future<Uint8List> _read(AyahClip clip, SurahModel surah) async {
    for (final kept in _passages) {
      if (kept.sha256 == clip.sha256 && kept.start <= clip.start && kept.end >= clip.end &&
          await kept.file.exists()) {
        return _slice(kept.file, await kept.file.length() - (kept.end - clip.start), clip.end - clip.start);
      }
    }
    if (clip.asset case final asset?) {
      final data = await rootBundle.load(asset);
      return data.buffer.asUint8List(
        data.offsetInBytes + clip.start,
        clip.end - clip.start,
      );
    }
    final own = await _downloaded(surah.id);
    if (own != null && await own.length() == clip.size) {
      return _slice(own, clip.start, clip.end - clip.start);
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
          .timeout(Duration(seconds: 30 + (clip.end - clip.start) ~/ 40000));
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
  RecitedAyahAudio({AyahRecordings? recordings}) : _recordings = recordings ?? AyahRecordings();

  final AyahRecordings _recordings;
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
