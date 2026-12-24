import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/services/clip_repeat.dart';
import '../core/services/hifz_repeat.dart';
export '../core/services/clip_repeat.dart' show ClipRepeat;
import '../core/services/muath_audio_handler.dart';
import '../core/constants/adhan_content.dart';
import '../core/constants/adhkar_audio.dart';
import '../core/constants/retired_audio.dart';
import '../core/utils/ready_preferences.dart';
import '../data/models/surah_model.dart';
import '../features/tasmee/ayah_audio.dart';

class PlayerProvider extends ChangeNotifier {
  static const _lastPlaybackKey = 'last_playback';
  static const _recentPlaybackKey = 'recent_playback';
  static const _retiredStatsKey = 'local_listening_stats_v1';
  static const _retiredStatsEnabledKey = 'local_listening_stats_enabled';
  static const _recentLimit = 10;
  /// At most this much listening is lost if iOS closes the app suddenly.
  static const _savePeriod = Duration(seconds: 10);
  static final _prayerAudioIds = {kAdhanAudio.id, kNafisAdhanAudio.id, for (final item in kAdhkarAudio) item.id, kSakinahAudio.id};
  PlayerProvider() {
    // Home shows it in its first frame, long before the audio is ready.
    if (readyPreferences case final preferences?) _readLastPlayback(preferences);
  }
  @visibleForTesting
  PlayerProvider.forTesting({required AudioHandler handler, required SurahModel surah, required Duration position, List<SurahModel> playlist = const [], bool listen = false}) {
    _handler = handler;
    _currentSurah = surah;
    _position = position;
    _hasPlaybackInSession = true;
    _sourceReady = true;
    _playlist = playlist;
    if (listen) _listenToHandler();
  }
  AudioHandler? _handler;
  Future<void>? _initialization;
  StreamSubscription<PlaybackState>? _playbackSubscription;
  StreamSubscription<MediaItem?>? _mediaItemSubscription;
  Timer? _sleepTimer;
  Timer? _fadeTimer;
  Timer? _saveTimer;

  List<SurahModel> _playlist = const [];
  List<SurahModel> _catalogPlaylist = const [];
  bool _usesCustomPlaylist = false;
  SurahModel? _currentSurah;
  SurahModel? _lastSurah;
  List<ListeningHistoryEntry> _recentHistory = const [];
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _lastPosition = Duration.zero;
  Duration? _savedPosition;
  /// False while a recitation is being replaced, when the reported position
  /// does not belong to [_currentSurah] yet.
  bool _sourceReady = false;
  bool _replacingSource = false;
  bool _isPlaying = false;
  bool _hasPlaybackInSession = false;
  bool _miniPlayerHidden = false;
  bool _closingPlayback = false;
  bool _isReady = false;
  bool _autoPlayNext = true;
  bool _shuffleEnabled = false;
  bool _sleepAtEnd = false;
  bool _sleepEndFadeStarted = false;
  double _speed = 1;
  AudioServiceRepeatMode _repeatMode = AudioServiceRepeatMode.none;
  ClipRepeat _clipRepeat = noClipRepeat;
  String? _error;

  /// The repetition for memorising, apart from the recitation being listened
  /// to: only one of them exists at a time.
  final hifz = ValueNotifier<HifzState?>(null);
  HifzPlan? _hifzPlan;
  HifzPlan? get hifzPlan => _hifzPlan;
  bool get hifzPlaying => _isPlaying && hifz.value != null;
  Future<AyahTimes>? _ayahTimes;
  final _ayahRecordings = AyahRecordings();

  SurahModel? get currentSurah => _currentSurah;
  SurahModel? get lastSurah => _lastSurah;

  /// Stored only on this device. Nothing in this list is sent anywhere.
  List<ListeningHistoryEntry> get recentHistory =>
      List.unmodifiable(_recentHistory);

  /// Compatibility view for existing callers that only need the surah models.
  List<SurahModel> get recentSurahs =>
      List.unmodifiable(_recentHistory.map((entry) => entry.surah));
  Duration get position => _position;
  Duration get duration => _duration;
  Duration get lastPosition => _lastPosition;
  bool get isPlaying => _isPlaying;

