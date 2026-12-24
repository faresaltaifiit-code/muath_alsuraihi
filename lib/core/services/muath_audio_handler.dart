import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../constants/adhkar_audio.dart';
import '../../data/models/surah_model.dart';
import '../constants/app_strings.dart';
import 'audio_download_service.dart';
import 'bundled_recordings.dart';
import 'clip_repeat.dart';
import 'hifz_repeat.dart';
import 'shuffle_order.dart';

/// طبقة الصوت الأصلية: قائمة تشغيل محلية تعمل مع شاشة القفل والخلفية.
class MuathAudioHandler extends BaseAudioHandler with SeekHandler {
  MuathAudioHandler() {
    _player.playbackEventStream.listen(_broadcastState);
    // playbackEventStream alone is not guaranteed to emit a regular position
    // update on every iOS playback route. Relay just_audio's position stream
    // so the UI, persistence, and ±10-second controls always use fresh time.
    _player.positionStream.listen((position) {
      _followPassage(position);
      _broadcastState(_player.playbackEvent);
    });
    _player.durationStream.listen(_publishMeasuredDuration);
    _player.processingStateStream.listen(_handleProcessingState);
    _player.currentIndexStream.listen(_countHifzTime);
  }

  Future<void> Function()? finishTasmeeBeforePlayback;

  final AudioPlayer _player = AudioPlayer();
  List<SurahModel> _playlist = const [];
  bool _autoPlayNext = true;
  bool _shuffleEnabled = false;
  final _shuffleOrder = RecitationShuffle();
  bool _stopAtEnd = false;
  int _activePlaylistIndex = 0;
  bool _isAutoAdvancing = false;
  Uri? _artworkUri;

  /// Done once, before the first recording of the app is loaded.
  late final Future<void> _oldRecordingsDropped = dropOldRecordings();

  /// Where the repetition for memorising is, or null when none is running.
  final hifz = ValueNotifier<HifzState?>(null);
  HifzSession? _hifz;
  int _hifzRequest = 0;

  /// Whether the ayah being loaded should play once it is ready.
  bool _hifzWantsPlay = false;
  LoopMode _loopBeforeHifz = LoopMode.off;

  /// When each ayah begins in the passage being played. Empty unless a range
  /// is heard as one recitation.
  List<(Duration, AyahKey)> _marks = const [];

  /// How often «آيات السكينة» is heard, and which hearing this is.
  final clipRepeat = ValueNotifier<ClipRepeat>(noClipRepeat);

  /// The repetition of the recitations, put aside while the clip is loaded.
  LoopMode? _loopBeforeClip;

  bool get _clipLoaded => _hifz == null && _playlist.isNotEmpty &&
      repeatsAsClip(_playlist[_activePlaylistIndex]);

  /// Starts a chosen repetition again from its first hearing.
  void _countClipAgain() =>
      clipRepeat.value = (times: clipRepeat.value.times, time: 1);

  Future<void> _useLoopModeOf(SurahModel audio) async {
    if (repeatsAsClip(audio)) {
      _loopBeforeClip ??= _player.loopMode;
      await _player.setLoopMode(LoopMode.off);
      _countClipAgain();
    } else if (_loopBeforeClip case final loop?) {
      _loopBeforeClip = null;
      await _player.setLoopMode(loop);
    }
  }

  Future<void> _hearClipAgain(ClipRepeat next) async {
    clipRepeat.value = next;
    await _player.seek(Duration.zero);
  }

  Future<void> startHifz(HifzSession session) async {
    if (_hifz == null) _loopBeforeHifz = _player.loopMode;
    _hifz = session;
    _hifzRequest++;
    _hifzWantsPlay = true;
    hifz.value = HifzState.at(session.ayahs.first).copyWith(loading: true);
    await _player.pause();
    await _player.setLoopMode(LoopMode.off);
    await _ensureArtworkUri();
    if (_hifz != session) return;
    queue.add(const []);
    await _playHifz(HifzState.at(session.ayahs.first), autoplay: _hifzWantsPlay);
  }

