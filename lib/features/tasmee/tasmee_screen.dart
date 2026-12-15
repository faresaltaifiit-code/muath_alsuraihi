import 'dart:async';
import 'dart:convert';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

import '../../core/constants/app_colors.dart';
import '../../data/models/surah_model.dart';
import '../../providers/player_provider.dart';
import '../../providers/recitations_provider.dart';
import '../../widgets/app_design_widgets.dart';
import 'ayah_audio.dart';
import 'tasmee_quran.dart';
import 'tasmee_review.dart';
import 'tasmee_widgets.dart';

class TasmeeScreen extends StatefulWidget {
  const TasmeeScreen({super.key, this.createAyahAudio = BundledAyahAudio.new});

  final AyahAudio Function() createAyahAudio;

  @override
  State<TasmeeScreen> createState() => _TasmeeScreenState();
}

class _TasmeeScreenState extends State<TasmeeScreen>
    with WidgetsBindingObserver {
  late final PlayerProvider _player;
  late final Future<TasmeeQuran> _quran = _loadQuran();
  Tilawa? _engine;
  Future<Tilawa>? _engineLoading;
  TilawaSession? _session;
  Microphone? _microphone;
  StreamSubscription<TilawaEvent>? _events;
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _routeChanges;
  Future<void>? _starting, _stopping;
  SurahModel? _surah;
  TasmeeProgress? _progress;
  LoadProgress? _download;
  String? _error;
  int _first = 1, _last = 1, _generation = 0;
  final _pages = PageController();
  bool _tajweed = false;
  int _wordCount = 1;
  int _seconds = 0;
  int? _shownAyah;
  ({int ayah, int token})? _hint;
  bool _assist = false, _vibrate = false, _ownsAudio = false;
  bool _finished = false,
      _left = false,
      _listening = false,
      _openingAudio = false;
  DateTime? _startedAt;
  List<String> _history = const [];
  // True once the model has been downloaded on this device.
  bool _modelReady = false;
  // Ayahs the reader was shown, so they do not count as recited from memory.
  bool _assisted = false;
  final _hinted = <int>{};

  AyahTimes? _ayahTimes;
  AyahAudio? _ayahAudio;
  // The mistake whose ayah is open in the result, as its row names it.
  Object? _openMistake;
  bool _playingAyah = false, _repeatAyah = false;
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
    SharedPreferences.getInstance().then((p) {
      if (mounted)
        setState(() {
          _tajweed = p.getBool('tasmee_tajweed') ?? false;
          _vibrate = p.getBool('tasmee_haptic') ?? false;
          _modelReady = p.getBool('tasmee_model_ready') ?? false;
          _history = p.getStringList('tasmee_sessions_v1') ?? const [];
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
      // Only iOS has the channel.
    } on PlatformException {
      // The session still works; the screen follows the system setting.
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

  Future<void> _playAyah(Object mistake, AyahClip clip) async {
    if (_busy || _listening) return;
    final request = ++_ayahRequest;
    bool current() => request == _ayahRequest && !_left;
    _update(() {
      _openMistake = mistake;
      _playingAyah = true;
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
      await audio.play(clip, repeat: _repeatAyah);
    } catch (_) {
      if (current()) _update(() => _error = 'تعذر تشغيل الآية.');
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
      _progress = null;
      _finished = false;
      _error = null;
    });
    // Load the engine while the reader chooses, so that the start is quick.
    // The first download still waits for an explicit start.
    if (_modelReady) {
      unawaited(_prepareEngine().then((_) {}, onError: (Object _) {}));
    }
  }

  Future<Tilawa> _prepareEngine() =>
      _engineLoading ??= _createEngine().whenComplete(
        () => _engineLoading = null,
      );

  Future<Tilawa> _createEngine() async {
    if (_engine case final ready?) return ready;
    var shown = -1;
    final engine = await Tilawa.create(
      TilawaOptions(
        models: 'v3',
        tier: TilawaTier.lite,
        telemetry: false,
        onProgress: (progress) {
          final percent = (progress.fraction * 100).floor();
          if (percent == shown && progress.stage == _download?.stage) return;
          shown = percent;
          _update(() => _download = progress);
        },
      ),
    );
    if (engine.capabilities.referenceVersion != TasmeeQuran.reference ||
        engine.model.sha256 !=
            '532f6195f75e4801ce4f99797de891debc5dc6bde27d9cfc4d9a8ab87409533a') {
      await engine.dispose();
      throw const FormatException('Unexpected Tilawa model or reference');
    }
    _engine = engine;
    if (!_modelReady) {
      _modelReady = true;
      await (await SharedPreferences.getInstance()).setBool(
        'tasmee_model_ready',
        true,
      );
    }
    return engine;
  }

  void _start(TasmeeQuran quran) {
    if (_busy || _listening || _surah == null) return;
    final generation = ++_generation;
    final passage = Passage(
      surah: _surah!.number,
      fromAyah: _first,
      toAyah: _last,
    );
    _update(() {
      _wordCount = 0;
      for (var i = _first; i <= _last; i++) {
        final v = quran.verse(passage.surah, i);
        _wordCount += v.mapping?.length ?? v.tokens.length;
      }
      _hint = null;
      _hinted.clear();
      _openMistake = null;
      _repeatAyah = false;
      _assisted = _assist;
      _shownAyah = null;
      _progress = TasmeeProgress(quran, passage, tajweed: _tajweed);
      _error = null;
      _finished = false;
      _download = null;
      _starting = _startSession(passage, generation);
    });
  }

  Future<void> _startSession(Passage passage, int generation) async {
    bool active() => generation == _generation && !_left;
    try {
      await _stopAyah();
      final engine = await _prepareEngine();
      if (!active()) return;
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
      if (!active()) return;
      _update(() {
        _startedAt = DateTime.now();
        _listening = true;
      });
      unawaited(_keepAwake(true));
    } catch (error) {
      if (active()) {
        _update(
          () => _error =
              error is TilawaException && error.name == 'MicrophoneError'
              ? 'تعذر استخدام الميكروفون. تحقّق من إذن الميكروفون في الإعدادات.'
              : _engine == null
              ? 'تعذر تجهيز نموذج التسميع. تحقّق من الاتصال ثم أعد المحاولة.'
              : 'تعذر بدء التسميع. حاول مرة أخرى.',
        );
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

  void _apply(TilawaEvent event) {
    final progress = _progress;
    if (progress == null) return;
    final before = progress.revision;
    final alert = progress.apply(event);
    if (alert && _vibrate && !_left && _stopping == null)
      unawaited(HapticFeedback.mediumImpact());
    if (before != progress.revision && mounted && !_left) {
      setState(() {});
      // Follow the reader to a new ayah, but leave manual browsing alone.
      final ayah = progress.currentAyah;
      if (ayah != null && ayah != _shownAyah && _pages.hasClients) {
        _shownAyah = ayah;
        if (_pages.page?.round() != ayah - _first) {
          _pages.jumpToPage(ayah - _first);
        }
      }
    }
  }

  Future<void> _finish() {
    if (_stopping case final pending?) return pending;
    if (_starting == null && !_listening && !_ownsAudio) return Future.value();
    _generation++;
    final stopped = _stopSession(_starting);
    _update(() => _stopping = stopped);
    return stopped;
  }

  Future<void> _stopSession(Future<void>? starting) async {
    try {
      await starting;
      await _releaseAudio();
      final progress = _progress;
      final started = _startedAt;
      if (progress != null && started != null) {
        await _save(progress, started);
        _update(() => _finished = true);
      }
    } catch (_) {
      _update(() => _error = 'تعذر حفظ نتيجة الجلسة.');
    } finally {
      _update(() {
        _startedAt = null;
        _listening = false;
        _stopping = null;
      });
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
      if (mic != null) {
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
    final prefs = await SharedPreferences.getInstance();
    const key = 'tasmee_sessions_v1';
    final history = prefs.getStringList(key) ?? [];
    final end = DateTime.now();
    _seconds = end.difference(started).inSeconds;
    final passage = progress.passage;
    final entry = jsonEncode({
      'date': started.toIso8601String(),
      'seconds': end.difference(started).inSeconds,
      'surah': passage.surah,
      'first': passage.fromAyah,
      'last': passage.toAyah,
      'revealed': progress.revealed.length,
      'clean': [
        if (!_assisted)
          for (final ayah in progress.cleanAyahs)
            if (!_hinted.contains(ayah)) ayah,
      ],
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
      'errors': [
        for (final mistake
            in progress.errors.values
                .where((m) => !pronunciationLabels.containsKey(m.kind))
                .toSet())
          {'ayah': mistake.ayah, 'token': mistake.token, 'kind': mistake.kind},
      ],
    });
    final saved = [entry, ...history.take(99)];
    if (!await prefs.setStringList(key, saved)) {
      throw StateError('Could not save Tasmee session');
    }
    _history = saved;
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
    unawaited(
      _finish().whenComplete(() async {
        try {
          await _engineLoading;
        } catch (_) {
          /* The engine never loaded. */
        }
        try {
          await _engine?.dispose();
        } catch (_) {
          /* Engine already released. */
        }
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Back returns to the surah list first; during a session it ends and leaves.
    canPop: _surah == null || _listening || _busy,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) setState(() => _surah = null);
    },
    child: _scaffold(context),
  );

  Widget _scaffold(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_surah?.displayName ?? 'تسميع'),
      actions: [
        IconButton(
          icon: const Icon(Icons.history),
          tooltip: 'جلسات التسميع',
          onPressed: _busy
              ? null
              : () async {
                  await _finish();
                  if (!context.mounted) return;
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const _TasmeeHistory(),
                    ),
                  );
                  final prefs = await SharedPreferences.getInstance();
                  _update(
                    () => _history =
                        prefs.getStringList('tasmee_sessions_v1') ?? const [],
                  );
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
        if (quran == null)
          return const Center(child: CircularProgressIndicator());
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
            (s, ayah) => _select(quran, s, ayah),
          );
        }
        final progress = _progress;
        if (_finished && progress != null) return _result(quran, progress);
        if (_listening && progress != null) return _sessionView(quran, progress);
        return _setup(quran, enabled);
      },
    ),
  );

  Widget _result(TasmeeQuran quran, TasmeeProgress progress) {
    final surah = _surah!;
    final issues = progress.errors.values.toSet();
    final memorization = issues.where((m) => !_isTajweed(m.kind)).toList();
    final tajweed = issues.where((m) => _isTajweed(m.kind)).toList();
    final corrected = progress.corrected.values.toSet();
    final score = progress.score;
    final (title, subtitle) = score == null
        ? ('لم تُتابَع أي كلمة', 'اقرأ بصوت واضح وقرّب الجهاز منك.')
        : memorization.isEmpty
        ? ('ما شاء الله', 'لم يُرصد خطأ في الحفظ فيما تلوته.')
        : ('أحسنت، واصل', 'راجع المواضع التالية ثم أعد تسميعها.');
    Widget row(({int ayah, int token, String kind}) m, String state) {
      final id = (m, state);
      final clip = _ayahTimes?.clip(surah.number, m.ayah);
      final playing = _playingAyah && _openMistake == id;
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TasmeeMistakeCard(
          mark: _MistakeMark(m.kind),
          verse: quran.verse(surah.number, m.ayah),
          token: m.token,
          details: 'الآية ${m.ayah} · ${_mistakeLabel(m.kind)} · $state',
          open: _openMistake == id,
          playing: playing,
          repeat: _repeatAyah,
          progress: playing ? _ayahAudio?.progress : null,
          onPlay: clip == null || _busy
              ? null
              : () => playing ? _stopAyah() : _playAyah(id, clip),
          canPlay: clip != null,
          onRepeat: () {
            setState(() => _repeatAyah = !_repeatAyah);
            if (_playingAyah) unawaited(_ayahAudio?.setRepeat(_repeatAyah));
          },
        ),
      );
    }

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
    final busy = _busy;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            children: [
              TasmeeHero(
                leading: Container(
                  width: 62,
                  height: 62,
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
                          style: const TextStyle(
                            color: AppColors.softGold,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
                title: title,
                subtitle: subtitle,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  TasmeeStat(value: '$_first–$_last', label: 'الآيات'),
                  const SizedBox(width: 8),
                  TasmeeStat(
                    value: '${progress.revealed.length}',
                    label: 'كلمة متابَعة',
                  ),
                  const SizedBox(width: 8),
                  TasmeeStat(value: durationLabel(_seconds), label: 'المدة'),
                ],
              ),
              if (_error != null) _errorText(),
              heading('أخطاء الحفظ: ${memorization.length}'),
              for (final m in memorization) row(m, 'للمراجعة'),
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
          ),
        ),
        TasmeeActionBar(
          children: [
            if (memorization.isNotEmpty) ...[
              FilledButton.icon(
                style: tasmeePrimaryStyle,
                icon: const Icon(Icons.replay),
                label: const Text('سمّع مواضع الخطأ'),
                onPressed: busy
                    ? null
                    : () {
                        final ayahs = memorization.map((m) => m.ayah).toList()
                          ..sort();
                        _range(ayahs.first, ayahs.last);
                        _start(quran);
                      },
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: tasmeeSecondaryStyle,
                onPressed: busy ? null : () => _start(quran),
                child: const Text('إعادة التسميع'),
              ),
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

  Widget _sessionView(TasmeeQuran quran, TasmeeProgress progress) {
    final surah = _surah!;
    final words = progress.revealed.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: TasmeeHero(
            leading: HeardBeat(words: words),
            title: words >= _wordCount ? 'أتممت المقطع' : 'الميكروفون يستمع',
            subtitle: words == 0
                ? 'ابدأ القراءة من الآية $_first'
                : '$words من $_wordCount كلمة',
            trailing: _startedAt == null
                ? null
                : ElapsedTime(since: _startedAt!),
            progress: _wordCount == 0 ? 0 : words / _wordCount,
          ),
        ),
        Expanded(
          child: PageView.builder(
            controller: _pages,
            itemCount: _last - _first + 1,
            itemBuilder: (_, i) => _FollowScroll(
              position: progress.currentAyah == _first + i
                  ? (progress.currentToken ?? 0) /
                        quran.verse(surah.number, _first + i).tokens.length
                  : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: _verse(
                  quran.verse(surah.number, _first + i),
                  _first + i,
                  large: true,
                ),
              ),
            ),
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
                  label: _assist ? 'إخفاء الآيات' : 'إظهار الآيات',
                  onPressed: () => setState(() {
                    _assist = !_assist;
                    _assisted = _assisted || _assist;
                  }),
                ),
                TasmeeControl(
                  icon: Icons.lightbulb_outline,
                  label: 'الكلمة التالية',
                  onPressed: () => _showNextWord(quran, progress),
                ),
                TasmeeControl(
                  icon: Icons.headphones,
                  label: 'استماع',
                  onPressed: !_busy && surah.available ? _listen : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: tasmeePrimaryStyle,
              onPressed: _busy ? null : _finish,
              icon: const Icon(Icons.stop_rounded),
              label: const Text('إنهاء التسميع'),
            ),
          ],
        ),
      ],
    );
  }

  void _showNextWord(TasmeeQuran quran, TasmeeProgress progress) =>
      setState(() {
        final ayah = progress.currentAyah ?? _first;
        for (var a = ayah; a <= _last; a++) {
          final verse = quran.verse(_surah!.number, a);
          for (final token
              in verse.mapping ?? List.generate(verse.tokens.length, (i) => i)) {
            final ref = (ayah: a, token: token);
            if (!progress.revealed.contains(ref)) {
              _hint = ref;
              _hinted.add(a);
              _pages.jumpToPage(a - _first);
              return;
            }
          }
        }
      });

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
              onChanged: (value) => setState(() => _assist = value),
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
                  onChanged: (v) async {
                    setState(() => _tajweed = v);
                    await (await SharedPreferences.getInstance()).setBool(
                      'tasmee_tajweed',
                      v,
                    );
                  },
                ),
                SwitchListTile(
                  title: const Text('اهتزاز عند الخطأ المؤكد'),
                  value: _vibrate,
                  onChanged: (v) async {
                    setState(() => _vibrate = v);
                    await (await SharedPreferences.getInstance()).setBool(
                      'tasmee_haptic',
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
                child = _verse(quran.verse(surah.number, number), number);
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
    final download = _download;
    final known = _engine == null && download != null && download.total > 0;
    return [
      Text(
        _engine != null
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

  Widget _verse(TasmeeVerse verse, int ayah, {bool large = false}) {
    final owed = _progress?.owed ?? const {};
    final errors =
        _progress?.errors.values
            .where((value) => value.ayah == ayah)
            .toList() ??
        [];
    final scheme = Theme.of(context).colorScheme;
    final spans = <InlineSpan>[];
    if (_assist && errors.isEmpty) {
      spans.add(TextSpan(text: verse.text));
    } else {
      var end = 0;
      for (final (index, token) in verse.tokens.indexed) {
        final kinds = [
          for (final m in errors)
            if (m.token == index) m.kind,
        ];
        // Memorization red wins when a word also has a tajweed note.
        final mark = kinds.isEmpty
            ? null
            : kinds.every(_isTajweed)
            ? AppColors.goldAccent
            : scheme.errorContainer;
        // A mistake marks the place without showing a word not yet recited.
        // The basmala before a first ayah is not followed, so it stays shown.
        final visible =
            _assist ||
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
    final notes = errors
        .map((error) => _mistakeLabel(error.kind))
        .toSet()
        .join(' · ');
    return Card(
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
  }

  void _range(int first, int last) => setState(() {
    _first = first;
    _last = last;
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
  const _MistakeMark(this.kind);
  final String kind;
  @override
  Widget build(BuildContext context) => Icon(
    _isTajweed(kind) ? Icons.graphic_eq : Icons.error_outline,
    color: _isTajweed(kind)
        ? AppColors.goldAccent
        : Theme.of(context).colorScheme.error,
    semanticLabel: _isTajweed(kind) ? 'ملاحظة تجويد' : 'خطأ حفظ',
  );
}

/// Keeps the current word of a long ayah in view as [position] (0–1) advances.
class _FollowScroll extends StatefulWidget {
  const _FollowScroll({required this.position, required this.child});
  final double? position;
  final Widget child;
  @override
  State<_FollowScroll> createState() => _FollowScrollState();
}

class _FollowScrollState extends State<_FollowScroll> {
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(_FollowScroll old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position) _follow();
  }

  void _follow() {
    final position = widget.position;
    if (position == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final view = _controller.position;
      if (view.maxScrollExtent <= 0) return;
      final content = view.maxScrollExtent + view.viewportDimension;
      final target = (content * position - view.viewportDimension / 2).clamp(
        0.0,
        view.maxScrollExtent,
      );
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(controller: _controller, child: widget.child);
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
  const _SurahPicker(this.surahs, this.quran, this.history, this.select);
  final void Function(SurahModel surah, int? ayah) select;
  final List<SurahModel> surahs;
  final TasmeeQuran quran;
  final List<String> history;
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
    if (old.history != widget.history) _review();
  }

  void _review() {
    _weak = weakAyahs(widget.history);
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
                          widget.quran.verse(ref.surah, ref.ayah).text,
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
      if (query.isEmpty)
        weak > 0
            ? TasmeeHero(
                leading: const Icon(
                  Icons.replay_circle_filled_rounded,
                  color: AppColors.softGold,
                  size: 40,
                ),
                title: 'مواضع تحتاج مراجعة',
                subtitle: '${ayahCountLabel(weak)} من جلساتك السابقة',
                trailing: const Icon(
                  Icons.chevron_right,
                  color: AppColors.softGold,
                ),
                onTap: () => _openWeak(byNumber),
              )
            : const TasmeeHero(
                leading: Icon(
                  Icons.mic_none_rounded,
                  color: AppColors.softGold,
                  size: 40,
                ),
                title: 'سمّع حفظك',
                subtitle: 'اختر سورة واقرأ غيبًا، وصوتك يبقى على جهازك.',
              ),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : 8,
      ),
      child: Column(
        children: [
          TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'ابحث باسم السورة أو رقمها',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              fillColor: theme.colorScheme.surface,
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('لا توجد نتائج مطابقة'))
                : ListView.builder(
                    itemCount: head.length + rows.length,
                    itemBuilder: (context, index) {
                      if (index < head.length) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: head[index],
                        );
                      }
                      final row = rows[index - head.length];
                      final last = _dates[row.number];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 4,
                            ),
                            leading: StarNumberBadge(number: row.number),
                            title: Text(
                              row.displayName,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontSize: 23,
                              ),
                            ),
                            subtitle: Text(
                              [
                                ayahCountLabel(
                                  widget.quran.verseCount(row.number),
                                ),
                                if (last != null)
                                  'آخر تسميع ${_digits(MaterialLocalizations.of(context).formatShortMonthDay(last))}',
                              ].join(' · '),
                              style: theme.textTheme.bodyMedium,
                            ),
                            trailing: Icon(
                              Icons.mic_none_rounded,
                              color: theme.colorScheme.secondary,
                            ),
                            onTap: () => widget.select(row, null),
                          ),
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
  const _TasmeeHistory();
  @override
  State<_TasmeeHistory> createState() => _HistoryState();
}

class _HistoryState extends State<_TasmeeHistory> {
  @override
  Widget build(BuildContext context) {
    final surahs = {
      for (final s in context.read<RecitationsProvider>().surahs)
        s.number: s.displayName,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('جلسات التسميع')),
      body: FutureBuilder<SharedPreferences>(
        future: SharedPreferences.getInstance(),
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return const Center(child: Text('تعذر قراءة الجلسات.'));
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          final entries =
              snapshot.data!.getStringList('tasmee_sessions_v1') ?? [];
          if (entries.isEmpty)
            return const Center(child: Text('لا توجد جلسات محفوظة.'));
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final session =
                  jsonDecode(entries[index]) as Map<String, dynamic>;
              final errors = session['errors'] as List;
              final notes = session['notes'] as List? ?? const [];
              final corrected = session['corrected'] as List? ?? const [];
              final date = DateTime.parse(session['date'] as String).toLocal();
              final dateLabel = MaterialLocalizations.of(
                context,
              ).formatMediumDate(date);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                shape: const Border(),
                title: Text(
                  surahs[session['surah']] ?? 'سورة ${session['surah']}',
                ),
                subtitle: Text(
                  '$dateLabel · الآيات ${session['first']}–${session['last']} · أخطاء الحفظ ${errors.length} · التجويد ${notes.length}',
                ),
                children: [
                  Text(
                    '${session['seconds']} ثانية · ${session['revealed']} كلمات متابَعة',
                  ),
                  IconButton(
                    tooltip: 'حذف الجلسة',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final prefs = snapshot.data!;
                      final remaining = [
                        ...?prefs.getStringList('tasmee_sessions_v1'),
                      ]..remove(entries[index]);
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
                    (notes, ''),
                    (corrected, ' · صُحح'),
                  ])
                    for (final error in list)
                      ListTile(
                        leading: _MistakeMark(error['kind'] as String),
                        title: Text(
                          'الآية ${error['ayah']} · الموضع ${(error['token'] as int) + 1} · ${_mistakeLabel(error['kind'] as String)}$state',
                        ),
                      ),
                ],
              )));
            },
          );
        },
      ),
    );
  }
}