  /// True only after the user starts or resumes playback in this app session.
  bool get hasPlaybackInSession => _hasPlaybackInSession;
  bool get miniPlayerVisible => _currentSurah != null && _hasPlaybackInSession;

  /// Hidden, the mini player is a small strip that stops, resumes and brings it
  /// back. It never disappears while a recitation is open.
  bool get miniPlayerHidden => _miniPlayerHidden;
  void setMiniPlayerHidden(bool hidden) {
    _miniPlayerHidden = hidden;
    notifyListeners();
  }

  bool get isReady => _isReady;
  bool get autoPlayNext => _autoPlayNext;
  bool get shuffleEnabled => _shuffleEnabled;
  double get speed => _speed;
  AudioServiceRepeatMode get repeatMode => _repeatMode;

  /// The repetition of «آيات السكينة», apart from that of the recitations.
  ClipRepeat get clipRepeat => _clipRepeat;
  bool get hasSleepTimer => _sleepTimer?.isActive ?? false;
  bool get sleepAtEnd => _sleepAtEnd;
  String? get error => _error;
  List<SurahModel> get upcomingSurahs {
    final current = _currentSurah;
    if (current == null) return const [];
    final index =
        _playlist.indexWhere((item) => item.audioPath == current.audioPath);
    if (index < 0) return const [];
    if (_shuffleEnabled) {
      final handler = _handler;
      if (handler is MuathAudioHandler) return handler.shuffledUpcoming;
      return _playlist
          .where((item) => item.audioPath != current.audioPath)
          .toList();
    }
    return _playlist.skip(index + 1).toList();
  }

  Future<void> playFromQueue(SurahModel surah) =>
      prepareSurah(surah, autoplay: true, keepCurrentPlaylist: true);

  /// Plays the complete adhan after a person opens a prayer notification.
  Future<void> playAdhan() async {
    final prefs = await SharedPreferences.getInstance();
    final voice = AdhanVoice.fromStored(prefs.getString(adhanVoicePreferenceKey));
    await prepareSurah(voice.audio, autoplay: true);
  }

  /// Explicit notification taps start the exact bundled audio from the payload.
  /// Opening the existing player is not a new playback request.
  Future<void> playPrayerNotification(SurahModel audio, {
    required bool Function() stillCurrent,
  }) async {
    try {
      await initialize();
      if (!stillCurrent()) return;
      final session = await AudioSession.instance;
      final active = await session.setActive(true);
      if (!stillCurrent()) return;
      if (!active) throw StateError('Audio session not available');
      await prepareSurah(audio, autoplay: true);
    } catch (_) {
      if (!stillCurrent()) return;
      _error = 'تعذر تشغيل صوت الصلاة الآن. حاول مرة أخرى.';
      notifyListeners();
    }
  }

  Future<void> initialize() => _initialization ??= _initializeOrForget();