  /// Loads one ayah with its repetitions and silences. The state names the
  /// ayah at once, so that the page and the controls never lag behind.
  Future<void> _playHifz(HifzState state, {required bool autoplay}) async {
    final session = _hifz;
    if (session == null) return;
    final request = ++_hifzRequest;
    _hifzWantsPlay = autoplay;
    bool stale() => request != _hifzRequest || _hifz != session;
    hifz.value = state.copyWith(loading: true);
    _marks = const [];
    try {
      // An ayah to stay on is heard alone.
      final passage = session.plan.flows && !state.held ? await session.passage(state.key) : null;
      final clip = passage == null
          ? await session.clip(state.key)
          : (uri: passage.uri, duration: passage.duration);
      final pause = session.plan.pause.after(clip.duration);
      final silence = pause == Duration.zero ? null : await _silence(pause);
      if (stale()) return;
      _publishHifz(session.plan, state, clip.duration);
      final times = state.held ? 1 : session.plan.each;
      await _player.setAudioSource(ConcatenatingAudioSource(children: [
        for (var time = 0; time < times; time++) ...[
          AudioSource.uri(clip.uri),
          if (silence != null) AudioSource.uri(silence),
        ],
      ]));
      if (stale()) return;
      hifz.value = hifz.value?.copyWith(loading: false);
      _marks = passage?.marks ?? const [];
      if (_hifzWantsPlay) await play();
      unawaited(passage == null
          ? session.prepareAfter(state.key)
          : session.prepareAfterPassage(HifzState.at(passage.marks.last.$2, round: state.round)));
    } catch (_) {
      if (stale()) return;
      await _player.pause();
      if (stale()) return;
      hifz.value = hifz.value?.copyWith(loading: false, failed: true);
    }
  }

  void _publishHifz(HifzPlan plan, HifzState state, Duration duration) => mediaItem.add(MediaItem(
        id: 'hifz:${state.surah}:${state.ayah}',
        title: '${plan.nameOf(state.surah)} · الآية ${state.ayah}',
        artist: AppStrings.reciterName,
        album: AppStrings.appName,
        artUri: _artworkUri,
        duration: duration,
      ));

  /// Names the ayah being heard within a passage.
  void _followPassage(Duration position) {
    final session = _hifz, state = hifz.value;
    if (session == null || state == null || _marks.isEmpty || state.loading || state.done || state.failed) return;
    var index = 0;
    while (index + 1 < _marks.length && _marks[index + 1].$1 <= position) {
      index++;
    }
    final now = _marks[index].$2;
    if (state.held) {
      // The one to stay on is taken out of the passage before the next begins.
      final next = _marks.indexWhere((mark) => mark.$2 == state.key) + 1;
      if (next > 0 && next < _marks.length &&
          position >= _marks[next].$1 - const Duration(milliseconds: 120)) {
        unawaited(_playHifz(state, autoplay: _player.playing));
      }
      return;
    }
    if (now == state.key) return;
    hifz.value = HifzState.at(now, round: state.round);
    _publishHifz(session.plan, hifz.value!, _player.duration ?? Duration.zero);
  }

