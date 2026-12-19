import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

import '../../core/utils/western_digits.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/arabic_date.dart';
import '../../data/models/surah_model.dart';
import '../../providers/player_provider.dart';
import '../../providers/recitations_provider.dart';
import '../../widgets/app_design_widgets.dart';
import 'ayah_audio.dart';
import 'tasmee_engine.dart';
import 'tasmee_page_view.dart';
import 'tasmee_pages.dart';
import 'tasmee_quiz_screen.dart';
import 'tasmee_quran.dart';
import 'tasmee_review.dart';
import 'tasmee_widgets.dart';
import '../../core/utils/mistake_alert.dart';
import '../mushaf/data/mushaf_full_catalog.dart';

class TasmeeScreen extends StatefulWidget {
  const TasmeeScreen({
    super.key,
    this.createAyahAudio = RecitedAyahAudio.new,
    this.passage,
  });

  /// Ayahs chosen in the Mushaf. They open at once, and going back returns
  /// to their page instead of the list of surahs.
  final ({int surah, int first, int last})? passage;

  final AyahAudio Function() createAyahAudio;

  @override
  State<TasmeeScreen> createState() => _TasmeeScreenState();
}

class _TasmeeScreenState extends State<TasmeeScreen>
    with WidgetsBindingObserver {
  late final PlayerProvider _player;
  late final Future<TasmeeQuran> _quran = _loadQuran();
  // Until the ayahs chosen in the Mushaf are shown.
  late bool _opening = widget.passage != null;
  TilawaSession? _session;
  Microphone? _microphone;
  StreamSubscription<TilawaEvent>? _events;
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _routeChanges;
  Future<void>? _starting, _stopping;
  // Completed to stop waiting for an engine that is still downloading.
  Completer<void>? _cancelled;
  // Ends the session once the reader has been silent after the last word.
  Timer? _ending;
  // Set when nothing has been followed for a while: a pause, or a lost microphone.
  Timer? _quiet;
  // Set when the reader stops at a word: the next one is then shown.
  Timer? _pause;
  bool _prompt = true;
  // A certain mistake holds the page until its word is said right.
  bool _stopAtMistakes = false;
  bool _unheard = false;
  bool _discard = false;
  int _lag = 0;
  SurahModel? _surah;
  TasmeeProgress? _progress;
  String? _error;
  int _first = 1, _last = 1, _generation = 0;
  // The Mushaf pages of the passage; each session opens them anew.
  PageController _pages = PageController();
  // The same pages in the result, opened at the first place to review.
  PageController _resultPages = PageController();
  // The result as a list, in the place of the Mushaf pages.
  bool _details = false;
  // Words mistaken in earlier sessions, as they were when this one started.
  Set<({int ayah, int token})> _past = const {};
  int _firstPage = 1, _lastPage = 1;
  // Keeps the page on the screen while the microphone is opened again.
  bool _reconnecting = false;
  bool _tajweed = false;
  int _seconds = 0;
  int? _shownPage;
  ({int ayah, int token})? _hint;
  bool _assist = false, _vibrate = true, _bell = true, _ownsAudio = false;
  DateTime? _lastBell;
  bool _lastBellSure = false;
  bool _finished = false,
      _left = false,
      _listening = false,
      _openingAudio = false;
  DateTime? _startedAt;
  // When the present session of the engine began to hear.
  DateTime? _followedSince;
  List<String> _history = const [];

  /// The record of the session just finished and the ayahs to review before
  /// it, so that a mistake taken out of the result is taken out of both.
  ({String entry, DateTime started, List<WeakAyah> weak})? _saved;
  Future<void> _resaving = Future.value();
  List<WeakAyah> _weak = const [];
  // Further ranges of mistakes to practise after the current one.
  List<(int, int)> _queue = const [];
  // True once the model has been downloaded on this device.
  bool _modelReady = false;
  // Ayahs the reader was shown, so they do not count as recited from memory.
  bool _assisted = false;
  final _hinted = <int>{};
  // Ayahs listened to during the session: neither do they.
  final _replayed = <int>{};

  /// The ayah the reader listens to within the session, until the microphone
  /// is open again, and the one to say again after that.
  int? _hearing, _sayAgain;
  // Completed when the reader has heard enough.
  Completer<void>? _hushed;
  // The microphone closing before the ayah plays.
  Future<void>? _pausing;

  AyahTimes? _ayahTimes;
  AyahAudio? _ayahAudio;
  // The mistake whose ayah is open in the result, as its row names it.
  Object? _openMistake;
  bool _playingAyah = false, _loadingAyah = false, _repeatAyah = false;
  int _ayahRequest = 0;

  bool get _busy => _starting != null || _stopping != null || _openingAudio;

  static Future<TasmeeQuran> _loadQuran() async {
    final source = await rootBundle.load('assets/data/quran-uthmani.txt');
    final index = await rootBundle.loadString(
      'assets/data/tasmee-word-index.json',
    );
    return TasmeeQuran(
      source.buffer.asUint8List(source.offsetInBytes, source.lengthInBytes),
      index,
    );
  }

  @override
  void initState() {
    super.initState();
    _player = context.read<PlayerProvider>();
    WidgetsBinding.instance.addObserver(this);
    AyahTimes.load().then((times) {
      if (mounted) setState(() => _ayahTimes = times);
    }, onError: (Object _) {}); // The result then shows no listen buttons.
    TasmeeEngine.retain();
    TasmeeEngine.download.addListener(_onDownload);
    TasmeeEngine.isDownloaded().then((ready) {
      if (!mounted) return;
      setState(() => _modelReady = ready || _modelReady);
      if (_surah != null) _warmUp();
    });
    if (widget.passage case final passage?) {
      _quran.then((quran) {
        if (!mounted) return;
        final surah = context.read<RecitationsProvider>().surahs
            .where((item) => item.number == passage.surah)
            .firstOrNull;
        setState(() => _opening = false);
        if (surah == null) return;
        _select(quran, surah);
        _range(passage.first, passage.last);
      }, onError: (Object _) {}); // The screen says why.
    }
    SharedPreferences.getInstance().then((p) {
      if (mounted)
        setState(() {
          _tajweed = p.getBool('tasmee_tajweed') ?? false;
          _vibrate = p.getBool('tasmee_haptic') ?? true;
          _bell = p.getBool('tasmee_bell') ?? true;
          _prompt = p.getBool('tasmee_prompt') ?? true;
          _stopAtMistakes = p.getBool('tasmee_stop_at_mistakes') ?? false;
          _readHistory(p);
        });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // An iOS permission prompt temporarily makes the app inactive.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_stopAyah());
      unawaited(_finish());
    }
  }

  static const _screen = MethodChannel(
    'com.faresaltaifi.muath_alsuraihi/screen',
  );

  /// The reader does not touch the phone while reciting. Without this the
  /// screen locks, and a locked screen ends the session.
  static Future<void> _keepAwake(bool awake) async {
    try {
      await _screen.invokeMethod<void>('keepAwake', awake);
    } on MissingPluginException {
      // The channel exists on phones only.
    } on PlatformException {
      // The session still works; the screen follows the system setting.
    }
  }

  void _onDownload() => _update(() {});

  void _readHistory(SharedPreferences prefs) {
    _history = prefs.getStringList('tasmee_sessions_v1') ?? const [];
    final saved = prefs.getStringList(weakKey);
    _weak = saved == null ? weakAyahs(_history) : decodeWeak(saved);
    // Once apart from the sessions, they outlive them.
    if (saved == null && _weak.isNotEmpty) {
      unawaited(prefs.setStringList(weakKey, encodeWeak(_weak)));
    }
  }

  void _update(VoidCallback change) {
    change();
    if (mounted && !_left) setState(() {});
  }

  void _pickSurah() {
    unawaited(_stopAyah());
    setState(() => _surah = null);
  }

  Future<void> _playAyah(
    Object mistake,
    AyahClip clip,
    SurahModel surah,
  ) async {
    if (_busy || _listening) return;
    final request = ++_ayahRequest;
    bool current() => request == _ayahRequest && !_left;
    _update(() {
      _openMistake = mistake;
      _playingAyah = true;
      _loadingAyah = true;
      _error = null;
    });
    try {
      // Pauses the recitation, which in turn stops the ayah when it resumes.
      await _player.beginTasmeeAudio(_stopAyah);
      if (!current()) {
        // Stopped meanwhile: nothing is left for the recitation to stop.
        if (!_playingAyah && !_ownsAudio) _player.endTasmeeAudio();
        return;
      }
      final audio = _ayahAudio ??= widget.createAyahAudio();
      await audio.play(
        clip,
        surah: surah,
        repeat: _repeatAyah,
        onReady: () {
          if (current()) _update(() => _loadingAyah = false);
        },
      );
    } catch (_) {
      if (current()) {
        _update(
          () => _error = clip.asset == null && _loadingAyah
              ? 'تعذر تحميل الآية. تأكد من اتصالك بالإنترنت، أو نزّل السورة من التلاوات.'
              : 'تعذر تشغيل الآية.',
        );
      }
    } finally {
      if (current()) await _stopAyah();
    }
  }

  Future<void> _stopAyah() async {
    if (!_playingAyah) return;
    _ayahRequest++;
    _update(() => _playingAyah = false);
    _player.endTasmeeAudio();
    try {
      await _ayahAudio?.stop();
    } catch (_) {
      /* The screen may be closing at the same time. */
    }
  }

  void _select(TasmeeQuran quran, SurahModel selected, [int? ayah]) {
    final count = quran.verseCount(selected.number);
    unawaited(_stopAyah());
    setState(() {
      _surah = selected;
      // A weak ayah is practised with the one before it, to fix the joining.
      _first = ayah == null ? 1 : (ayah - 1).clamp(1, count);
      _last = ayah ?? count;
      _queue = const [];
      _progress = null;
      _finished = false;
      _error = null;
    });
    _warmUp();
  }

  /// Loads the engine while the reader chooses, so that the start is quick.
  /// The first download still waits for an explicit start.
  void _warmUp() {
    if (_modelReady) {
      unawaited(TasmeeEngine.load().then((_) {}, onError: (Object _) {}));
    }
  }

  void _start(TasmeeQuran quran) {
    if (_busy || _listening || _surah == null) return;
    final generation = ++_generation;
    final cancelled = _cancelled = Completer<void>();
    final passage = Passage(
      surah: _surah!.number,
      fromAyah: _first,
      toAyah: _last,
    );
    _update(() {
      _hint = null;
      _hinted.clear();
      _replayed.clear();
      _sayAgain = null;
      _past = pastMistakes(_history, _weak, passage.surah);
      _saved = null;
      _details = false;
      _openMistake = null;
      _repeatAyah = false;
      _assisted = _assist;
      _shownPage = null;
      _firstPage = tasmeePageOf(passage.surah, passage.fromAyah);
      _lastPage = tasmeePageOf(passage.surah, passage.toAyah);
      _progress = TasmeeProgress(
        quran,
        passage,
        tajweed: _tajweed,
        stopAtMistakes: _stopAtMistakes,
      );
      _error = null;
      _finished = false;
      _lag = 0;
      _starting = _startSession(passage, generation, cancelled.future);
    });
  }

  Future<void> _startSession(
    Passage passage,
    int generation,
    Future<void> cancelled, {
    bool resumed = false,
  }) async {
    bool active() => generation == _generation && !_left;
    try {
      await _stopAyah();
      // Cancelling must not wait for a slow download, which goes on for the
      // next attempt to join.
      final engine = await Future.any<Tilawa?>([
        TasmeeEngine.load(),
        cancelled.then((_) => null),
      ]);
      if (engine == null || !active()) return;
      _modelReady = true;
      final page = resumed ? null : _prepare(_firstPage);
      final audio = await AudioSession.instance;
      if (!active()) return;
      _ownsAudio = true;
      await _player.beginTasmeeAudio(_finish);
      if (!active()) return;
      _interruptions = audio.interruptionEventStream.listen((event) {
        if (event.begin) unawaited(_finish());
      });
      _routeChanges = audio.becomingNoisyEventStream.listen(
        (_) => unawaited(_finish()),
      );
      _session = await engine.startMemorization(
        passage,
        policy: SessionPolicy(
          pronunciation: _tajweed
              ? const Pronunciation.only(['short_vowel', 'madd_natural'])
              : null,
          confirm: Confirm.nextWord,
          minConfidence: minMistakeConfidence,
          countSelfCorrections: false,
        ),
      );
      if (!active()) return;
      _events = _session!.events.listen(
        // Also while stopping: queued audio can still yield the last words.
        _apply,
        onError: (Object error) {
          if (active()) {
            _update(() => _error = 'توقّف التسميع. يمكنك البدء من جديد.');
            unawaited(_finish());
          }
        },
        // An engine that ends by itself must not leave the screen listening.
        onDone: () {
          if (active()) unawaited(_finish());
        },
      );
      _microphone = await _session!.listen();
      if (_vibrate) await _allowVibration(true);
      // The page is ready before it shows, so that nothing blinks.
      await page;
      if (!active()) return;
      _followedSince = DateTime.now();
      if (resumed) {
        _update(() {
          _sayAgain = _hearing;
          _hearing = null;
        });
      } else {
        final old = _pages;
        _update(() {
          _pages = PageController(
            initialPage: (_shownPage ?? _firstPage) - _firstPage,
          );
          _startedAt = _followedSince;
          _listening = true;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
      _watchSilence();
      unawaited(_keepAwake(true));
    } catch (error) {
      if (active()) {
        _update(
          () => _error =
              error is TilawaException && error.name == 'MicrophoneError'
              ? 'تعذر استخدام الميكروفون. تحقّق من إذن الميكروفون في الإعدادات.'
              : !TasmeeEngine.isLoaded
              ? 'تعذر تجهيز نموذج التسميع. تحقّق من الاتصال ثم أعد المحاولة.'
              : 'تعذر بدء التسميع. حاول مرة أخرى.',
        );
        // What was recited before listening is kept in the result.
        if (resumed) unawaited(_finish());
      }
    } finally {
      try {
        if (!_listening) await _releaseAudio();
      } catch (_) {
        _update(() => _error ??= 'تعذر إنهاء استخدام الميكروفون.');
      } finally {
        _update(() => _starting = null);
      }
    }
  }

  void _watchSilence() {
    _quiet?.cancel();
    if (_unheard) _update(() => _unheard = false);
    if (!_listening || _stopping != null || _hearing != null) return;
    _quiet = Timer(
      const Duration(seconds: 12),
      () => _update(() => _unheard = true),
    );
  }

  /// A reader who stops after having begun is shown the next word, as a
  /// listener would prompt them. Each new word recited starts the wait again.
  void _watchPause() {
    _pause?.cancel();
    if (!_prompt || !_listening || _stopping != null || _hearing != null) {
      return;
    }
    _pause = Timer(const Duration(seconds: 6), () {
      final progress = _progress;
      if (progress == null ||
          _left ||
          _assist ||
          !_listening ||
          _stopping != null ||
          progress.followed == 0 ||
          progress.held == null && progress.reachedEnd ||
          _hint == _nextWord(progress.quran, progress)) {
        return;
      }
      _showNextWord(progress.quran, progress);
    });
  }

  /// The ayah the reader needs to hear: the one of a mistake just made, else
  /// the one to recite next. On another page than the reader's, its first.
  int _ayahToHear(TasmeeQuran quran, TasmeeProgress progress) {
    if (progress.held case final held?) return held.ayah;
    final surah = _surah!.number;
    final here = _shownPage ?? _firstPage;
    final shown = _pages.hasClients
        ? (_pages.page?.round() ?? here - _firstPage) + _firstPage
        : here;
    if (shown != here) {
      for (var ayah = _first; ayah <= _last; ayah++) {
        if (tasmeePageOf(surah, ayah) == shown) return ayah;
      }
    }
    final reached = progress.currentAyah;
    if (progress.lastAlert?.ayah case final ayah?
        when reached == null || ayah >= reached - 1) {
      return ayah;
    }
    return _nextWord(quran, progress)?.ayah ?? reached ?? _first;
  }

  /// Plays one ayah in the midst of the session, then opens the microphone
  /// again from it. Nothing recited before is lost.
  Future<void> _hear(TasmeeQuran quran, TasmeeProgress progress) async {
    if (_busy || !_listening || _hearing != null) return;
    final surah = _surah!;
    final ayah = _ayahToHear(quran, progress);
    // An ayah that was not told apart is heard with the one before it.
    final clip = _ayahTimes?.clipFor(surah, ayah) ??
        _ayahTimes?.flow(surah).where((p) => p.ayah <= ayah).lastOrNull?.clip;
    if (clip == null) return _tell('لا يتوفر تسجيل لهذه الآية.');
    final generation = ++_generation;
    bool active() => generation == _generation && !_left;
    _ending?.cancel();
    _quiet?.cancel();
    _pause?.cancel();
    final hushed = _hushed = Completer<void>();
    _update(() {
      _hearing = ayah;
      _loadingAyah = true;
      _unheard = false;
      _hint = null;
      _replayed.add(ayah);
    });
    try {
      await (_pausing = _releaseAudio());
    } catch (_) {
      // The microphone is opened anew below, which tells if it cannot be.
    } finally {
      _pausing = null;
    }
    if (!active()) return;
    _shownPage = tasmeePageOf(surah.number, ayah);
    unawaited(_openPage(_shownPage!));
    unawaited(_keepAwake(true));
    final audio = _ayahAudio ??= widget.createAyahAudio();
    try {
      _ownsAudio = true;
      await _player.beginTasmeeAudio(_finish);
      final session = await AudioSession.instance;
      if (!active()) return;
      // A call or lost headphones end the session, as they do while reciting.
      _interruptions = session.interruptionEventStream.listen((event) {
        if (event.begin) unawaited(_finish());
      });
      _routeChanges = session.becomingNoisyEventStream.listen(
        (_) => unawaited(_finish()),
      );
      // A slow download does not keep a reader who would rather go on.
      await Future.any([
        hushed.future,
        audio.play(
          clip,
          surah: surah,
          repeat: false,
          onReady: () {
            if (active()) _update(() => _loadingAyah = false);
          },
        ),
      ]);
    } catch (_) {
      if (active()) {
        _tell(
          clip.asset == null && _loadingAyah
              ? 'تعذر تحميل الآية. تأكد من اتصالك بالإنترنت، أو نزّل السورة من التلاوات.'
              : 'تعذر تشغيل الآية.',
        );
      }
    }
    if (!active()) return;
    try {
      await audio.stop();
    } catch (_) {
      /* Already silent. */
    }
    await _interruptions?.cancel();
    await _routeChanges?.cancel();
    if (!active()) return;
    progress.continueFrom(ayah);
    final cancelled = _cancelled = Completer<void>();
    await (_starting = _startSession(
      Passage(surah: surah.number, fromAyah: ayah, toAyah: _last),
      generation,
      cancelled.future,
      resumed: true,
    ));
  }

  void _hush() {
    if (_hushed case final waiting? when !waiting.isCompleted) {
      waiting.complete();
    }
  }

  void _tell(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Opens the microphone and a session anew from the ayah reached. What was
  /// recited until then is saved as a session of its own.
  Future<void> _reconnect(TasmeeQuran quran) async {
    final from = _progress?.currentAyah ?? _first;
    // Audio still waiting in the engine is dropped, not worked through.
    _discard = true;
    _reconnecting = true;
    await _finish();
    _discard = false;
    if (!mounted || _left) return;
    _range(from, _last, then: _queue);
    _start(quran);
    await _starting;
    _update(() => _reconnecting = false);
  }

  /// The microphone hears the bell too, so alerts close together ring once.
  /// A certain mistake never stays silent because a doubt has just rung.
  void _ringBell({required bool sure}) {
    final now = DateTime.now();
    final last = _lastBell;
    final gap = Duration(seconds: sure ? 1 : 2);
    if (last != null &&
        (_lastBellSure || !sure) &&
        now.difference(last) < gap) {
      return;
    }
    _lastBell = now;
    _lastBellSure = sure;
    unawaited(ringMistakeBell());
  }

  void _apply(TilawaEvent event) {
    final progress = _progress;
    if (progress == null) return;
    if (event case PositionEvent(:final timeMs) when _followedSince != null) {
      final heard = DateTime.now().difference(_followedSince!).inMilliseconds;
      _lag = math.max(_lag, (heard - timeMs) ~/ 1000);
    }
    if (event is PositionEvent && event.state == 'locked' && _sayAgain != null) {
      _update(() => _sayAgain = null);
    }
    _watchSilence();
    final before = progress.revision;
    final place = (progress.currentAyah, progress.currentToken);
    final confirmed = progress.apply(event);
    // A doubtful word alerts like a confirmed one; only its colour differs.
    // So does a word left out, as soon as it is read past.
    final doubted = progress.takeNewDoubt();
    final alert = progress.takeNewOmission() || doubted || confirmed;
    if (alert && !_left && _stopping == null && _hearing == null) {
      if (_bell) _ringBell(sure: confirmed);
      if (_vibrate) unawaited(vibrateForMistake());
    }
    _watchEnd(progress);
    // The word being recited is coloured, so going back to one counts too.
    final changed =
        before != progress.revision ||
        place != (progress.currentAyah, progress.currentToken);
    if (changed) _watchPause();
    if (changed && mounted && !_left) {
      setState(() {});
      if (_hearing != null) return;
      // Follow the reader to a new page, but leave manual browsing alone.
      if (progress.held?.ayah ?? progress.currentAyah case final ayah?) {
        final page = tasmeePageOf(progress.passage.surah, ayah);
        if (page != _shownPage) {
          _shownPage = page;
          unawaited(_openPage(page));
        }
      }
    }
  }

  void _watchEnd(TasmeeProgress progress) {
    _ending?.cancel();
    if (_listening &&
        _stopping == null &&
        _hearing == null &&
        progress.held == null &&
        progress.reachedEnd) {
      // Time to go back and correct a word. Any further recitation restarts it.
      _ending = Timer(
        Duration(seconds: progress.isComplete ? 4 : 8),
        () => unawaited(_finish()),
      );
    }
  }

  void _skipMistake(TasmeeProgress progress) {
    setState(progress.release);
    _watchEnd(progress);
    _watchPause();
  }

  /// Loads a page and the one after it, which the reader comes to next.
  Future<void> _prepare(int page) async {
    await TasmeePages.instance.load(page);
    if (page < _lastPage) unawaited(TasmeePages.instance.load(page + 1));
  }

  Future<void> _openPage(int page) async {
    await _prepare(page);
    if (!mounted || !_pages.hasClients) return;
    final target = page - _firstPage;
    final shown = _pages.page?.round();
    if (shown == null || shown == target) return;
    if ((shown - target).abs() > 1 || MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(target);
    } else {
      await _pages.animateToPage(
        target,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  Future<void> _finish() {
    if (_stopping case final pending?) return pending;
    if (_starting == null && !_listening && !_ownsAudio) return Future.value();
    _generation++;
    _ending?.cancel();
    _quiet?.cancel();
    _pause?.cancel();
    _unheard = false;
    if (_hearing != null) {
      _hush();
      unawaited(_ayahAudio?.stop().catchError((Object _) {}));
    }
    if (_cancelled case final waiting? when !waiting.isCompleted) {
      waiting.complete();
    }
    final stopped = _stopSession(_starting);
    _update(() => _stopping = stopped);
    return stopped;
  }

  Future<void> _stopSession(Future<void>? starting) async {
    try {
      await starting;
      try {
        await _pausing;
        await _releaseAudio();
      } catch (_) {
        _update(() => _error ??= 'تعذر إنهاء استخدام الميكروفون.');
      }
      final progress = _progress;
      final started = _startedAt;
      if (progress != null && started != null) {
        _seconds = DateTime.now().difference(started).inSeconds;
        _finished = true;
        try {
          await _save(progress, started);
        } finally {
          await _openResult(progress);
        }
      }
    } catch (_) {
      _update(() => _error = 'تعذر حفظ نتيجة الجلسة.');
    } finally {
      _update(() {
        _startedAt = null;
        _followedSince = null;
        _hearing = null;
        _sayAgain = null;
        _loadingAyah = false;
        _listening = false;
        _stopping = null;
      });
    }
  }

  /// Readies the page the result opens at, so that nothing blinks.
  Future<void> _openResult(TasmeeProgress progress) async {
    final ayahs = [
      ...progress.mistakenAyahs,
      for (final m in progress.errors.values) m.ayah,
      for (final m in progress.doubts) m.ayah,
    ];
    final page = ayahs.isEmpty
        ? _shownPage ?? _firstPage
        : tasmeePageOf(progress.passage.surah, ayahs.reduce(math.min));
    await _prepare(page);
    if (_left) return;
    _resultPages.dispose();
    _resultPages = PageController(initialPage: page - _firstPage);
  }

  /// iOS silences every vibration while the microphone records, unless asked.
  Future<void> _allowVibration(bool allow) async {
    if (!Platform.isIOS) return;
    try {
      await AVAudioSession().setAllowHapticsAndSystemSoundsDuringRecording(
        allow,
      );
    } catch (_) {
      // The mistake is still shown in red.
    }
  }

  Future<void> _releaseAudio() async {
    unawaited(_keepAwake(false));
    await _interruptions?.cancel();
    _interruptions = null;
    await _routeChanges?.cancel();
    _routeChanges = null;
    final mic = _microphone;
    final session = _session;
    _microphone = null;
    _session = null;
    try {
      // Without a stop, disposing the session closes the microphone at once.
      if (mic != null && !_discard) {
        for (final event in await mic.stop()) {
          _apply(event);
        }
      }
    } catch (_) {
      _update(() => _error ??= 'انقطع الميكروفون أثناء الجلسة.');
    } finally {
      try {
        await session?.dispose();
      } finally {
        unawaited(_events?.cancel());
        _events = null;
        if (_ownsAudio) {
          _ownsAudio = false;
          await _allowVibration(false);
          try {
            await (await AudioSession.instance).configure(
              AudioSessionConfiguration.music(),
            );
          } finally {
            _player.endTasmeeAudio();
          }
        }
      }
    }
  }

  Future<void> _save(TasmeeProgress progress, DateTime started) async {
    final before = _saved;
    // Nothing was recited, so there is nothing to keep.
    if (before == null && progress.score == null && progress.errors.isEmpty) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    const key = 'tasmee_sessions_v1';
    final history = prefs.getStringList(key) ?? [];
    final clean = [
      if (!_assisted)
        for (final ayah in progress.cleanAyahs)
          if (!_hinted.contains(ayah) && !_replayed.contains(ayah)) ayah,
    ];
    final mistakes = progress.errors.values
        .where((m) => !pronunciationLabels.containsKey(m.kind))
        .toSet();
    final passage = progress.passage;
    final entry = jsonEncode({
      'date': started.toIso8601String(),
      'seconds': _seconds,
      'lag': _lag,
      'surah': passage.surah,
      'first': passage.fromAyah,
      'last': passage.toAyah,
      'revealed': progress.followed,
      'total': progress.total,
      'clean': clean,
      'corrected': [
        for (final m in progress.corrected.values)
          {'ayah': m.ayah, 'token': m.token, 'kind': m.kind},
      ],
      'notes': [
        for (final m in progress.errors.values.where(
          (m) => pronunciationLabels.containsKey(m.kind),
        ))
          {'ayah': m.ayah, 'token': m.token, 'kind': m.kind},
      ],
      'doubts': [
        for (final m in progress.doubts)
          {'ayah': m.ayah, 'token': m.token, 'kind': m.kind},
      ],
      'errors': [
        for (final mistake in mistakes)
          {'ayah': mistake.ayah, 'token': mistake.token, 'kind': mistake.kind},
      ],
    });
    final weakBefore = before?.weak ?? _weak;
    final weak = reviewedWeak(
      weakBefore,
      passage.surah,
      mistaken: progress.mistakenAyahs.toList()..sort(),
      clean: clean,
    );
    if (!await prefs.setStringList(weakKey, encodeWeak(weak))) {
      throw StateError('Could not save the ayahs to review');
    }
    _weak = weak;
    final saved = [
      entry,
      ...history.where((old) => old != before?.entry).take(99),
    ];
    if (!await prefs.setStringList(key, saved)) {
      throw StateError('Could not save Tasmee session');
    }
    _history = saved;
    _saved = (entry: entry, started: started, weak: weakBefore);
  }

  void _dismissMistake(TasmeeProgress progress, SavedMistake mistake) {
    void save() {
      _resaving = _resaving.then((_) async {
        final started = _saved?.started;
        if (started == null || _progress != progress) return;
        try {
          await _save(progress, started);
        } catch (_) {
          _update(() => _error = 'تعذر حفظ نتيجة الجلسة.');
        }
      });
    }

    unawaited(_stopAyah());
    late final void Function() undo;
    setState(() {
      _openMistake = null;
      undo = progress.dismiss(mistake);
    });
    save();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('أُزيل من أخطائك'),
          persist: false,
          action: SnackBarAction(
            label: 'تراجع',
            onPressed: () {
              if (!mounted || _progress != progress || !_finished) return;
              setState(undo);
              save();
            },
          ),
        ),
      );
  }

  Future<void> _listen() async {
    final surah = _surah;
    if (surah == null || !surah.available) return;
    _update(() => _openingAudio = true);
    try {
      await _stopAyah();
      await _finish();
      if (!mounted || _left) return;
      await _player.prepareSurah(surah, autoplay: true);
      if (_player.error != null && mounted)
        _update(() => _error = _player.error);
    } finally {
      _update(() => _openingAudio = false);
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    _resultPages.dispose();
    TasmeeEngine.download.removeListener(_onDownload);
    WidgetsBinding.instance.removeObserver(this);
    _left = true;
    unawaited(
      _stopAyah().whenComplete(() async {
        try {
          await _ayahAudio?.dispose();
        } catch (_) {
          /* Audio already released. */
        }
      }),
    );
    unawaited(_finish().whenComplete(TasmeeEngine.release));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Back returns to the surah list first; during a session it ends and leaves.
    canPop: _surah == null || _listening || _busy ||
        widget.passage != null &&
            !(_finished && (_details || _openMistake != null)),
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (_finished && _details) {
        _toggleDetails();
      } else if (_finished && _openMistake != null) {
        _closeMistake();
      } else {
        _pickSurah();
      }
    },
    child: _scaffold(context),
  );

  Widget _scaffold(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_surah?.displayName ?? 'تسميع'),
      actions: [
        if (_listening || _reconnecting)
          ..._sessionActions()
        else
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'جلسات التسميع',
            onPressed: _busy
                ? null
                : () async {
                    await _finish();
                    final TasmeeQuran quran;
                    try {
                      quran = await _quran;
                    } catch (_) {
                      return; // The screen already says why.
                    }
                    if (!context.mounted) return;
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _TasmeeHistory(quran),
                      ),
                    );
                    final prefs = await SharedPreferences.getInstance();
                    _update(() => _readHistory(prefs));
                  },
          ),
      ],
    ),
    body: FutureBuilder<TasmeeQuran>(
      future: _quran,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return const Center(child: Text('تعذر قراءة فهرس القرآن للتسميع.'));
        final quran = snapshot.data;
        if (quran == null || _opening) return const QuietLoading();
        final enabled = !_busy && !_listening;
        final surah = _surah;
        if (surah == null) {
          final rows =
              context
                  .watch<RecitationsProvider>()
                  .surahs
                  .where((s) => quran.verseCount(s.number) > 0)
                  .toList()
                ..sort((a, b) => a.number.compareTo(b.number));
          return _SurahPicker(
            rows,
            quran,
            _history,
            _weak,
            (s, ayah) => _select(quran, s, ayah),
            () => _openQuiz(quran, rows),
          );
        }
        final progress = _progress;
        if ((_listening || _reconnecting) && progress != null)
          return _sessionView(quran, progress);
        if (_finished && progress != null) return _result(quran, progress);
        return _setup(quran, enabled);
      },
    ),
  );

  Future<void> _openQuiz(TasmeeQuran quran, List<SurahModel> surahs) async {
    final review = await Navigator.of(context).push(
      MaterialPageRoute<WeakAyah>(
        builder: (_) =>
            TasmeeQuizScreen(quran: quran, history: _history, weak: _weak),
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _update(() => _readHistory(prefs));
    if (surahs.where((s) => s.number == review?.surah).firstOrNull
        case final surah?) {
      _select(quran, surah, review!.ayah);
    }
  }

  void _closeMistake() {
    unawaited(_stopAyah());
    setState(() => _openMistake = null);
  }

  void _toggleDetails() {
    unawaited(_stopAyah());
    setState(() {
      _openMistake = null;
      _details = !_details;
    });
  }

  Widget _result(TasmeeQuran quran, TasmeeProgress progress) {
    final surah = _surah!;
    final issues = progress.errors.values.toSet();
    final memorization = issues.where((m) => !_isTajweed(m.kind)).toList();
    final tajweed = issues.where((m) => _isTajweed(m.kind)).toList();
    final corrected = progress.corrected.values.toSet();
    final doubts = progress.doubts;
    final score = progress.score;
    final complete = progress.isComplete;
    final helped = _assisted || _hinted.isNotEmpty || _replayed.isNotEmpty;
    final (title, subtitle) = score == null
        ? ('لم تُتابَع أي كلمة', 'اقرأ بصوت واضح وقرّب الجهاز منك.')
        : memorization.isNotEmpty
        ? ('أحسنت، واصل', 'راجع المواضع التالية ثم أعد تسميعها.')
        : !complete && progress.reachedEnd
        ? ('أحسنت', 'بلغت آخر المقطع، وبقيت كلمات لم يسمعها التسميع بوضوح.')
        : !complete
        ? ('أحسنت، أكمل', 'لم يُرصد خطأ فيما تلوته، وبقي جزء من المقطع.')
        : doubts.isNotEmpty
        ? ('أحسنت', 'أتممت المقطع، وبقيت مواضع غير مؤكدة راجعها بنفسك.')
        : (
            helped ? 'أحسنت' : 'ما شاء الله',
            'أتممت المقطع، ولم يُرصد خطأ في الحفظ.',
          );
    final hinted = _hinted.toList()..sort();
    final replayed = _replayed.toList()..sort();
    final notes = [
      if (score != null)
        [
          'النسبة لدقة الكلمات المتابَعة',
          if (!complete) 'لا لإكمال المقطع',
          if (progress.tajweed) 'ولا تشمل ملاحظات التجويد',
        ].join('، '),
      if (_assisted)
        'ظهرت لك الآيات أثناء الجلسة، فلا تُعد محفوظة غيبًا.'
      else if (hinted.isNotEmpty)
        'ظهرت لك الكلمة التالية في ${hinted.length == 1 ? 'الآية' : 'الآيات'} ${hinted.join('، ')}، فلا تُعد محفوظة غيبًا.',
      if (!_assisted && replayed.isNotEmpty)
        'استمعت إلى ${replayed.length == 1 ? 'الآية' : 'الآيات'} ${replayed.join('، ')} أثناء الجلسة، فلا تُعد محفوظة غيبًا.',
    ];
    final reached = progress.currentAyah;
    final resume = !progress.reachedEnd && reached != null && reached <= _last
        ? reached
        : null;
    Widget row(({int ayah, int token, String kind}) m, String state) {
      final id = (m, state);
      final clip = _ayahTimes?.clipFor(surah, m.ayah);
      final playing = _playingAyah && _openMistake == id;
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TasmeeMistakeCard(
          mark: _MistakeMark(m.kind, doubtful: state == 'غير مؤكد'),
          verse: quran.verse(surah.number, m.ayah),
          token: m.token,
          start: switch (quran.basmalaTokens(surah.number, m.ayah)) {
            0 => 0,
            final basmala =>
              quran.verse(surah.number, m.ayah).tokens[basmala].start,
          },
          details: 'الآية ${m.ayah} · ${_mistakeLabel(m.kind)} · $state',
          open: _openMistake == id,
          playing: playing,
          loading: playing && _loadingAyah,
          repeat: _repeatAyah,
          progress: playing ? _ayahAudio?.progress : null,
          onOpen: () {
            if (_openMistake == id) {
              _closeMistake();
            } else {
              unawaited(_stopAyah());
              setState(() => _openMistake = id);
            }
          },
          onPlay: clip == null || _busy
              ? null
              : () => playing ? _stopAyah() : _playAyah(id, clip, surah),
          canPlay: clip != null,
          onRepeat: () {
            setState(() => _repeatAyah = !_repeatAyah);
            if (_playingAyah) unawaited(_ayahAudio?.setRepeat(_repeatAyah));
          },
          onDismiss: state == 'صُحح' || _busy
              ? null
              : () => _dismissMistake(progress, m),
        ),
      );
    }

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
    final busy = _busy;
    // Where nothing was followed there is no page to show.
    final pageable = progress.revealed.isNotEmpty || issues.isNotEmpty;
    final paged = pageable && !_details;
    final hero = TasmeeHero(
      dense: pageable,
      onTap: pageable ? _toggleDetails : null,
      trailing: !pageable
          ? null
          : Icon(
              _details ? Icons.expand_less : Icons.expand_more,
              color: AppColors.softGold,
              semanticLabel: _details ? 'صفحة المصحف' : 'تفاصيل النتيجة',
            ),
      leading: Container(
        width: pageable ? 46 : 62,
        height: pageable ? 46 : 62,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.softGold, width: 2),
        ),
        child: score == null
            ? const Icon(Icons.mic_off, color: AppColors.softGold)
            : Text(
                '$score%',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: AppColors.softGold,
                  fontSize: pageable ? 14 : 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
      title: title,
      subtitle: !pageable
          ? subtitle
          : [
              mistakeCountLabel(memorization.length),
              if (doubts.isNotEmpty) doubtCountLabel(doubts.length),
              durationLabel(_seconds),
            ].join(' · '),
    );
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      children: [
        if (!pageable) ...[hero, const SizedBox(height: 10)],
        Row(
          children: [
            TasmeeStat(value: '$_first–$_last', label: 'الآيات'),
            const SizedBox(width: 8),
            TasmeeStat(
              value: '${progress.followed}/${progress.total}',
              label: 'كلمة متابَعة',
            ),
            const SizedBox(width: 8),
            TasmeeStat(value: durationLabel(_seconds), label: 'المدة'),
          ],
        ),
        for (final note in [if (pageable) subtitle, ...notes])
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              note,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        if (_error != null) _errorText(),
        heading('أخطاء الحفظ: ${memorization.length}'),
        for (final m in memorization) row(m, 'للمراجعة'),
        if (doubts.isNotEmpty) ...[
          heading('مواضع غير مؤكدة: ${doubts.length}'),
          const Text(
            'قد تكون أخطاء ولم يتأكد منها التسميع، فلم تُحسب عليك. راجعها بنفسك.',
          ),
          for (final m in doubts) row(m, 'غير مؤكد'),
        ],
        if (progress.tajweed) ...[
          heading('ملاحظات التجويد: ${tajweed.length}'),
          for (final m in tajweed) row(m, 'للمراجعة'),
        ],
        if (corrected.isNotEmpty) ...[
          heading('صححتها أثناء التسميع: ${corrected.length}'),
          for (final m in corrected) row(m, 'صُحح'),
        ],
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            if (resume != null)
              TextButton.icon(
                icon: const Icon(Icons.mic_none_rounded),
                onPressed: busy
                    ? null
                    : () {
                        _range(resume, _last, then: _queue);
                        _start(quran);
                      },
                label: Text('أكمل من الآية $resume'),
              ),
            TextButton.icon(
              icon: const Icon(Icons.headphones),
              onPressed: surah.available && !busy ? _listen : null,
              label: const Text('استماع للسورة'),
            ),
            TextButton.icon(
              icon: const Icon(Icons.menu_book_outlined),
              onPressed: _pickSurah,
              label: const Text('اختيار سورة'),
            ),
          ],
        ),
      ],
    );
    return Column(
      children: [
        if (pageable)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: hero,
          ),
        Expanded(
          child: paged ? _resultPage(quran, progress, row, resume) : list,
        ),
        TasmeeActionBar(
          children: [
            if (_queue case [final next, ...final rest]) ...[
              FilledButton.icon(
                style: tasmeePrimaryStyle,
                icon: const Icon(Icons.navigate_next_rounded),
                label: Text(
                  next.$1 == next.$2
                      ? 'الموضع التالي: الآية ${next.$1}'
                      : 'الموضع التالي: الآيات ${next.$1}–${next.$2}',
                ),
                onPressed: busy
                    ? null
                    : () {
                        _range(next.$1, next.$2, then: rest);
                        _start(quran);
                      },
              ),
              if (!paged) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  style: tasmeeSecondaryStyle,
                  onPressed: busy ? null : () => _start(quran),
                  child: const Text('إعادة هذا الموضع'),
                ),
              ],
            ] else if (memorization.isNotEmpty || doubts.isNotEmpty) ...[
              FilledButton.icon(
                style: tasmeePrimaryStyle,
                icon: const Icon(Icons.replay),
                label: Text(
                  memorization.isEmpty
                      ? 'سمّع المواضع غير المؤكدة'
                      : 'سمّع مواضع الخطأ',
                ),
                onPressed: busy
                    ? null
                    : () {
                        final [first, ...rest] = mistakeRanges({
                          ...progress.mistakenAyahs,
                          for (final m in doubts) m.ayah,
                        });
                        _range(first.$1, first.$2, then: rest);
                        _start(quran);
                      },
              ),
              if (!paged) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  style: tasmeeSecondaryStyle,
                  onPressed: busy ? null : () => _start(quran),
                  child: const Text('إعادة التسميع'),
                ),
              ],
            ] else
              FilledButton(
                style: tasmeePrimaryStyle,
                onPressed: busy ? null : () => _start(quran),
                child: const Text('إعادة التسميع'),
              ),
          ],
        ),
      ],
    );
  }

  /// The result on the Mushaf pages: each place to review is coloured, and
  /// touching it opens the same card as in the list.
  Widget _resultPage(
    TasmeeQuran quran,
    TasmeeProgress progress,
    Widget Function(SavedMistake, String) card,
    int? resume,
  ) {
    final text = Theme.of(context).textTheme;
    final colors = _reviewColors;
    final places = <({int ayah, int token}), (SavedMistake, String)>{};
    void add(Iterable<MapEntry<String, SavedMistake>> errors) {
      for (final MapEntry(key: id, value: m) in errors) {
        for (final ref in {
          (ayah: m.ayah, token: m.token),
          ...progress.skippedWords(id),
        }) {
          places.putIfAbsent(ref, () => (m, 'للمراجعة'));
        }
      }
    }

    add(progress.errors.entries.where((e) => !_isTajweed(e.value.kind)));
    for (final m in progress.doubts) {
      places.putIfAbsent((ayah: m.ayah, token: m.token), () => (m, 'غير مؤكد'));
    }
    add(progress.errors.entries.where((e) => _isTajweed(e.value.kind)));
    final certain = progress.errors.values.any((m) => !_isTajweed(m.kind));
    final unsure = [
      if (progress.doubts.isNotEmpty) 'غير مؤكد',
      if (progress.errors.values.any((m) => _isTajweed(m.kind))) 'تجويد',
    ].join(' أو ');
    Widget sample(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        mark,
        Text(label, style: text.bodySmall),
      ],
    );
    Widget dots(Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        for (var i = 0; i < 4; i++)
          SizedBox.square(
            dimension: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
      ],
    );
    final open = places.values
        .where((place) => place == _openMistake)
        .firstOrNull;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Column(
              children: [
                if (certain || unsure.isNotEmpty || _past.isNotEmpty)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      spacing: 16,
                      children: [
                        if (certain) sample(dots(colors.red), 'خطأ'),
                        if (unsure.isNotEmpty)
                          sample(dots(colors.gold), unsure),
                        if (_past.isNotEmpty)
                          sample(
                            Container(
                              width: 16,
                              height: 13,
                              decoration: BoxDecoration(
                                color: colors.past,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            'أخطاء سابقة',
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                Expanded(
                  child: _mushaf(
                    quran,
                    progress,
                    _looks(quran, progress, result: true),
                    pages: _resultPages,
                    onWord: (word) {
                      if (!_inRange(word.surah, word.ayah)) return;
                      final verse = quran.verse(word.surah, word.ayah);
                      final place =
                          places[(
                            ayah: word.ayah,
                            token: _tokenOf(verse, word.word),
                          )];
                      if (place == null) return;
                      unawaited(_stopAyah());
                      setState(() {
                        _error = null;
                        _openMistake = place;
                      });
                    },
                  ),
                ),
                if (_error != null && open == null) _errorText(),
                // A short screen leaves the room to the page.
                if (places.isNotEmpty &&
                    (resume == null || box.maxHeight > 480))
                  Text(
                    'اضغط على الكلمة الملوّنة لتفتح الآية',
                    style: text.bodySmall,
                  ),
                if (resume != null)
                  TextButton.icon(
                    style: _statusButton,
                    icon: const Icon(Icons.mic_none_rounded),
                    onPressed: _busy
                        ? null
                        : () {
                            _range(resume, _last, then: _queue);
                            _start(quran);
                          },
                    label: Text('أكمل من الآية $resume'),
                  ),
                const SizedBox(height: 6),
              ],
            ),
            Positioned.fill(
              child: IgnorePointer(
                ignoring: open == null,
                child: ExcludeSemantics(
                  excluding: open == null,
                  child: AnimatedOpacity(
                    opacity: open == null ? 0 : 1,
                    duration: motion,
                    child: Semantics(
                      button: true,
                      label: 'إغلاق الآية',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _closeMistake,
                        child: ColoredBox(
                          color: Colors.black.withValues(alpha: .18),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedSwitcher(
                duration: motion,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (child, old) => Stack(
                  alignment: Alignment.bottomCenter,
                  children: [...old, ?child],
                ),
                transitionBuilder: (child, animation) => SlideTransition(
                  position: animation.drive(
                    Tween(begin: const Offset(0, 1), end: Offset.zero),
                  ),
                  child: child,
                ),
                child: open == null
                    ? const SizedBox(width: double.infinity)
                    : Container(
                        key: const ValueKey('mistake'),
                        width: double.infinity,
                        constraints: BoxConstraints(
                          maxHeight: box.maxHeight * .9,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(28),
                          ),
                        ),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              card(open.$1, open.$2),
                              if (_error != null) _errorText(),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The word to recite next: the first one not yet heard after the last.
  ({int ayah, int token})? _nextWord(
    TasmeeQuran quran,
    TasmeeProgress progress,
  ) {
    if (progress.held case final held?) return held;
    final surah = _surah!.number;
    for (var ayah = progress.currentAyah ?? _first; ayah <= _last; ayah++) {
      if (surah == 1 && ayah == 1) continue;
      final verse = quran.verse(surah, ayah);
      // What comes next, not a word left out behind the reader.
      final reached = ayah == progress.currentAyah
          ? progress.currentToken ?? -1
          : -1;
      for (final token
          in verse.mapping ?? List.generate(verse.tokens.length, (i) => i)) {
        final ref = (ayah: ayah, token: token);
        if (token > reached && !progress.revealed.contains(ref)) return ref;
      }
    }
    return null;
  }

  static int _tokenOf(TasmeeVerse verse, int word) =>
      verse.mapping?.elementAtOrNull(word - 1) ?? word - 1;

  bool _inRange(int surah, int ayah) =>
      surah == _surah?.number && ayah >= _first && ayah <= _last;

  ({Color red, Color gold, Color green, Color past}) get _reviewColors {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.dark
        ? (
            red: theme.colorScheme.error,
            gold: AppColors.goldAccent,
            green: Color.lerp(AppColors.emerald, Colors.white, .35)!,
            past: AppColors.goldAccent.withValues(alpha: .28),
          )
        : (
            red: theme.colorScheme.error,
            // Darker than the accent, to be read on cream.
            gold: const Color(0xff8a6216),
            green: AppColors.emerald,
            past: const Color(0xfff3e3bd),
          );
  }

  /// How the words of a page look. During a session a mistake marks the place
  /// without showing a word not yet recited; the [result] shows that word.
  TasmeeLook Function(TasmeeWord) _looks(
    TasmeeQuran quran,
    TasmeeProgress progress, {
    bool result = false,
  }) {
    final surah = _surah!.number;
    final colors = _reviewColors;
    final owed = progress.owed;
    // True for a memorization mistake, which wins when a word also has a
    // tajweed note or a doubt.
    final marked = <({int ayah, int token}), bool>{};
    for (final MapEntry(key: id, value: m) in progress.errors.entries) {
      final sure = !_isTajweed(m.kind);
      for (final ref in {
        (ayah: m.ayah, token: m.token),
        if (result) ...progress.skippedWords(id),
      }) {
        marked[ref] = (marked[ref] ?? false) || sure;
      }
    }
    for (final m in progress.doubts) {
      marked.putIfAbsent((ayah: m.ayah, token: m.token), () => false);
    }
    return (word) {
      if (!_inRange(word.surah, word.ayah)) {
        return (visible: false, tone: null, ink: null, mark: null);
      }
      final ref = (
        ayah: word.ayah,
        token: _tokenOf(quran.verse(surah, word.ayah), word.word),
      );
      final recited = result
          ? progress.revealed.contains(ref)
          : progress.shows(ref);
      final prompted = !result && _hint == ref && !recited;
      final current =
          !result &&
          ref.ayah == progress.currentAyah &&
          ref.token == progress.currentToken;
      final visible =
          _assist ||
          // Al-Fatihah's basmala is shown like that of the other surahs.
          surah == 1 && word.ayah == 1 ||
          prompted ||
          recited ||
          result && marked.containsKey(ref);
      final mark = switch (marked[ref]) {
        true => colors.red,
        false => colors.gold,
        null => null,
      };
      return (
        visible: visible,
        tone: prompted
            ? AppColors.emerald.withValues(alpha: .16)
            : mark == null && !result && owed.contains(ref)
            ? AppColors.goldAccent.withValues(alpha: .2)
            : visible && _past.contains(ref)
            ? colors.past
            : null,
        ink: mark ?? (current || prompted ? colors.green : null),
        mark: mark,
      );
    };
  }

  /// Reads out what the page shows, and which words need review.
  String _describe(
    TasmeeQuran quran,
    TasmeeProgress progress,
    TasmeePage page,
    TasmeeLook Function(TasmeeWord) look,
  ) {
    final marked = {
      for (final m in progress.errors.values) (ayah: m.ayah, token: m.token),
      for (final m in progress.doubts) (ayah: m.ayah, token: m.token),
    };
    final ayahs = <int, List<String>>{};
    for (final row in page.rows) {
      if (row is! TasmeeLineRow) continue;
      for (final word in row.words) {
        if (!_inRange(word.surah, word.ayah)) continue;
        final verse = quran.verse(word.surah, word.ayah);
        final token = _tokenOf(verse, word.word);
        (ayahs[word.ayah] ??= []).add(
          (look(word).visible ? verse.tokens[token].group(0)! : 'كلمة مخفية') +
              (marked.contains((ayah: word.ayah, token: token))
                  ? ' تحتاج مراجعة'
                  : ''),
        );
      }
    }
    return [
      'الصفحة ${page.number}',
      for (final MapEntry(key: ayah, value: words) in ayahs.entries)
        words.every((word) => word == 'كلمة مخفية')
            ? 'الآية $ayah مخفية'
            : 'الآية $ayah: ${words.join(' ')}',
    ].join('، ');
  }

  /// The place reached, with the word counted as the page counts it.
  (int, int, int)? _currentWord(TasmeeQuran quran, TasmeeProgress progress) {
    final at = _nextWord(quran, progress);
    if (at == null) return null;
    final mapping = quran.verse(_surah!.number, at.ayah).mapping;
    final word = mapping == null ? at.token : mapping.indexOf(at.token);
    return (_surah!.number, at.ayah, word + 1);
  }

  static final _statusButton = TextButton.styleFrom(
    minimumSize: const Size(0, 34),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  /// One line of a fixed height, so that the page below it never moves.
  Widget _status(TasmeeQuran quran, TasmeeProgress progress) {
    final words = progress.followed;
    final alert = progress.lastAlert;
    final style = Theme.of(context).textTheme.bodyMedium;
    final colors = _reviewColors;
    final mistakes = progress.errors.values
        .where((m) => !_isTajweed(m.kind))
        .toSet()
        .length;
    final doubts = {
      for (final m in progress.doubts) (ayah: m.ayah, token: m.token),
      ...progress.owed,
    }.length;
    TextStyle? figure(Color color) =>
        style?.copyWith(color: color, fontWeight: FontWeight.w700);
    final heard = TasmeeChip(
      children: [
        if (_hearing != null)
          SizedBox.square(
            dimension: 24,
            child: Icon(Icons.headphones, size: 17, color: colors.green),
          )
        else
          Semantics(
            label: 'الميكروفون يستمع',
            child: HeardBeat(
              words: progress.revealed.length,
              size: 24,
              color: colors.green,
            ),
          ),
        if (_startedAt case final since?)
          ElapsedTime(since: since, fontSize: 14, color: colors.green),
      ],
    );
    final (icon, color, label) = mistakes > 0
        ? (Icons.error_outline, colors.red, mistakeCountLabel(mistakes))
        : doubts > 0
        ? (Icons.help_outline, colors.gold, doubtCountLabel(doubts))
        : (Icons.check_circle_outline, colors.green, mistakeCountLabel(0));
    return SizedBox(
      height: 40,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            spacing: 8,
            children: [
              heard,
              if (_hearing case final ayah?)
                Text('تستمع إلى الآية $ayah', style: style)
              else if (_unheard && words < progress.total) ...[
                Text('لا أسمع قراءة الآن', style: style),
                TextButton(
                  style: _statusButton,
                  onPressed: _busy ? null : () => _reconnect(quran),
                  child: const Text('أعد الاتصال'),
                ),
              ] else if (progress.held != null) ...[
                Text(
                  'أعد الكلمة لتكمل',
                  style: figure(progress.heldSurely ? colors.red : colors.gold),
                ),
                TextButton(
                  style: _statusButton,
                  onPressed: _busy ? null : () => _skipMistake(progress),
                  child: const Text('تخطَّ'),
                ),
              ] else if (_sayAgain case final ayah?)
                Text('أعد الآية $ayah ثم أكمل', style: style)
              else if (words == 0 && alert == null)
                Text('ابدأ القراءة من الآية $_first', style: style)
              else if (progress.isComplete && alert == null)
                Text('أتممت المقطع', style: style)
              else ...[
                if (progress.score case final score?)
                  TasmeeChip(
                    children: [
                      Text(
                        '$score%',
                        textDirection: TextDirection.ltr,
                        semanticsLabel: 'الدقة $score بالمئة',
                        style: figure(colors.green),
                      ),
                    ],
                  ),
                // A word is judged after the next one, when the page may have
                // turned: a touch goes back to the last place alerted.
                Semantics(
                  hint: alert == null
                      ? null
                      : 'آخرها الآية ${alert.ayah}، ${_mistakeLabel(alert.kind)}',
                  child: TasmeeChip(
                    onTap: alert == null
                        ? null
                        : () => _openPage(
                            tasmeePageOf(progress.passage.surah, alert.ayah),
                          ),
                    children: [
                      Icon(icon, size: 17, color: color),
                      Text(label, style: figure(color)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The Mushaf pages of the passage, as the session and its result show them.
  Widget _mushaf(
    TasmeeQuran quran,
    TasmeeProgress progress,
    TasmeeLook Function(TasmeeWord) look, {
    required PageController pages,
    (int, int, int)? current,
    ValueChanged<TasmeeWord>? onWord,
  }) {
    final surah = _surah!;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PageView.builder(
      key: ValueKey(pages),
      controller: pages,
      allowImplicitScrolling: true,
      itemCount: _lastPage - _firstPage + 1,
      itemBuilder: (_, index) {
        final number = _firstPage + index;
        return Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TasmeePageView(
                  number: number,
                  look: look,
                  inRange: _inRange,
                  current: current,
                  onWord: onWord,
                  semanticLabel: (page) =>
                      _describe(quran, progress, page, look),
                  fallback: (_) => ListView(
                    padding: const EdgeInsets.all(6),
                    children: [
                      for (var ayah = _first; ayah <= _last; ayah++)
                        if (tasmeePageOf(surah.number, ayah) == number)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _verse(quran, ayah, large: true),
                          ),
                    ],
                  ),
                ),
              ),
            ),
            ExcludeSemantics(
              child: Text(
                arabicDigits(number),
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 19,
                  height: 1.4,
                  color: dark ? AppColors.softGold : AppColors.forestGreen,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _sessionView(TasmeeQuran quran, TasmeeProgress progress) {
    final surah = _surah!;
    return Column(
      children: [
        _status(quran, progress),
        Expanded(
          child: _mushaf(
            quran,
            progress,
            _looks(quran, progress),
            pages: _pages,
            current: _currentWord(quran, progress),
          ),
        ),
        TasmeeActionBar(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TasmeeControl(
                  icon: _assist
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  label: _assist ? 'إخفاء' : 'إظهار',
                  onPressed: () => setState(() {
                    _assist = !_assist;
                    _assisted = _assisted || _assist;
                  }),
                ),
                TasmeeControl(
                  icon: Icons.lightbulb_outline,
                  label: 'الكلمة التالية',
                  onPressed: _hearing != null
                      ? null
                      : () => _showNextWord(quran, progress),
                ),
                if (_hearing != null)
                  TasmeeControl(
                    icon: Icons.pause_rounded,
                    label: 'إيقاف',
                    onPressed: _hush,
                  )
                else
                  TasmeeControl(
                    icon: Icons.headphones,
                    label: 'استماع',
                    onPressed: !_busy && surah.available
                        ? () => _hear(quran, progress)
                        : null,
                  ),
                TasmeeControl(
                  icon: Icons.stop_rounded,
                  label: 'إنهاء',
                  // The microphone opening again after an ayah can be ended too.
                  onPressed: _stopping != null || _busy && _hearing == null
                      ? null
                      : _finish,
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  void _showNextWord(TasmeeQuran quran, TasmeeProgress progress) {
    final next = _nextWord(quran, progress);
    if (next == null) return;
    setState(() {
      _hint = next;
      _hinted.add(next.ayah);
    });
    unawaited(_openPage(tasmeePageOf(_surah!.number, next.ayah)));
  }

  List<Widget> _sessionActions() => [
    Text(
      'الجزء ${fullMushafCatalog.page(_shownPage ?? _firstPage)?.juz ?? ''}',
      style: Theme.of(context).textTheme.bodyMedium,
    ),
    const SizedBox(width: 20),
  ];

  Widget _errorText() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      _error!,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  Widget _setup(TasmeeQuran quran, bool enabled) {
    final surah = _surah!;
    final count = quran.verseCount(surah.number);
    final whole = _first == 1 && _last == count;
    final controls = <Widget>[
      TasmeeHero(
        leading: StarNumberBadge(number: surah.number, inverted: true),
        title: surah.displayName,
        subtitle: ayahCountLabel(count),
        trailing: enabled
            ? const Icon(Icons.swap_horiz_rounded, color: AppColors.softGold)
            : null,
        onTap: enabled ? _pickSurah : null,
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'الآيات $_first إلى $_last',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (enabled) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppFilterChip(
                      label: 'السورة كاملة',
                      selected: whole,
                      onSelected: () => _range(1, count),
                    ),
                    AppFilterChip(
                      label: 'نطاق الآيات',
                      selected: !whole,
                      onSelected: () => _pickRange(count),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            SwitchListTile(
              title: const Text('إظهار الآيات للمساعدة'),
              value: _assist,
              onChanged: enabled
                  ? (value) => setState(() => _assist = value)
                  : null,
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              title: const Text('التوقف عند الخطأ'),
              subtitle: Text(
                _stopAtMistakes
                    ? 'يطلب إعادة الكلمة عند الخطأ أو الشك.'
                    : 'تكمل القراءة ويُسجَّل الخطأ.',
              ),
              value: _stopAtMistakes,
              onChanged: !enabled
                  ? null
                  : (v) async {
                      setState(() => _stopAtMistakes = v);
                      await (await SharedPreferences.getInstance()).setBool(
                        'tasmee_stop_at_mistakes',
                        v,
                      );
                    },
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            ExpansionTile(
              shape: const Border(),
              title: const Text('إعدادات التسميع'),
              children: [
                SwitchListTile(
                  title: const Text('فحص التجويد'),
                  subtitle: const Text(
                    'ملاحظات الحركات والمد المتصل واللازم مساعدة ولا تغني عن المعلم.',
                  ),
                  value: _tajweed,
                  onChanged: !enabled
                      ? null
                      : (v) async {
                          setState(() => _tajweed = v);
                          await (await SharedPreferences.getInstance()).setBool(
                            'tasmee_tajweed',
                            v,
                          );
                        },
                ),
                SwitchListTile(
                  title: const Text('التلقين عند التوقف'),
                  subtitle: const Text(
                    'إذا توقفت عن القراءة تظهر لك الكلمة التالية وحدها.',
                  ),
                  value: _prompt,
                  onChanged: !enabled
                      ? null
                      : (v) async {
                          setState(() => _prompt = v);
                          await (await SharedPreferences.getInstance()).setBool(
                            'tasmee_prompt',
                            v,
                          );
                        },
                ),
                SwitchListTile(
                  title: const Text('اهتزاز عند الخطأ في الآية'),
                  value: _vibrate,
                  onChanged: !enabled
                      ? null
                      : (v) async {
                          setState(() => _vibrate = v);
                          await (await SharedPreferences.getInstance()).setBool(
                            'tasmee_haptic',
                            v,
                          );
                        },
                ),
                SwitchListTile(
                  title: const Text('جرس عند الخطأ في الآية'),
                  value: _bell,
                  onChanged: !enabled
                      ? null
                      : (v) async {
                          setState(() => _bell = v);
                          if (v) unawaited(ringMistakeBell());
                          await (await SharedPreferences.getInstance()).setBool(
                            'tasmee_bell',
                            v,
                          );
                        },
                ),
              ],
            ),
          ],
        ),
      ),
    ];
    final ayahs = _visibleAyahs;
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            itemCount: controls.length + ayahs.length,
            itemBuilder: (context, index) {
              final Widget child;
              if (index < controls.length) {
                child = controls[index];
              } else {
                final number = ayahs[index - controls.length];
                child = _verse(quran, number);
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: child,
              );
            },
          ),
        ),
        TasmeeActionBar(
          children: [
            if (_error != null) _errorText(),
            if (_starting != null)
              ..._startingView()
            else ...[
              if (!_modelReady)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'يُنزَّل نموذج التسميع مرة واحدة (نحو 34 ميجابايت)، وصوتك يبقى على جهازك.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              FilledButton.icon(
                style: tasmeePrimaryStyle,
                icon: const Icon(Icons.mic_none_rounded),
                label: const Text('ابدأ التسميع'),
                onPressed: _busy ? null : () => _start(quran),
              ),
            ],
          ],
        ),
      ],
    );
  }

  List<Widget> _startingView() {
    final download = TasmeeEngine.download.value;
    final known = download != null && download.total > 0;
    return [
      Text(
        TasmeeEngine.isLoaded
            ? 'جارٍ بدء التسميع…'
            : switch (download?.stage) {
                'reference' => 'جارٍ تنزيل فهرس المحرك…',
                'warmup' => 'جارٍ تجهيز النموذج…',
                _ => 'جارٍ تجهيز نموذج التسميع…',
              },
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          minHeight: 6,
          value: known ? download.fraction.clamp(0.0, 1.0) : null,
        ),
      ),
      TextButton(
        onPressed: _stopping == null ? _finish : null,
        child: const Text('إلغاء البدء'),
      ),
    ];
  }

  List<int> get _visibleAyahs {
    if (_assist) return [for (var ayah = _first; ayah <= _last; ayah++) ayah];
    final progress = _progress;
    if (progress == null) return const [];
    return {
      ...progress.revealed.map((word) => word.ayah),
      ...progress.errors.values.map((word) => word.ayah),
    }.toList()..sort();
  }

  Widget _verse(TasmeeQuran quran, int ayah, {bool large = false}) {
    final surah = _surah!.number;
    final verse = quran.verse(surah, ayah);
    final basmala = quran.basmalaTokens(surah, ayah);
    final start = basmala == 0 ? 0 : verse.tokens[basmala].start;
    final owed = _progress?.owed ?? const {};
    final errors =
        _progress?.errors.values
            .where((value) => value.ayah == ayah)
            .toList() ??
        [];
    final doubts =
        _progress?.doubts.where((value) => value.ayah == ayah).toList() ??
        const [];
    final scheme = Theme.of(context).colorScheme;
    final spans = <InlineSpan>[];
    if (_assist && errors.isEmpty && doubts.isEmpty) {
      spans.add(TextSpan(text: verse.text.substring(start)));
    } else {
      var end = start;
      for (final (index, token) in verse.tokens.indexed.skip(basmala)) {
        final kinds = [
          for (final m in errors)
            if (m.token == index) m.kind,
        ];
        // Memorization red wins when a word also has a tajweed note.
        final mark = kinds.isEmpty
            ? doubts.any((m) => m.token == index)
                  ? AppColors.goldAccent
                  : null
            : kinds.every(_isTajweed)
            ? AppColors.goldAccent
            : scheme.errorContainer;
        // A mistake marks the place without showing a word not yet recited.
        // Al-Fatihah's basmala is shown like that of the other surahs.
        final visible =
            _assist ||
            surah == 1 && ayah == 1 ||
            index < (verse.mapping?.firstOrNull ?? 0) ||
            _hint == (ayah: ayah, token: index) ||
            _progress?.revealed.contains((ayah: ayah, token: index)) == true;
        if (token.start > end)
          spans.add(TextSpan(text: verse.text.substring(end, token.start)));
        if (visible) {
          spans.add(
            TextSpan(
              text: token.group(0),
              style: mark == null
                  ? null
                  : TextStyle(
                      backgroundColor: mark,
                      color: mark == AppColors.goldAccent
                          ? AppColors.lightText
                          : scheme.onErrorContainer,
                    ),
            ),
          );
        } else {
          spans.add(
            TextSpan(
              text: token.group(0),
              semanticsLabel: mark == null
                  ? 'كلمة مخفية'
                  : 'كلمة مخفية تحتاج مراجعة',
              style: TextStyle(
                color: Colors.transparent,
                backgroundColor:
                    mark ??
                    (owed.contains((ayah: ayah, token: index))
                        ? AppColors.goldAccent.withValues(alpha: .25)
                        : null),
                decoration: TextDecoration.underline,
                decorationColor: scheme.outlineVariant,
              ),
            ),
          );
        }
        end = token.end;
      }
      if (_assist && end < verse.text.length)
        spans.add(TextSpan(text: verse.text.substring(end)));
    }
    final notes = {
      for (final error in errors) _mistakeLabel(error.kind),
      if (doubts.isNotEmpty) 'موضع غير مؤكد',
    }.join(' · ');
    final card = Card(
      child: Padding(
        padding: EdgeInsets.all(large ? 20 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                StarNumberBadge(number: ayah, size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    notes,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(children: spans),
              textAlign: large ? TextAlign.center : TextAlign.start,
              style: TextStyle(
                color: scheme.onSurface,
                fontFamily: 'Amiri',
                fontSize: large ? 28 : 25,
                height: large ? 1.9 : 1.7,
              ),
            ),
          ],
        ),
      ),
    );
    if (basmala == 0) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            // At-Tin and Al-Qadr write it as joined to the surah before.
            quran.verse(1, 1).text,
            style: TextStyle(
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.softGold
                  : AppColors.forestGreen,
              fontFamily: 'Amiri',
              fontSize: 27,
              height: 1.8,
            ),
          ),
        ),
        const SizedBox(height: 8),
        card,
      ],
    );
  }

  void _range(int first, int last, {List<(int, int)> then = const []}) =>
      setState(() {
        _first = first;
        _last = last;
        _queue = then;
        _progress = null;
        _finished = false;
      });

  Future<void> _pickRange(int count) async {
    final result = await showDialog<(int, int)>(
      context: context,
      builder: (_) => _RangeDialog(_first, _last, count),
    );
    if (mounted && result != null) _range(result.$1, result.$2);
  }
}

bool _isTajweed(String kind) => pronunciationLabels.containsKey(kind);

class _MistakeMark extends StatelessWidget {
  const _MistakeMark(this.kind, {this.doubtful = false});
  final String kind;
  final bool doubtful;
  @override
  Widget build(BuildContext context) => Icon(
    _isTajweed(kind)
        ? Icons.graphic_eq
        : doubtful
        ? Icons.help_outline
        : Icons.error_outline,
    color: _isTajweed(kind) || doubtful
        ? AppColors.goldAccent
        : Theme.of(context).colorScheme.error,
    semanticLabel: _isTajweed(kind)
        ? 'ملاحظة تجويد'
        : doubtful
        ? 'موضع غير مؤكد'
        : 'خطأ حفظ',
  );
}

String _mistakeLabel(String kind) => switch (kind) {
  'wrong_word' => 'كلمة تحتاج مراجعة',
  'omitted_word' => 'كلمة ناقصة',
  'added_word' => 'كلمة زائدة',
  _ => pronunciationLabels[kind] ?? 'موضع متجاوز',
};

class _RangeDialog extends StatefulWidget {
  const _RangeDialog(this.first, this.last, this.count);
  final int first, last, count;
  @override
  State<_RangeDialog> createState() => _RangeDialogState();
}

class _RangeDialogState extends State<_RangeDialog> {
  late int _first = widget.first;
  late int _last = widget.last;
  bool _invalid = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('نطاق الآيات'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          initialValue: '$_first',
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'من الآية'),
          onChanged: (value) => _first = int.tryParse(_digits(value)) ?? 0,
        ),
        TextFormField(
          initialValue: '$_last',
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'إلى الآية'),
          onChanged: (value) => _last = int.tryParse(_digits(value)) ?? 0,
        ),
        if (_invalid) Text('اختر نطاقًا صحيحًا بين 1 و${widget.count}.'),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () {
          if (_first < 1 || _last < _first || _last > widget.count) {
            setState(() => _invalid = true);
            return;
          }
          Navigator.pop(context, (_first, _last));
        },
        child: const Text('اعتماد'),
      ),
    ],
  );
}

String _digits(String input) =>
    input.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
      final code = match[0]!.codeUnitAt(0);
      return (code >= 0x6f0 ? code - 0x6f0 : code - 0x660).toString();
    });

class _SurahPicker extends StatefulWidget {
  const _SurahPicker(
    this.surahs,
    this.quran,
    this.history,
    this.weak,
    this.select,
    this.quiz,
  );
  final VoidCallback quiz;
  final void Function(SurahModel surah, int? ayah) select;
  final List<SurahModel> surahs;
  final TasmeeQuran quran;
  final List<String> history;
  final List<WeakAyah> weak;
  @override
  State<_SurahPicker> createState() => _SurahPickerState();
}

class _SurahPickerState extends State<_SurahPicker> {
  String _query = '';
  List<WeakAyah> _weak = const [];
  Map<int, DateTime> _dates = const {};

  @override
  void initState() {
    super.initState();
    _review();
  }

  @override
  void didUpdateWidget(_SurahPicker old) {
    super.didUpdateWidget(old);
    if (old.history != widget.history || old.weak != widget.weak) _review();
  }

  void _review() {
    _weak = [
      for (final ref in widget.weak)
        if (ref.ayah >= 1 && ref.ayah <= widget.quran.verseCount(ref.surah))
          ref,
    ];
    _dates = lastSessions(widget.history);
  }

  Future<void> _openWeak(Map<int, SurahModel> surahs) async {
    final picked = await showModalBottomSheet<WeakAyah>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .7,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Text(
                'مواضع تحتاج مراجعة',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text('تُزال الآية إذا سمّعتها كاملة من حفظك دون خطأ.'),
              for (final ref in _weak)
                if (surahs[ref.surah] case final surah?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: StarNumberBadge(number: ref.ayah, size: 38),
                        title: Text('${surah.displayName} · الآية ${ref.ayah}'),
                        subtitle: Text(
                          ayahText(widget.quran, ref.surah, ref.ayah),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 18,
                            height: 1.9,
                          ),
                        ),
                        onTap: () => Navigator.pop(context, ref),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      widget.select(surahs[picked.surah]!, picked.ayah);
    }
  }

  String _normalize(String text) => _digits(
    text,
  ).trim().replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll(RegExp('[ً-ْٰ]'), '');

  @override
  Widget build(BuildContext context) {
    final query = _normalize(_query);
    final rows = widget.surahs
        .where(
          (surah) =>
              _normalize('سورة ${surah.displayName}').contains(query) ||
              '${surah.number}' == query,
        )
        .toList();
    final theme = Theme.of(context);
    final byNumber = {for (final s in widget.surahs) s.number: s};
    final weak = _weak.where((ref) => byNumber.containsKey(ref.surah)).length;
    final head = [
      if (query.isEmpty) ...[
        GreenHeader(
          icon: Icons.mic_none_rounded,
          title: 'سمّع حفظك',
          subtitle: 'صوتك يبقى على جهازك',
          trailing: FilledButton(
            style: goldButtonStyle,
            onPressed: widget.quiz,
            child: const Text('اختبرني'),
          ),
        ),
        if (weak > 0) ...[
          const SizedBox(height: 12),
          AppListCard(
            children: [
              AppListRow(
                icon: Icons.replay_rounded,
                color: AppColors.goldAccent,
                title: 'مواضع تحتاج مراجعة',
                subtitle: '${ayahCountLabel(weak)} من جلساتك السابقة',
                onTap: () => _openWeak(byNumber),
              ),
            ],
          ),
        ],
        const AppSectionTitle('السور'),
      ],
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
      child: Column(
        children: [
          AppSearchField(
            hint: 'ابحث باسم السورة أو رقمها',
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('لا توجد نتائج مطابقة'))
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: head.length + rows.length,
                    itemBuilder: (context, index) {
                      if (index < head.length) return head[index];
                      final row = rows[index - head.length];
                      final last = _dates[row.number];
                      return JoinedRow(
                        index: index - head.length,
                        count: rows.length,
                        child: ListTile(
                          minTileHeight: 62,
                          contentPadding: const EdgeInsetsDirectional.fromSTEB(
                            14, 4, 14, 4,
                          ),
                          leading: StarNumberBadge(number: row.number),
                          title: Text(
                            'سورة ${row.displayName}',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 22,
                              height: 1.5,
                            ),
                          ),
                          subtitle: Text(
                            [
                              ayahCountLabel(
                                widget.quran.verseCount(row.number),
                              ),
                              if (last != null)
                                'آخر تسميع ${arabicDayMonth(last)}',
                            ].join(' · '),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 12.5,
                            ),
                          ),
                          trailing: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.emerald.withValues(alpha: .14),
                            ),
                            child: const Icon(
                              Icons.mic_none_rounded,
                              size: 20,
                              color: AppColors.emerald,
                            ),
                          ),
                          onTap: () => widget.select(row, null),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _TasmeeHistory extends StatefulWidget {
  const _TasmeeHistory(this.quran);
  final TasmeeQuran quran;
  @override
  State<_TasmeeHistory> createState() => _HistoryState();
}

class _HistoryState extends State<_TasmeeHistory> {
  /// Null when a damaged record names no word of the Quran.
  String? _word(int surah, SavedMistake mistake) {
    final quran = widget.quran;
    if (mistake.ayah < 1 || mistake.ayah > quran.verseCount(surah)) return null;
    return quran
        .verse(surah, mistake.ayah)
        .tokens
        .elementAtOrNull(mistake.token)
        ?.group(0);
  }

  @override
  Widget build(BuildContext context) {
    final surahs = {
      for (final s in context.read<RecitationsProvider>().surahs)
        s.number: s.displayName,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('جلسات التسميع')),
      body: FutureBuilder<SharedPreferences>(
        initialData: readyPreferences,
        future: SharedPreferences.getInstance(),
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return const Center(child: Text('تعذر قراءة الجلسات.'));
          if (!snapshot.hasData) return const QuietLoading();
          final entries =
              snapshot.data!.getStringList('tasmee_sessions_v1') ?? [];
          final sessions = [
            for (final entry in entries)
              if (TasmeeSession.tryParse(entry) case final session?)
                (entry, session),
          ];
          if (sessions.isEmpty)
            return const Center(child: Text('لا توجد جلسات محفوظة.'));
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            itemCount: sessions.length,
            itemBuilder: (context, index) {
              final (entry, session) = sessions[index];
              final errors = session.errors;
              final notes = session.notes;
              final corrected = session.corrected;
              final dateLabel = westernDigits(
                MaterialLocalizations.of(
                  context,
                ).formatMediumDate(session.date),
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    shape: const Border(),
                    title: Text(
                      surahs[session.surah] ?? 'سورة ${session.surah}',
                    ),
                    subtitle: Text(
                      '$dateLabel · الآيات ${session.first}–${session.last} · أخطاء الحفظ ${errors.length} · التجويد ${notes.length}',
                    ),
                    children: [
                      Text(
                        [
                          'المدة ${durationLabel(session.seconds)}',
                          if (session.total case final total?)
                            'الكلمات المتابَعة ${session.words} من $total'
                          else
                            'الكلمات المتابَعة ${session.words}',
                          if (session.lag > 5) 'تأخر المتابعة ${session.lag} ث',
                        ].join(' · '),
                      ),
                      IconButton(
                        tooltip: 'حذف الجلسة',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final prefs = snapshot.data!;
                          final remaining = [
                            ...?prefs.getStringList('tasmee_sessions_v1'),
                          ]..remove(entry);
                          if (await prefs.setStringList(
                                'tasmee_sessions_v1',
                                remaining,
                              ) &&
                              mounted)
                            setState(() {});
                        },
                      ),
                      for (final (list, state) in [
                        (errors, ''),
                        (session.doubts, ' · غير مؤكد'),
                        (notes, ''),
                        (corrected, ' · صُحح'),
                      ])
                        for (final error in list)
                          ListTile(
                            leading: _MistakeMark(
                              error.kind,
                              doubtful: state == ' · غير مؤكد',
                            ),
                            title: Text(
                              [
                                ?_word(session.surah, error),
                                'الآية ${error.ayah}',
                                '${_mistakeLabel(error.kind)}$state',
                              ].join(' · '),
                            ),
                          ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