  /// A failed start is not remembered, so that the next tap tries again.
  Future<void> _initializeOrForget() async {
    try {
      await _initialize();
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<void> _initialize() async {
    if (_handler != null) return;
    final audioSession = await AudioSession.instance;
    await audioSession.configure(AudioSessionConfiguration.music());
    _handler = await AudioService.init(
      builder: MuathAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'muath_alsuraihi_audio',
        androidNotificationChannelName: 'مُعين المسلم',
        androidNotificationIcon: 'drawable/ic_notification',
        androidStopForegroundOnPause: true,
      ),
    );
    _listenToHandler();
    (_handler! as MuathAudioHandler)
      ..hifz.addListener(_followHifz)
      ..clipRepeat.addListener(_followClip);
    _isReady = true;
    await _removeRetiredListeningStats();
    // Unless it was read already, when the app opened.
    if (_lastSurah == null) _readLastPlayback(await SharedPreferences.getInstance());
    await _restoreRecentPlayback();
    notifyListeners();
  }

  void _listenToHandler() {
    _playbackSubscription = _handler!.playbackState.listen((state) {
      if (_closingPlayback) return;
      if (hifz.value != null) {
        if (_isPlaying == state.playing && _speed == state.speed) return;
        _isPlaying = state.playing;
        _speed = state.speed;
        notifyListeners();
        return;
      }
      if (_currentSurah == null) return;
      final paused = _isPlaying && !state.playing;
      if (_sourceReady) _position = state.updatePosition;
      _isPlaying = state.playing;
      _speed = state.speed;
      _repeatMode = state.repeatMode;
      _shuffleEnabled = state.shuffleMode != AudioServiceShuffleMode.none;
      _beginEndSleepFadeIfNeeded();
      paused ? unawaited(savePosition()) : _scheduleSave();
      notifyListeners();
    });
    _mediaItemSubscription = _handler!.mediaItem.listen((item) {
      if (_closingPlayback) return;
      if (item == null || hifz.value != null) return;
      _duration = item.duration ?? _duration;
      final active = _playlist.where((surah) => surah.audioPath == item.id);
      if (!_replacingSource && active.isNotEmpty && active.first.audioPath != _currentSurah?.audioPath) {
        // The handler moved on by itself: a new recitation starts at zero.
        _currentSurah = active.first;
        _position = Duration.zero;
        _sourceReady = true;
        unawaited(savePosition());
      }
      notifyListeners();
    });
  }

  Future<void> _removeRetiredListeningStats() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_retiredStatsKey);
    await preferences.remove(_retiredStatsEnabledKey);
  }

  void setPlaylist(List<SurahModel> value) {
    final available = value.where((item) => item.available).toList();
    final sameSources = listEquals(
      _catalogPlaylist.map((item) => item.remoteAudioUrl).toList(),
      available.map((item) => item.remoteAudioUrl).toList(),
    );
    final sameBundledState = listEquals(
      _catalogPlaylist.map((item) => item.isBundled).toList(),
      available.map((item) => item.isBundled).toList(),
    );
    if (sameSources && sameBundledState) {
      return;
    }
    _catalogPlaylist = available;
    if (!_usesCustomPlaylist) _playlist = available;
  }

  /// Starts an explicit user playlist, such as the Favorites collection.
  /// The audio handler receives this queue, so next/previous stay inside it.
  /// Leave [shuffled] out to keep the listener's current shuffle choice.
  Future<void> playPlaylist(
    List<SurahModel> items, {
    SurahModel? initialSurah,
    bool? shuffled,
    bool Function()? shouldAutoplay,
  }) async {
    final available = items.where((item) => item.available).toList();
    if (available.isEmpty) return;
    await initialize();
    if (shouldAutoplay != null && !shouldAutoplay()) return;
    if (shuffled != null) await setShuffle(shuffled);
    _usesCustomPlaylist = true;
    _playlist = available;
    final selected = initialSurah != null &&
            available.any((item) => item.audioPath == initialSurah.audioPath)
        ? initialSurah
        : (shuffled == true
            ? available[Random().nextInt(available.length)]
            : available.first);
    await prepareSurah(
      selected,
      autoplay: true,
      keepCurrentPlaylist: true,
      shouldAutoplay: shouldAutoplay,
    );
  }

  Future<void> prepareSurah(
    SurahModel surah, {
    bool autoplay = false,
    Duration? initialPosition,
    bool keepCurrentPlaylist = false,
    bool Function()? shouldAutoplay,
  }) async {
    await initialize();
    if (!keepCurrentPlaylist) {
      _usesCustomPlaylist = false;
      if (_catalogPlaylist.isNotEmpty) _playlist = _catalogPlaylist;
    }
    _error = null;
    if (!surah.available) {
      _error = 'تلاوة سورة ${surah.displayName} غير متوفرة حاليًا.';
      notifyListeners();
      return;
    }
    await savePosition();
    _sourceReady = false;
    _replacingSource = true;
    _currentSurah = surah;
    _position = initialPosition ?? Duration.zero;
    _duration = surah.durationSeconds > 0
        ? Duration(seconds: surah.durationSeconds)
        : Duration.zero;
    notifyListeners();
    try {
      // Keep an explicit queue whenever it contains the item; otherwise a
      // stand-alone item, such as the adhkar, stays as a one-item queue.
      final sourceList = _playlist.any(
        (item) => item.audioPath == surah.audioPath,
      )
          ? _playlist
          : <SurahModel>[surah];
      // Keep the provider queue aligned with the queue sent to audio_service,
      // so the "Up next" screen always describes the audio that is playing.
      _playlist = sourceList;
      await (_handler! as MuathAudioHandler).loadSurah(
        surah,
        playlist: sourceList,
        autoPlayNext: _autoPlayNext,
        autoplay: autoplay,
        initialPosition: initialPosition,
        shouldAutoplay: shouldAutoplay,
      );
      _sourceReady = true;
      if (shouldAutoplay != null && !shouldAutoplay()) return;
      _hasPlaybackInSession = true;
      await _savePlayback();
      notifyListeners();
    } catch (_) {
      _error = surah.remoteAudioUrl?.isNotEmpty == true
          ? 'تعذر تشغيل البث. تأكد من اتصال الإنترنت ثم أعد المحاولة.'
          : 'تعذر تشغيل ملف التلاوة المحلي.';
      notifyListeners();
    } finally {
      _replacingSource = false;
    }
  }

  Future<void> retryCurrent() async {
    final surah = _currentSurah;
    if (surah == null) return;
    await prepareSurah(surah, autoplay: true, keepCurrentPlaylist: true);
  }

  Future<void> resumeLast({bool Function()? shouldAutoplay}) async {
    final surah = _lastSurah;
    if (surah == null) return;
    // A recitation that had already finished starts again from its beginning.
    final finished = surah.durationSeconds > 0 &&
        _lastPosition.inSeconds >= surah.durationSeconds - 2;
    await prepareSurah(surah, autoplay: true, initialPosition: finished ? Duration.zero : _lastPosition, shouldAutoplay: shouldAutoplay);
  }

  Future<void> beginTasmeeAudio(Future<void> Function() finishTasmee) async {
    await initialize();
    final handler = _handler! as MuathAudioHandler;
    handler.finishTasmeeBeforePlayback = finishTasmee;
    await handler.pause();
  }

  void endTasmeeAudio() {
    final handler = _handler;
    if (handler is MuathAudioHandler) handler.finishTasmeeBeforePlayback = null;
  }

  /// Plays the ayahs of [plan] from [surahs], by number. Returns what the
  /// listener should know: that it could not start, or which have no recording.
  Future<String?> startHifz(Map<int, SurahModel> surahs, HifzPlan plan) async {
    final AyahTimes times;
    try {
      await initialize();
      times = await (_ayahTimes ??= AyahTimes.load());
    } catch (_) {
      _ayahTimes = null;
      return 'تعذر بدء التشغيل. حاول مرة أخرى.';
    }
    final clips = <AyahKey, AyahClip>{};
    final flow = <int, List<AyahPiece>>{};
    final silent = <String>[];
    for (var number = plan.surah; number <= plan.lastSurah; number++) {
      final surah = surahs[number];
      if (plan.flows) {
        final pieces = surah == null ? const <AyahPiece>[] : times.flow(surah);
        for (final (index, piece) in pieces.indexed) {
          if (number == plan.lastSurah && piece.ayah > plan.last) break;
          // A piece may hold the chosen ayah behind another one.
          if (number == plan.surah && index + 1 < pieces.length &&
              pieces[index + 1].ayah <= plan.first) continue;
          clips[(number, piece.ayah)] = piece.clip;
          (flow[number] ??= []).add(piece);
        }
        if (pieces.isEmpty) silent.add('سورة ${plan.nameOf(number)}');
        continue;
      }
      for (var ayah = plan.first; ayah <= plan.last; ayah++) {
        final clip = surah == null ? null : times.clipFor(surah, ayah);
        clip == null ? silent.add('$ayah') : clips[(number, ayah)] = clip;
      }
    }
    if (clips.isEmpty) return 'لا يوجد صوت مستقل لهذه الآيات. اختر آيات أخرى.';
    // The recitation keeps its place, to be resumed later.
    await savePosition();
    _saveTimer?.cancel();
    _currentSurah = null;
    _sourceReady = false;
    _hasPlaybackInSession = false;
    _error = null;
    _hifzPlan = plan;
    final session = HifzSession(plan, clips.keys.toList(), (ayah) async {
      final clip = clips[ayah]!;
      return (uri: await _ayahRecordings.find(clip, surahs[ayah.$1]!), duration: clip.duration);
    }, passage: !plan.flows ? null : (from) async {
      final pieces = flow[from.$1]!.skipWhile((piece) => piece.ayah != from.$2).toList();
      final passage = await _ayahRecordings.passage(pieces, surahs[from.$1]!);
      return (uri: passage.uri, duration: passage.length, marks: [
        for (var i = 0; i < passage.until; i++) (passage.at[i], (from.$1, pieces[i].ayah)),
      ]);
    });
    unawaited((_handler! as MuathAudioHandler).startHifz(session));
    if (silent.isEmpty) return null;
    if (plan.flows) return 'تلاوة ${silent.join('، ')} غير متوفرة حاليًا، وسنتجاوزها.';
    return silent.length == 1
        ? 'الآية ${silent.single} ليس لها صوت مستقل، وسنتجاوزها.'
        : 'الآيات ${silent.join('، ')} ليس لها صوت مستقل، وسنتجاوزها.';
  }

  void _followClip() {
    _clipRepeat = (_handler! as MuathAudioHandler).clipRepeat.value;
    notifyListeners();
  }

  /// Counts from the hearing now playing. See [ClipRepeat] for [times].
  Future<void> setClipRepeat(int times) async {
    await initialize();
    _clipRepeat = (times: times, time: 1);
    notifyListeners();
    final handler = _handler;
    if (handler is MuathAudioHandler) handler.clipRepeat.value = _clipRepeat;
  }

  void _followHifz() {
    final state = (_handler! as MuathAudioHandler).hifz.value;
    if (state == null) {
      _hifzPlan = null;
      if (_currentSurah == null) _isPlaying = false;
    }
    hifz.value = state;
    notifyListeners();
  }

  Future<void> toggleHifz() async =>
      _isPlaying ? await _handler?.pause() : await _handler?.play();

  Future<void> stepHifz(int by) async =>
      (_handler as MuathAudioHandler?)?.stepHifz(by);

  void holdHifz(bool held) => (_handler as MuathAudioHandler?)?.holdHifz(held);

  Future<void> stopHifz() async => _handler?.stop();

  Future<void> togglePlayPause() async {
    if (_handler == null || _currentSurah == null) return;
    _isPlaying ? await _handler!.pause() : await _handler!.play();
  }

  /// Close the active session without discarding the saved listening position.
  Future<void> closePlayback() async {
    if (_currentSurah == null || _closingPlayback) return;
    _closingPlayback = true;
    try {
      await _handler?.pause();
      _saveTimer?.cancel();
      await _savePlayback();
      await _handler?.stop();
      _currentSurah = null;
      _hasPlaybackInSession = false;
      _isPlaying = false;
      notifyListeners();
    } finally {
      _closingPlayback = false;
    }
  }

  Future<void> seek(Duration value) async {
    await (_handler?.seek(value) ?? Future.value());
    _position = value;
    _scheduleSave();
    notifyListeners();
  }

  Future<void> changeSpeed(double value) async {
    // Chosen before anything was played, it is kept for what will be.
    await initialize();
    await _handler?.setSpeed(value);
    _speed = value;
    notifyListeners();
  }

  Future<void> cycleRepeatMode() async {
    final next = switch (_repeatMode) {
      AudioServiceRepeatMode.none => AudioServiceRepeatMode.one,
      AudioServiceRepeatMode.one => AudioServiceRepeatMode.none,
      _ => AudioServiceRepeatMode.none,
    };
    await _handler?.setRepeatMode(next);
  }

  Future<void> skipBy(Duration amount) async {
    final target = _position + amount;
    final safeTarget = target < Duration.zero
        ? Duration.zero
        : (_duration > Duration.zero && target > _duration
            ? _duration
            : target);
    await seek(safeTarget);
  }

  Future<void> next() async {
    await savePosition();
    await (_handler?.skipToNext() ?? Future.value());
  }

  Future<void> previous() async {
    await savePosition();
    await (_handler?.skipToPrevious() ?? Future.value());
  }

  Future<void> setAutoPlayNext(bool value) async {
    if (_autoPlayNext == value) return;
    _autoPlayNext = value;
    notifyListeners();
    final current = _currentSurah;
    if (current != null) {
      await prepareSurah(
        current,
        autoplay: _isPlaying,
        initialPosition: _position,
        keepCurrentPlaylist: true,
      );
    }
  }

  Future<void> toggleShuffle() => setShuffle(!_shuffleEnabled);

  /// One choice for the phone and the car. It changes what plays next without
  /// reloading, so the current recitation is not interrupted.
  Future<void> setShuffle(bool enabled) async {
    _shuffleEnabled = enabled;
    notifyListeners();
    await _handler?.setShuffleMode(
      enabled ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
    );
  }

  void setSleepTimer(Duration duration, {bool fadeOut = true}) {
    _sleepTimer?.cancel();
    _sleepAtEnd = false;
    _sleepEndFadeStarted = false;
    unawaited((_handler as MuathAudioHandler?)?.setStopAtEnd(false) ??
        Future.value());
    _sleepTimer = Timer(duration, () async {
      if (fadeOut) {
        await _fadeAndPause();
      } else {
        await _handler?.pause();
      }
      _sleepTimer = null;
      notifyListeners();
    });
    notifyListeners();
  }

  Future<void> _fadeAndPause() async {
    _fadeTimer?.cancel();
    var step = 10;
    final completer = Completer<void>();
    _fadeTimer =
        Timer.periodic(const Duration(milliseconds: 250), (timer) async {
      final volume = step / 10;
      await (_handler as MuathAudioHandler?)?.setVolume(volume);
      step--;
      if (step < 0) {
        timer.cancel();
        await _handler?.pause();
        await (_handler as MuathAudioHandler?)?.setVolume(1);
        if (!completer.isCompleted) completer.complete();
      }
    });
    await completer.future;
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _fadeTimer?.cancel();
    _sleepTimer = null;
    _sleepAtEnd = false;
    _sleepEndFadeStarted = false;
    unawaited((_handler as MuathAudioHandler?)?.setStopAtEnd(false) ??
        Future.value());
    // A cancelled fade must not leave the next playback quiet.
    unawaited((_handler as MuathAudioHandler?)?.setVolume(1) ?? Future.value());
    notifyListeners();
  }

  void setSleepAtEnd() {
    _sleepTimer?.cancel();
    _sleepAtEnd = true;
    _sleepEndFadeStarted = false;
    unawaited(
        (_handler as MuathAudioHandler?)?.setStopAtEnd(true) ?? Future.value());
    notifyListeners();
  }

  void _beginEndSleepFadeIfNeeded() {
    if (!_sleepAtEnd ||
        _sleepEndFadeStarted ||
        !_isPlaying ||
        _duration <= Duration.zero) {
      return;
    }
    final remaining = _duration - _position;
    if (remaining <= Duration.zero || remaining > const Duration(seconds: 2)) {
      return;
    }
    _sleepEndFadeStarted = true;
    unawaited(_fadeAndPause());
  }

  /// Position updates arrive several times a second. The running timer is left
  /// alone, so playback is saved periodically instead of never or constantly.
  void _scheduleSave() {
    if (_saveTimer?.isActive == true || _position == _savedPosition) return;
    _saveTimer = Timer(
      _isPlaying ? _savePeriod : const Duration(seconds: 1),
      _savePlayback,
    );
  }

  /// Saves now, for example on pause or when the app leaves the screen.
  Future<void> savePosition() async {
    _saveTimer?.cancel();
    if (_position != _savedPosition || _currentSurah?.audioPath != _lastSurah?.audioPath) {
      await _savePlayback();
    }
  }

  Future<void> _savePlayback() async {
    final surah = _currentSurah;
    if (surah == null || !_sourceReady) return;
    // The adhan and adhkar must not replace the recitation to resume.
    if (_prayerAudioIds.contains(surah.id)) return;
    _lastSurah = surah;
    _lastPosition = _position;
    _savedPosition = _position;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _lastPlaybackKey,
      jsonEncode({
        'surah': surah.toJson(),
        'position_ms': _position.inMilliseconds,
      }),
    );
    _recordRecent(surah, _position);
    await preferences.setString(
      _recentPlaybackKey,
      jsonEncode(_recentHistory.map((entry) => entry.toJson()).toList()),
    );
    notifyListeners();
  }

  void _recordRecent(SurahModel surah, Duration position) {
    final entry = ListeningHistoryEntry(
      surah: surah,
      position: position,
      listenedAt: DateTime.now(),
    );
    _recentHistory = <ListeningHistoryEntry>[
      entry,
      ..._recentHistory
          .where((item) => item.surah.audioPath != surah.audioPath),
    ].take(_recentLimit).toList();
  }

  Future<void> _restoreRecentPlayback() async {
    final preferences = await SharedPreferences.getInstance();
    final value = preferences.getString(_recentPlaybackKey);
    if (value == null) return;
    try {
      final items = jsonDecode(value) as List<dynamic>;
      _recentHistory = items
          .whereType<Map<String, dynamic>>()
          .map((item) {
            if (item.containsKey('surah')) {
              return ListeningHistoryEntry.fromJson(item);
            }
            // Migrate the previous local-only list format without losing it.
            return ListeningHistoryEntry(
              surah: SurahModel.fromJson(item),
              position: Duration.zero,
              listenedAt: DateTime.fromMillisecondsSinceEpoch(0),
            );
          })
          .where((entry) => !kRetiredAudioIds.contains(entry.surah.id))
          .take(_recentLimit)
          .toList();
    } catch (_) {
      await preferences.remove(_recentPlaybackKey);
    }
  }

  void _readLastPlayback(SharedPreferences preferences) {
    final value = preferences.getString(_lastPlaybackKey);
    if (value == null) return;
    try {
      final json = jsonDecode(value) as Map<String, dynamic>;
      final surah = SurahModel.fromJson(json['surah'] as Map<String, dynamic>);
      if (kRetiredAudioIds.contains(surah.id)) {
        unawaited(preferences.remove(_lastPlaybackKey));
        return;
      }
      _lastSurah = surah;
      _lastPosition =
          Duration(milliseconds: (json['position_ms'] as num?)?.toInt() ?? 0);
    } catch (_) {
      unawaited(preferences.remove(_lastPlaybackKey));
    }
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _fadeTimer?.cancel();
    _saveTimer?.cancel();
    _playbackSubscription?.cancel();
    _mediaItemSubscription?.cancel();
    final handler = _handler;
    if (handler is MuathAudioHandler) {
      handler.hifz.removeListener(_followHifz);
      handler.clipRepeat.removeListener(_followClip);
    }
    super.dispose();
  }
}

@visibleForTesting
SurahModel? pickRandomSurah(
  List<SurahModel> playlist,
  SurahModel? current, {
  Random? random,
}) {
  if (playlist.isEmpty) return null;
  final candidates =
      playlist.where((surah) => surah.audioPath != current?.audioPath).toList();
  final choices = candidates.isEmpty ? playlist : candidates;
  return choices[(random ?? Random()).nextInt(choices.length)];
}

@immutable
class ListeningHistoryEntry {
  const ListeningHistoryEntry({
    required this.surah,
    required this.position,
    required this.listenedAt,
  });

  final SurahModel surah;
  final Duration position;
  final DateTime listenedAt;

  Map<String, dynamic> toJson() => {
        'surah': surah.toJson(),
        'position_ms': position.inMilliseconds,
        'listened_at_ms': listenedAt.millisecondsSinceEpoch,
      };

  factory ListeningHistoryEntry.fromJson(Map<String, dynamic> json) =>
      ListeningHistoryEntry(
        surah: SurahModel.fromJson(json['surah'] as Map<String, dynamic>),
        position:
            Duration(milliseconds: (json['position_ms'] as num?)?.toInt() ?? 0),
        listenedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['listened_at_ms'] as num?)?.toInt() ?? 0,
        ),
      );
}