  Future<Uri> _silence(Duration length) async {
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}${Platform.pathSeparator}silence_${length.inMilliseconds}.wav');
    final bytes = silentWav(length);
    if (!await file.exists() || await file.length() != bytes.length) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return file.uri;
  }

  void _countHifzTime(int? index) {
    final state = hifz.value, session = _hifz;
    if (index == null || state == null || session == null || state.loading || state.held) return;
    final time = index ~/ (session.plan.pause == HifzPause.none ? 1 : 2) + 1;
    if (time != state.time && time <= session.plan.each) hifz.value = state.copyWith(time: time);
  }

  Future<void> _advanceHifz() async {
    final state = hifz.value, session = _hifz;
    // An ayah chosen while this one ended is already on its way.
    if (state == null || session == null || state.loading) return;
    // The last ayah of a passage may end before its turn was noticed.
    final next = session.after(_marks.isEmpty || state.held
        ? state
        : HifzState.at(_marks.last.$2, round: state.round));
    if (next != null) return _playHifz(next, autoplay: true);
    await _player.pause();
    if (_hifz == session) hifz.value = hifz.value?.copyWith(done: true);
  }

  Future<void> stepHifz(int by) async {
    final state = hifz.value;
    final next = state == null ? null : _hifz?.step(state, by);
    if (next != null) await _playHifz(next, autoplay: _player.playing || state!.failed || state.done);
  }

  void holdHifz(bool held) => hifz.value = hifz.value?.copyWith(held: held);

  Future<void> _endHifz() async {
    if (_hifz == null) return;
    _hifz = null;
    _marks = const [];
    _hifzRequest++;
    hifz.value = null;
    await _player.setLoopMode(_loopBeforeHifz);
  }

  Future<void> loadSurah(
    SurahModel surah, {
    required List<SurahModel> playlist,
    required bool autoPlayNext,
    bool autoplay = false,
    Duration? initialPosition,
    bool Function()? shouldAutoplay,
  }) async {
    final hasLocalDownload =
        await AudioDownloadService.localFileFor(surah.id) != null;
    if (!surah.available ||
        (!surah.isBundled && !hasLocalDownload && !_hasRemoteSource(surah))) {
      throw ArgumentError('هذه التلاوة غير متوفرة حاليًا.');
    }
    await _endHifz();
    await _useLoopModeOf(surah);
    _playlist = playlist
        .where((item) => item.available)
        .map((item) => item.audioPath == surah.audioPath ? surah : item)
        .toList();
    if (!_playlist.any((item) => item.audioPath == surah.audioPath)) _playlist = [surah];
    final startIndex = _playlist.indexWhere((item) => item.audioPath == surah.audioPath);
    _activePlaylistIndex = startIndex < 0 ? 0 : startIndex;
    _autoPlayNext = autoPlayNext;
    await _ensureArtworkUri();
    queue.add(_playlist.map(_mediaItem).toList());
    final source = await _audioSourceFor(surah);
    final duration = await _player.setAudioSource(
      source,
      initialPosition: initialPosition,
    );
    _followShuffleOrder(surah.audioPath);
    _publishCurrentItem(_activePlaylistIndex);
    if (duration != null && mediaItem.value != null) mediaItem.add(mediaItem.value!.copyWith(duration: duration));
    if (autoplay && (shouldAutoplay?.call() ?? true)) unawaited(play());
  }

  bool _hasRemoteSource(SurahModel item) =>
      item.remoteAudioUrl != null && item.remoteAudioUrl!.isNotEmpty;

  Future<AudioSource> _audioSourceFor(SurahModel item) async {
    final tag = _mediaItem(item);
    final localDownload = await AudioDownloadService.localFileFor(item.id);
    if (localDownload != null) return AudioSource.file(localDownload.path, tag: tag);
    if (item.isBundled && item.audioPath.isNotEmpty) {
      await _oldRecordingsDropped;
      return AudioSource.asset(item.audioPath, tag: tag);
    }
    if (_hasRemoteSource(item)) {
      return AudioSource.uri(Uri.parse(item.remoteAudioUrl!), tag: tag);
    }
    throw StateError('No bundled, downloaded, or remote source is available.');
  }

  Future<void> _selectSingleSurah(int index, {required bool autoplay}) async {
    if (index < 0 || index >= _playlist.length) return;
    final item = _playlist[index];
    final source = await _audioSourceFor(item);
    final duration = await _player.setAudioSource(source);
    // Do not change the active item until the replacement source is ready.
    // This keeps the player controls on the current surah if a remote source
    // cannot be reached or a downloaded file is invalid.
    _activePlaylistIndex = index;
    _publishCurrentItem(index);
    if (duration != null && mediaItem.value != null) {
      mediaItem.add(mediaItem.value!.copyWith(duration: duration));
    }
    if (autoplay) await play();
  }

  int _indexOf(String path) =>
      _playlist.indexWhere((item) => item.audioPath == path);

  void _followShuffleOrder(String path) {
    if (!_shuffleEnabled) return;
    final paths = _playlist.map((item) => item.audioPath).toList();
    if (_shuffleOrder.covers(paths)) {
      _shuffleOrder.moveTo(path);
    } else {
      _shuffleOrder.start(paths, path);
    }
  }

  /// The real upcoming order while shuffling, so the phone shows what will
  /// actually play next.
  List<SurahModel> get shuffledUpcoming {
    if (!_shuffleEnabled) return const [];
    final byPath = {for (final item in _playlist) item.audioPath: item};
    return _shuffleOrder.upcoming
        .map((path) => byPath[path])
        .whereType<SurahModel>()
        .toList();
  }

  /// Changes only what plays next. The current recitation is never reloaded.
  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;
    if (enabled && !_shuffleEnabled && _playlist.isNotEmpty) {
      _shuffleOrder.start(
        _playlist.map((item) => item.audioPath).toList(),
        _playlist[_activePlaylistIndex].audioPath,
      );
    }
    _shuffleEnabled = enabled;
    _broadcastState(_player.playbackEvent);
  }

  Future<bool> _isOnDevice(SurahModel item) async =>
      item.isBundled ||
      await AudioDownloadService.localFileFor(item.id) != null;

  void _handleProcessingState(ProcessingState state) {
    if (state != ProcessingState.completed || _isAutoAdvancing) {
      return;
    }
    if (_stopAtEnd) {
      _stopAtEnd = false;
      unawaited(_player.pause());
      return;
    }
    if (_hifz != null) {
      unawaited(_advanceHifz());
      return;
    }
    if (_clipLoaded) {
      final next = nextClipHearing(clipRepeat.value);
      unawaited(next == null ? _player.pause() : _hearClipAgain(next));
      return;
    }
    if (!_autoPlayNext) {
      unawaited(_player.pause());
      return;
    }
    final candidates = _automaticCandidates();
    if (candidates.isEmpty) {
      // Nothing follows: say so, or every screen keeps showing it as playing.
      unawaited(_player.pause());
      return;
    }
    unawaited(_advanceAutomatically(candidates));
  }

  List<int> _automaticCandidates() {
    if (_shuffleEnabled) {
      // At most one complete round, so a fully unreachable list still stops.
      return _shuffleOrder.upcoming
          .map(_indexOf)
          .where((index) => index >= 0 && index != _activePlaylistIndex)
          .toSet()
          .toList();
    }

    return List<int>.generate(
      _playlist.length - _activePlaylistIndex - 1,
      (offset) => _activePlaylistIndex + offset + 1,
    );
  }

  Future<void> _advanceAutomatically(List<int> candidates) async {
    _isAutoAdvancing = true;
    try {
      if (!await _playFirstAvailable(candidates, autoplay: true)) {
        await _player.pause();
      }
    } catch (_) {
      // A failed replacement must leave playback stopped rather than retrying
      // forever in the background.
      await _player.pause();
    } finally {
      _isAutoAdvancing = false;
    }
  }

  /// A stream can fail temporarily in the background, so try the next
  /// available item instead of leaving playback stuck. While shuffling, a
  /// failed stream moves recitations saved on the device to the front.
  Future<bool> _playFirstAvailable(
    List<int> candidates, {
    required bool autoplay,
  }) async {
    var pending = [...candidates];
    while (pending.isNotEmpty) {
      final index = pending.removeAt(0);
      final item = _playlist[index];
      try {
        await _selectSingleSurah(index, autoplay: autoplay);
        _followShuffleOrder(item.audioPath);
        return true;
      } catch (_) {
        if (!_shuffleEnabled || await _isOnDevice(item)) continue;
        final local = <int>[], remote = <int>[];
        for (final other in pending) {
          (await _isOnDevice(_playlist[other]) ? local : remote).add(other);
        }
        pending = [...local, ...remote];
      }
    }
    return false;
  }

  Future<void> _ensureArtworkUri() async {
    if (_artworkUri != null) return;
    try {
      final directory = await getApplicationSupportDirectory();
      final file = File('${directory.path}${Platform.pathSeparator}carplay-artwork.png');
      if (!await file.exists()) {
        final data = await rootBundle.load('assets/images/carplay-artwork.png');
        await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      }
      _artworkUri = file.uri;
    } catch (_) {
      // Artwork is optional metadata, so playback stays available if copying fails.
    }
  }

  MediaItem _mediaItem(SurahModel item) => MediaItem(
        id: item.audioPath,
        title: item.number > 0 ? 'سورة ${item.displayName}' : item.displayName,
        artist: item.number > 0 ? AppStrings.reciterName : item.reciterName,
        album: item.number > 0 ? AppStrings.appName : adhkarAudioIcon(item.id) != null ? 'زادك اليومي' : 'مواقيت الصلاة',
        artUri: _artworkUri,
        duration: item.durationSeconds > 0 ? Duration(seconds: item.durationSeconds) : null,
      );
  void _publishCurrentItem(int? index) { if (index != null && index >= 0 && index < _playlist.length) mediaItem.add(_mediaItem(_playlist[index])); }
  void _publishMeasuredDuration(Duration? duration) { final current = mediaItem.value; if (duration != null && current != null) mediaItem.add(current.copyWith(duration: duration)); }
  @override
  Future<void> play() async {
    await finishTasmeeBeforePlayback?.call();
    final repeated = hifz.value, session = _hifz;
    if (repeated != null && repeated.loading) {
      // The player may still hold something else.
      _hifzWantsPlay = true;
      return;
    }
    if (repeated != null && session != null && (repeated.failed || repeated.done)) {
      return _playHifz(
        repeated.done
            ? HifzState.at(session.ayahs.first)
            : HifzState.at(repeated.key, round: repeated.round, held: repeated.held),
        autoplay: true,
      );
    }
    // Playing something that has ended starts it again from its beginning.
    if (_player.processingState == ProcessingState.completed) {
      if (_clipLoaded) _countClipAgain();
      await _player.seek(Duration.zero, index: _hifz == null ? null : 0);
    }
    // just_audio completes this future only when playback pauses or ends.
    // Waiting for it made a successful resume in the car look like a failure.
    unawaited(_player.play().catchError((Object _) {}));
  }
  @override Future<void> pause() {
    _hifzWantsPlay = false;
    return _player.pause();
  }
  @override Future<void> seek(Duration position) => _player.seek(position);
  @override Future<void> setSpeed(double speed) async {
    await _player.setSpeed(speed);
    _broadcastState(_player.playbackEvent);
  }
  Future<void> setVolume(double value) => _player.setVolume(value);
  Future<void> setAutoPlayNext(bool enabled) async {
    _autoPlayNext = enabled;
    await _player.setLoopMode(LoopMode.off);
  }
  Future<void> setStopAtEnd(bool enabled) async => _stopAtEnd = enabled;
  @override Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async { await _player.setLoopMode(repeatMode == AudioServiceRepeatMode.one ? LoopMode.one : LoopMode.off); }
  @override Future<void> skipToNext() async {
    if (_hifz != null) return stepHifz(1);
    if (_shuffleEnabled) {
      await _playFirstAvailable(_automaticCandidates(), autoplay: _player.playing);
      return;
    }
    if (_activePlaylistIndex + 1 < _playlist.length) {
      await _selectSingleSurah(
        _activePlaylistIndex + 1,
        autoplay: _player.playing,
      );
    }
  }
  @override Future<void> skipToPrevious() async {
    if (_hifz != null) return stepHifz(-1);
    if (_shuffleEnabled) {
      final previous = _shuffleOrder.previous;
      final index = previous == null ? -1 : _indexOf(previous);
      if (index < 0) return;
      await _selectSingleSurah(index, autoplay: _player.playing);
      _shuffleOrder.stepBack();
      return;
    }
    if (_activePlaylistIndex > 0) {
      await _selectSingleSurah(
        _activePlaylistIndex - 1,
        autoplay: _player.playing,
      );
    }
  }
  @override Future<void> rewind() => seek(_safeOffset(const Duration(seconds: -10)));
  @override Future<void> fastForward() => seek(_safeOffset(const Duration(seconds: 10)));
  Duration _safeOffset(Duration amount) { final value = _player.position + amount; if (value < Duration.zero) return Duration.zero; final duration = _player.duration; return duration != null && value > duration ? duration : value; }
  void _broadcastState(PlaybackEvent event) { final playing = _player.playing; playbackState.add(PlaybackState(controls: [MediaControl.skipToPrevious, if (playing) MediaControl.pause else MediaControl.play, MediaControl.skipToNext, MediaControl.stop], systemActions: const {MediaAction.seek, MediaAction.setSpeed, MediaAction.setShuffleMode}, androidCompactActionIndices: const [0, 1, 2], processingState: switch (_player.processingState) { ProcessingState.idle => AudioProcessingState.idle, ProcessingState.loading => AudioProcessingState.loading, ProcessingState.buffering => AudioProcessingState.buffering, ProcessingState.ready => AudioProcessingState.ready, ProcessingState.completed => AudioProcessingState.completed, }, playing: playing, updatePosition: _player.position, bufferedPosition: _player.bufferedPosition, speed: _player.speed, repeatMode: _player.loopMode == LoopMode.one ? AudioServiceRepeatMode.one : AudioServiceRepeatMode.none, shuffleMode: _shuffleEnabled ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none, queueIndex: _hifz == null ? _activePlaylistIndex : null)); }
  @override Future<void> stop() async { await _player.stop(); await _endHifz(); mediaItem.add(null); queue.add([]); return super.stop(); }
}
