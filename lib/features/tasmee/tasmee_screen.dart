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

import '../../core/theme/app_theme.dart';
import '../../core/utils/western_digits.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/arabic_count.dart';
import '../../core/utils/arabic_date.dart';
import '../../data/models/surah_model.dart';
import '../../providers/player_provider.dart';
import '../../providers/recitations_provider.dart';
import '../../widgets/app_design_widgets.dart';
import '../mushaf/data/mushaf_appearance.dart';
import '../mushaf/data/mushaf_full_catalog.dart';
import '../mushaf/data/mushaf_furniture.dart';
import '../mushaf/presentation/professional_mushaf_screen.dart'
    show MushafPagePhysics;
import 'ayah_audio.dart';
import 'tasmee_engine.dart';
import 'tasmee_judge.dart';
import 'tasmee_page_view.dart';
import 'tasmee_pages.dart';
import 'tasmee_quiz_screen.dart';
import 'tasmee_quran.dart';
import 'tasmee_review.dart';
import 'tasmee_session_bar.dart';
import 'tasmee_strip.dart';
import 'tasmee_widgets.dart';
import 'voice_ask.dart';
import 'voice_share.dart';
import '../../core/utils/mistake_alert.dart';
import '../../core/utils/strong_vibration.dart';

class TasmeeScreen extends StatefulWidget {
  const TasmeeScreen({
    super.key,
    this.createAyahAudio = RecitedAyahAudio.new,
    this.passage,
    this.recital,
    this.at,
  });

  /// Opens «تسميع» on the page it was left at, once that is ready to be shown.
  static Future<void> open(BuildContext context) async {
    if (_onTheWay) return;
    _onTheWay = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final page = _lastPage(prefs);
      await TasmeePages.instance
          .load(page)
          .timeout(const Duration(milliseconds: 250), onTimeout: () => null);
      if (!context.mounted) return;
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                TasmeeScreen(at: (page, savedMushafAppearance(prefs))),
          ),
        ),
      );
    } finally {
      _onTheWay = false;
    }
  }

  static bool _onTheWay = false;

  /// Its own place, apart from that of the reader in the Mushaf.
  static int _lastPage(SharedPreferences prefs) =>
      (prefs.getInt(_lastPageKey) ?? 1).clamp(1, 604);
  static const _lastPageKey = 'tasmee_last_page';

  /// The page of the Mushaf it opens on, and its colour, where they are known
  /// already.
  final (int page, MushafAppearance appearance)? at;

  /// Set where the reader recites from the Mushaf: at once, on its own page,
  /// from any ayah. Going back returns to the page reached.
  final RecitalInMushaf? recital;

  /// Ayahs chosen in the Mushaf. They open at once, and going back returns
  /// to their page.
  final ({int surah, int first, int last})? passage;

  final AyahAudio Function() createAyahAudio;

  @override
  State<TasmeeScreen> createState() => _TasmeeScreenState();
}

/// Ayahs of one surah, as the reader recites them or is to recite them.
typedef _Part = ({SurahModel surah, int first, int last});

/// One surah of a session. The reader can go on to another, or touch an ayah
/// of it: each is followed and saved as it would be alone, and the result
/// tells of them all.
class _Leg {
  _Leg(
    this.surah,
    this.progress, {
    required this.past,
    required this.assisted,
    this.found = false,
  });
  final SurahModel surah;
  final TasmeeProgress progress;

  /// Whether the engine found the reader in it, reciting it already.
  final bool found;

  /// Words mistaken in earlier sessions, as they were when this one started.
  final Set<({int ayah, int token})> past;

  /// Whether the ayahs were shown, so they are not recited from memory.
  bool assisted;

  /// Ayahs with a word shown, and ayahs listened to: neither are they.
  final hinted = <int>{}, replayed = <int>{};
  DateTime? started;
  int seconds = 0, lag = 0;

  /// Where it begins in the first of its [takes], in milliseconds.
  int takenFrom = 0;

  /// The saved record and the ayahs to review before it, so that a mistake
  /// taken out of the result is taken out of both.
  ({String entry, List<WeakAyah> weak})? saved;

  /// The voice of this surah, when the reader shares it, and the mistakes
  /// they said they did not make. Surahs recited one after another share one.
  final takes = <VoiceTake>[];
  final denied = <SavedMistake>{};

  bool get isEmpty => progress.score == null && progress.errors.isEmpty;
  bool get helped => assisted || hinted.isNotEmpty || replayed.isNotEmpty;
  _Part get part => (
    surah: surah,
    first: progress.passage.fromAyah,
    last: progress.passage.toAyah,
  );
  bool has(int surah, int ayah) =>
      surah == this.surah.number && ayah >= part.first && ayah <= part.last;
}

class _TasmeeScreenState extends State<TasmeeScreen>
    with WidgetsBindingObserver {
  late final PlayerProvider _player;
  late final RecitationsProvider _recitations;
  late final Future<TasmeeQuran> _quran = _loadQuran();
  // Until the ayahs chosen in the Mushaf are shown.
  late bool _opening = widget.passage != null || widget.recital != null;

  /// Whether the whole Mushaf is open to the recitation, on its own pages,
  /// rather than some ayahs chosen before.
  late bool _open = widget.passage == null;

  /// Set while the reader looks among the surahs for one to recite.
  bool _choosing = false;

  /// Whether the Mushaf waits for the reader, who chooses there how to begin.
  bool get _resting =>
      _open &&
      widget.recital == null &&
      _surah == null &&
      !_choosing &&
      _finding == null;
  late MushafAppearance _appearance =
      widget.recital?.appearance ?? widget.at?.$2 ?? MushafAppearance.daytime;
  static final _allPages = [for (var page = 1; page <= 604; page++) page];
  TilawaSession? _session;
  Microphone? _microphone;
  VoiceTake? _take;
  StreamSubscription<TilawaEvent>? _events;
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _routeChanges;
  Future<void>? _starting, _stopping;
  // Completed to stop waiting for an engine that is still downloading.
  Completer<void>? _cancelled;
  // Ends the session once the reader has been silent after the last word, and
  // one left open, which would listen for ever.
  Timer? _ending;
  static const _leftOpen = Duration(minutes: 10);
  // Set when nothing has been followed for a while: a pause, or a lost microphone.
  Timer? _quiet;
  // Set when the reader stops at a word: the next one is then shown.
  Timer? _pause, _coming;

  /// Set while the engine looks for the place the reader recites from.
  TasmeeQuran? _finding;

  /// Whether only the ayahs to review are practised, one place after another.
  /// Each ends by itself. Who recites a surah to its end may go on to the next
  /// or to any other, and nobody but them ends the session.
  bool _practice = false;

  /// The surah after the one read to its end, which the reader may go on to,
  /// and whether its first word was shown to them.
  _Part? _upcoming;
  bool _upcomingShown = false;

  /// The same, while the reader has not gone back into the one before it.
  _Part? get _following => (_progress?.isAtEnd ?? false) ? _upcoming : null;

  /// Set once the engine has left the ayahs that alone were to be practised.
  /// What it tells from then on is of others.
  bool _passed = false;
  // Set once that takes long; the ayah found is told for a while.
  Timer? _doubt, _telling;
  bool _unclear = false;
  int? _found;
  // The engine hears again what led it to the place, up to this moment.
  double _replayed = 0;
  // A certain mistake holds the page until its word is said right.
  bool _stopAtMistakes = false;
  bool _unheard = false;
  bool _discard = false;
  SurahModel? _surah;
  // The surahs of the session in the order recited; the last is the live one.
  // No surah is in it twice.
  final _legs = <_Leg>[];
  _Leg? get _leg => _legs.lastOrNull;
  TasmeeProgress? get _progress => _leg?.progress;
  String? _error;
  int _first = 1, _last = 1, _generation = 0;
  // The Mushaf pages of the passage; each session opens them anew.
  late PageController _pages = PageController(
    initialPage: (_seenPage ?? 1) - 1,
  );

  /// Another page shown for a moment in the place of one, so that a page far
  /// away is turned to like the next.
  ({int index, int page})? _standIn;
  // The same pages in the result, opened at the first place to review.
  PageController _resultPages = PageController();
  // The result as a list, in the place of the Mushaf pages.
  bool _details = false;

  /// The Mushaf pages of the surahs in the session, and in its result.
  late List<int> _sheets = _open ? _allPages : const [1];
  List<int> _resultSheets = const [1];
  bool _tajweed = false;
  int _seconds = 0;
  int? _shownPage;

  /// The page before the reader's eyes, which they may turn themselves.
  late int? _seenPage = widget.recital?.page ?? widget.at?.$1;

  /// The page of the reader's place, or where they are to begin.
  int get _placePage =>
      _shownPage ??
      (_surah == null ? _sheets.first : tasmeePageOf(_surah!.number, _first));

  /// Pages being turned by the app, not by the reader, and the last of them.
  int _turning = 0, _turn = 0;
  ({int ayah, int token})? _hint;
  // Who recites on the open Mushaf reads, until they hide the ayahs.
  late bool _assist = _open;
  bool _vibrate = true, _bell = true, _ownsAudio = false;
  DateTime? _lastBell;
  bool _finished = false,
      _left = false,
      _listening = false,
      _openingAudio = false;
  DateTime? _startedAt;
  // When the present session of the engine began to hear.
  DateTime? _followedSince;
  List<String> _history = const [];
  Future<void> _resaving = Future.value();
  List<WeakAyah> _weak = const [];
  // Further ranges of mistakes to practise after the current one.
  List<_Part> _queue = const [];

  /// The passage chosen, while a part of it is recited again.
  _Part? _chosen;
  // True once the model has been downloaded on this device.
  bool _modelReady = false;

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
    _recitations = context.read<RecitationsProvider>();
    WidgetsBinding.instance.addObserver(this);
    AyahTimes.load().then((times) {
      if (mounted) setState(() => _ayahTimes = times);
    }, onError: (Object _) {}); // The result then shows no listen buttons.
    TasmeeEngine.retain();
    TasmeeEngine.download.addListener(_onDownload);
    TasmeeEngine.isDownloaded().then((ready) {
      if (!mounted) return;
      setState(() => _modelReady = ready || _modelReady);
      // Also among the surahs: «سمّع من أي آية» is one tap away.
      _warmUp();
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
        _range((surah: surah, first: passage.first, last: passage.last));
      }, onError: (Object _) {}); // The screen says why.
    }
    final asked = VoiceShare.mustAsk().then((ask) async {
      if (ask && mounted) await askForVoice(context);
      unawaited(VoiceShare.send());
    }, onError: (Object _) {}); // Tasmee works without it.
    final settled = SharedPreferences.getInstance().then((p) {
      if (mounted)
        setState(() {
          if (widget.recital == null) _appearance = savedMushafAppearance(p);
          if (_open && _seenPage == null) {
            _layAt(_seenPage = TasmeeScreen._lastPage(p));
          }
          _tajweed = p.getBool('tasmee_tajweed') ?? false;
          _vibrate = p.getBool('tasmee_haptic') ?? true;
          _bell = p.getBool('tasmee_bell') ?? true;
          _stopAtMistakes = p.getBool('tasmee_stop_at_mistakes') ?? false;
          _readHistory(p);
        });
    });
    if (widget.recital != null) {
      Future.wait([_quran, asked, settled]).then(
        (_) async {
          final quran = await _quran;
          if (!mounted) return;
          setState(() => _opening = false);
          _find(quran);
        },
        onError: (Object _) {
          if (mounted) setState(() => _opening = false);
        },
      );
    }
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

  /// Back to where the surah was chosen: the list, or the Mushaf.
  void _pickSurah() {
    unawaited(_stopAyah());
    setState(() {
      _surah = null;
      if (!_choosing) _rest();
    });
  }

  /// Opens the list of the surahs.
  void _choose() {
    unawaited(_stopAyah());
    setState(() {
      _surah = null;
      _choosing = true;
    });
  }

  /// The Mushaf again, at the page last seen.
  void _rest() {
    _choosing = false;
    // Nothing of the session before is left on the page.
    _legs.clear();
    _queue = const [];
    _chosen = _upcoming = _hint = _found = _sayAgain = _openMistake = null;
    _practice = _details = _finished = false;
    _shownPage = null;
    _assist = true;
    _open = true;
    _sheets = _allPages;
    _layAt(_seenPage ??= 1);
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
      // Ayahs chosen are recited from memory, unless the reader asks for them.
      if (_open) _assist = false;
      _open = false;
      _surah = selected;
      // A weak ayah is practised with the one before it, to fix the joining.
      _first = ayah == null ? 1 : (ayah - 1).clamp(1, count);
      _last = ayah ?? count;
      _queue = const [];
      _chosen = null;
      _practice = ayah != null;
      _legs.clear();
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
    final leg = _newLeg(quran, _surah!, _first, _last);
    final passage = leg.progress.passage;
    _update(() {
      _hint = null;
      _found = null;
      _sayAgain = null;
      _details = false;
      _openMistake = null;
      _repeatAyah = false;
      _shownPage = null;
      _sheets = _open ? _allPages : _pagesOf([leg.part]);
      _legs
        ..clear()
        ..add(leg);
      _error = null;
      _finished = false;
      _starting = _startSession(passage, generation, cancelled.future);
    });
  }

  /// Listens to a reader who chose no surah, until their place is found.
  void _find(TasmeeQuran quran) {
    if (_busy || _listening) return;
    final generation = ++_generation;
    final cancelled = _cancelled = Completer<void>();
    _update(() {
      _finding = quran;
      _practice = false;
      _doubt = null;
      _unclear = false;
      _surah = null;
      _hint = null;
      _found = null;
      _sayAgain = null;
      _details = false;
      _openMistake = null;
      _repeatAyah = false;
      _shownPage = null;
      _legs.clear();
      _queue = const [];
      _chosen = null;
      _error = null;
      _finished = false;
      _starting = _startSession(null, generation, cancelled.future);
    });
  }

  /// The surah the engine now follows the reader in. It hears again from there
  /// what was recited already.
  _Leg? _legAt(TasmeeQuran quran, Map<String, dynamic> place) {
    final surah = _surahOf(place['surah'] as int);
    if (surah == null) {
      _passed = true;
      _error = 'تعذر فتح السورة. اخترها من القائمة.';
      unawaited(_finish());
      return null;
    }
    _replayed = (place['timeMs'] as num).toDouble();
    _surah = surah;
    _first = place['ayah'] as int;
    _last = place['to'] as int;
    _shownPage = tasmeePageOf(surah.number, _first);
    // Back to an ayah of a surah he had left before its end, the reader goes on
    // with that one.
    final left = _legs
        .where((leg) => leg.has(surah.number, _first) && _first > 1)
        .where((leg) => !leg.isEmpty && !leg.progress.reachedEnd)
        .firstOrNull;
    left?.progress.continueFrom(_first, back: true);
    final leg =
        left ?? _newLeg(quran, surah, _first, _last, found: true);
    if (_take case final take? when !leg.takes.contains(take)) {
      leg.takes.add(take);
    }
    return leg;
  }

  /// The engine is sure of the place: from here on this is a session like any
  /// other.
  void _foundPlace(TasmeeQuran quran, Map<String, dynamic> place) {
    final leg = _legAt(quran, place);
    if (leg == null) return;
    _doubt?.cancel();
    if (_stopping == null) _found = _first;
    _legs.add(leg..started = _startedAt ?? DateTime.now());
    if (_left) return; // Kept, but no page shows it.
    unawaited(_showPlace());
  }

  /// The reader has gone on to another surah, the next one or any other, and
  /// the engine with them. The one before is saved as it stands.
  void _goOn(TasmeeQuran quran, Map<String, dynamic> place) {
    if (_hearing != null || _queue.isNotEmpty) {
      _passed = true;
      if (_hearing == null) unawaited(_finish());
      return;
    }
    for (final timer in [_ending, _pause, _coming, _telling]) {
      timer?.cancel();
    }
    final before = _leg!, upcoming = _upcoming?.surah.number;
    // A few words said before a recitation can be in the Quran too. The place
    // they were taken for is forgotten, and the session begins here.
    final mistaken = place['instead'] == true;
    final chosen = _chosen ?? (surah: _surah!, first: _first, last: _last);
    final leg = _legAt(quran, place);
    if (leg == null) return;
    final from = (place['fromMs'] as num).toInt();
    if (!_legs.contains(leg)) leg.takenFrom = from;
    final began =
        _followedSince?.add(Duration(milliseconds: from)) ?? DateTime.now();
    leg.started = began.subtract(Duration(seconds: leg.seconds));
    if (mistaken) {
      _legs.remove(before);
    } else {
      before.seconds = math.max(
        0,
        began.difference(before.started ??= began).inSeconds,
      );
      final forgotten = before.progress.close(
        leftMs: place['leftMs'] as num?,
        after: _surah!.number == before.surah.number + 1,
      );
      if (forgotten) _tellMistake();
      _resaving = _resaving.then((_) => _saveQuietly(before));
    }
    _legs
      ..removeWhere((old) => old.isEmpty || old.surah.number == _surah!.number)
      ..add(leg);
    _chosen = mistaken && _legs.length == 1 ? null : chosen;
    _practice = false;
    _hint = _found = _sayAgain = null;
    _unheard = false;
    if (upcoming != _surah!.number || _first > 1) {
      if (_stopping == null) {
        _found = _first;
        _tellFound();
      }
    } else if (_upcomingShown) {
      // It stays until it is heard, and the ayah is not from memory.
      _hint = _nextWord(quran, leg.progress);
      leg.hinted.add(1);
    }
    _upcoming = null;
    _upcomingShown = false;
    if (_stopping != null) return;
    _layPages();
    unawaited(_openPage(_shownPage!));
    _update(() {});
  }

  Future<void> _saveQuietly(_Leg leg) async {
    try {
      await _save(leg);
    } catch (_) {
      _update(() => _error = 'تعذر حفظ نتيجة الجلسة.');
    }
  }

  Future<void> _showPlace() async {
    try {
      await _prepare(_shownPage!);
    } catch (_) {
      // The page then shows the text of its ayahs.
    }
    if (_finding == null || _left) return;
    _update(() => _finding = null);
    if (_stopping != null) return;
    _tellFound();
    unawaited(_openPage(_shownPage!));
  }

  void _tellFound() => _telling = Timer(
    const Duration(seconds: 5),
    () => _update(() => _found = null),
  );

  /// Back to where the reader began, leaving out what was heard.
  Future<void> _stopFinding() async {
    if (widget.recital != null) return Navigator.of(context).pop();
    _discard = true;
    _update(() {
      _finding = null;
      _surah = null;
      _legs.clear();
    });
    try {
      await _finish();
    } finally {
      _discard = false;
    }
  }

  /// Nothing was found: the reader is back where they began, and told why.
  void _endFinding() {
    if (_finding == null) return;
    _finding = null;
    if (_legs.isNotEmpty || _left) return;
    if (widget.recital case final recital?) {
      recital.message = _error ?? 'لم نجد موضعك. أكمل القراءة أكثر.';
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
      return;
    }
    _tell(_error ?? 'لم نجد موضعك. أكمل القراءة أكثر، أو اختر السورة.');
    _error = null;
  }

  _Leg _newLeg(
    TasmeeQuran quran,
    SurahModel surah,
    int first,
    int last, {
    bool found = false,
  }) => _Leg(
    surah,
    TasmeeProgress(
      quran,
      Passage(surah: surah.number, fromAyah: first, toAyah: last),
      tajweed: _tajweed,
      stopAtMistakes: _stopAtMistakes,
    ),
    past: pastMistakes(_history, _weak, surah.number),
    assisted: _assist,
    found: found,
  );

  /// Whether the ayahs recited are those of the surah to its end, so that the
  /// reader may go on from there.
  bool _toTheEnd(TasmeeQuran quran) =>
      !_practice && _queue.isEmpty && _last == quran.verseCount(_surah!.number);

  SurahModel? _surahOf(int number) => _recitations.surahs
      .where((surah) => surah.number == number)
      .firstOrNull;

  /// Goes on from another place without ending the session: the ayah touched,
  /// or the one reached when the microphone was [lost].
  Future<void> _goTo(
    TasmeeQuran quran,
    _Part to, {
    bool lost = false,
  }) async {
    if (_busy || !_listening || _hearing != null) return;
    final generation = ++_generation;
    bool active() => generation == _generation && !_left;
    _ending?.cancel();
    _quiet?.cancel();
    _pause?.cancel();
    _coming?.cancel();
    final cancelled = _cancelled = Completer<void>();
    final moved = Completer<void>();
    _update(() {
      _hint = null;
      _sayAgain = null;
      _unheard = false;
      _starting = moved.future;
    });
    try {
      // Audio still waiting in a stalled engine is dropped, not worked through.
      _discard = lost;
      try {
        await (lost ? _releaseAudio() : _closeSession());
      } finally {
        _discard = false;
      }
      await _closeLeg();
      if (!active()) return;
      final page = tasmeePageOf(to.surah.number, to.first);
      await _prepare(page);
      if (!active()) return;
      final leg = _newLeg(quran, to.surah, to.first, to.last);
      _update(() {
        final chosen = _chosen ?? (surah: _surah!, first: _first, last: _last);
        _legs.removeWhere(
          (old) => old.isEmpty || old.surah.number == to.surah.number,
        );
        if (lost) {
          _chosen = chosen;
        } else {
          // Where the reader began is where «من جديد» goes back to.
          _chosen = _legs.isEmpty ? null : chosen;
          _queue = const [];
          _practice = false;
        }
        _surah = to.surah;
        _first = to.first;
        _last = to.last;
        _shownPage = page;
        _legs.add(leg);
        _upcoming = null;
        _upcomingShown = false;
        _layPages();
      });
      unawaited(_openPage(page));
      await _startSession(
        leg.progress.passage,
        generation,
        cancelled.future,
        resumed: true,
        keepAudio: !lost,
      );
    } catch (_) {
      if (active()) {
        _update(() => _error ??= 'توقّف التسميع. يمكنك البدء من جديد.');
        unawaited(_finish());
      }
    } finally {
      _update(() => _starting = null);
      moved.complete();
    }
  }

  /// An ayah touched on the page: the recitation goes on from it. Once words
  /// have been recited a touch may be an accident, so it asks first.
  void _touchAyah(TasmeeQuran quran, int number, int ayah) {
    final surah = _surahOf(number);
    if (surah == null || _busy || !_listening || _hearing != null) return;
    final to = (surah: surah, first: ayah, last: quran.verseCount(number));
    if (_legs.every((leg) => leg.isEmpty)) {
      if (number != _surah!.number || ayah != _first) {
        unawaited(_goTo(quran, to));
      }
      return;
    }
    showAppMessage(
      context,
      'سورة ${surah.name}، الآية $ayah',
      action: 'سمّع من هنا',
      onAction: () => unawaited(_goTo(quran, to)),
    );
  }

  /// Without a [passage] the engine finds the place itself.
  Future<void> _startSession(
    Passage? passage,
    int generation,
    Future<void> cancelled, {
    bool resumed = false,
    bool keepAudio = false,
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
      final page = resumed || passage == null ? null : _prepare(_placePage);
      _replayed = 0;
      _passed = false;
      if (!keepAudio) {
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
      }
      final policy = SessionPolicy(
        pronunciation: _tajweed
            ? const Pronunciation.only(['short_vowel', 'madd_natural'])
            : null,
        confirm: Confirm.nextWord,
        minConfidence: minMistakeConfidence,
        countSelfCorrections: false,
      );
      _session = passage == null
          ? await engine.startFreeRecitation(policy: policy)
          : await engine.startMemorization(passage, policy: policy);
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
      if (await VoiceTake.start(_session!) case final take?) {
        _take = take;
        _leg?.takes.add(take);
      }
      if (!active()) return;
      _microphone = await _session!.listen();
      if (_vibrate) await _allowVibration(true);
      // The page is ready before it shows, so that nothing blinks.
      await page;
      if (!active()) return;
      _followedSince = DateTime.now();
      _leg?.started ??= _followedSince;
      if (resumed) {
        _update(() {
          _sayAgain = _hearing;
          _hearing = null;
        });
      } else if (passage == null) {
        _update(() {
          _startedAt = _followedSince;
          _listening = true;
        });
      } else {
        final old = _pages;
        _update(() {
          _standIn = null;
          _seePage(_placePage);
          _pages = PageController(initialPage: _sheets.indexOf(_seenPage!));
          _startedAt = _followedSince;
          _listening = true;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
      _watchSilence();
      _endAfter(_leftOpen);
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
        _update(() {
          _starting = null;
          // Unless the reader ended it, which says so by itself.
          if (!_listening && _stopping == null) _endFinding();
        });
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
    if (!_listening || _stopping != null || _hearing != null) {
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
    final here = _placePage, shown = _seenPage ?? here;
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
    _coming?.cancel();
    final hushed = _hushed = Completer<void>();
    _update(() {
      _hearing = ayah;
      _loadingAyah = true;
      _unheard = false;
      _hint = null;
      _leg!.replayed.add(ayah);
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
    // The ways to begin stay in sight, above all when it speaks of them.
    showAppMessage(
      context,
      message,
      above: _resting ? TasmeeOnMushaf.rise(context) : 0,
    );
  }

  /// Opens the microphone and a session anew from the ayah reached. What was
  /// recited until then is saved as a session of its own.
  Future<void> _reconnect(TasmeeQuran quran) => _goTo(
    quran,
    _following ??
        (
          surah: _surah!,
          first: _progress?.currentAyah ?? _first,
          last: _last,
        ),
    lost: true,
  );

  /// The microphone hears the bell too, so alerts close together ring once.
  void _ringBell() {
    final now = DateTime.now();
    final last = _lastBell;
    if (last != null && now.difference(last) < const Duration(seconds: 1)) {
      return;
    }
    _lastBell = now;
    unawaited(ringMistakeBell());
  }

  void _tellMistake() {
    if (_left || _stopping != null || _hearing != null) return;
    if (_bell) _ringBell();
    if (_vibrate) unawaited(vibrateTwice());
  }

  /// The furthest ayah he was told of that he is reading out of order, and
  /// when. He recites and does not look at the phone.
  int _strayedTo = 0;
  DateTime? _strayedAt;

  /// Rings twice, where a mistake rings once, and again with each ayah he goes
  /// on to. Returns whether he is reading out of order.
  bool _tellStrayed(TasmeeProgress progress) {
    final strayed = progress.strayed;
    if (strayed == null) {
      _strayedTo = 0;
      return false;
    }
    if (_left || _stopping != null || _hearing != null) return true;
    final now = DateTime.now();
    final told = _strayedAt;
    // Another surah is further than any ayah of this one.
    final to = strayed.to ?? 1000;
    if (to <= _strayedTo ||
        told != null && now.difference(told) < const Duration(seconds: 4)) {
      return true;
    }
    _strayedTo = to;
    _strayedAt = now;
    if (_bell) {
      _lastBell = now;
      unawaited(ringMistakeBell());
      Timer(const Duration(milliseconds: 800), () {
        if (_left || _stopping != null || _hearing != null) return;
        _lastBell = DateTime.now();
        unawaited(ringMistakeBell());
      });
    }
    if (_vibrate) unawaited(vibrateTwice());
    return true;
  }

  void _apply(TilawaEvent event) {
    if (_passed) return;
    final place = event.type == 'place'
        ? jsonDecode(event.json) as Map<String, dynamic>
        : null;
    final progress = _progress;
    if (progress == null) {
      final quran = _finding;
      if (quran == null) return;
      if (event is PositionEvent) {
        _watchSilence();
        _doubt ??= Timer(
          const Duration(seconds: 7),
          () => _update(() => _unclear = true),
        );
      } else if (place != null) {
        _foundPlace(quran, place);
      }
      return;
    }
    if (place != null) return _goOn(progress.quran, place);
    // The engine tells its sounds all the while, in silence too, so they are
    // no sign of recitation by themselves.
    final sounds = event is OtherEvent && event.type == 'sounds';
    if (event case PositionEvent(
      :final timeMs,
    ) when _followedSince != null && timeMs > _replayed) {
      final heard = DateTime.now().difference(_followedSince!).inMilliseconds;
      final leg = _leg!;
      leg.lag = math.max(leg.lag, (heard - timeMs) ~/ 1000);
    }
    if (event is PositionEvent && event.state == 'locked' && _sayAgain != null) {
      _update(() => _sayAgain = null);
    }
    // After the last word the reader may be silent for long. Only a microphone
    // that gives nothing at all is lost then.
    if (!sounds || progress.reachedEnd) _watchSilence();
    final before = progress.revision;
    final at = (progress.currentAyah, progress.currentToken);
    final confirmed = progress.apply(event);
    if (!_tellStrayed(progress) && confirmed) _tellMistake();
    // The word being recited is coloured, so going back to one counts too.
    final changed =
        before != progress.revision ||
        at != (progress.currentAyah, progress.currentToken);
    if (_upcoming == null && progress.reachedEnd) _awaitNext(progress.quran);
    if (changed ||
        !(_ending?.isActive ?? false) ||
        // The next surah is known only after some words of it.
        _upcoming != null && sounds && TasmeeJudge.hasVoice(event.json)) {
      _watchEnd(progress);
    }
    _watchComing(progress);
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

  /// The last word before a silence shows without waiting for the next. While
  /// a voice is heard, the engine speaks more often than this.
  void _watchComing(TasmeeProgress progress) {
    _coming?.cancel();
    if (progress.coming == null) return;
    _coming = Timer(const Duration(milliseconds: 700), () {
      if (progress.settle() && mounted && !_left) setState(() {});
    });
  }

  /// The surah is read to its end: the next one is there to go on to.
  void _awaitNext(TasmeeQuran quran) {
    if (_stopping != null || !_toTheEnd(quran)) return;
    final next = _surahOf(_surah!.number + 1);
    if (next == null) return;
    final page = tasmeePageOf(next.number, 1);
    unawaited(TasmeePages.instance.load(page).then((_) {}, onError: (_) {}));
    _update(() {
      _upcoming = (surah: next, first: 1, last: quran.verseCount(next.number));
      _layPages();
    });
  }

  /// Ends the session once the last of the ayahs chosen is read and the reader
  /// is silent. After the last one of a surah it stays open for the next, until
  /// they end it themselves.
  void _watchEnd(TasmeeProgress progress) {
    _ending?.cancel();
    if (!_listening ||
        _starting != null ||
        _stopping != null ||
        _hearing != null) {
      return;
    }
    if (progress.held != null ||
        !progress.reachedEnd ||
        _toTheEnd(progress.quran)) {
      return _endAfter(_leftOpen);
    }
    // Time to go back and correct a word. Any further recitation restarts it.
    _endAfter(Duration(seconds: progress.isComplete ? 4 : 8));
  }

  void _endAfter(Duration silence) {
    _ending?.cancel();
    _ending = Timer(silence, () => unawaited(_finish()));
  }

  void _skipMistake(TasmeeProgress progress) {
    setState(progress.release);
    _watchEnd(progress);
    _watchPause();
  }

  /// Loads a page and the one after it, which the reader comes to next.
  Future<void> _prepare(int page) async {
    await TasmeePages.instance.load(page);
    final next = _sheets.where((other) => other > page).firstOrNull;
    if (next != null) unawaited(TasmeePages.instance.load(next));
  }

  /// The pages of surahs, or of some ayahs of them, in the order of the Mushaf.
  static List<int> _pagesOf(Iterable<_Part> parts) => {
    for (final (:surah, :first, :last) in parts)
      for (
        var page = tasmeePageOf(surah.number, first),
            end = tasmeePageOf(surah.number, last);
        page <= end;
        page++
      )
        page,
  }.toList()..sort();

  /// Takes in the pages of a surah come to. The one before the reader's eyes
  /// stays there, wherever it stands among them now.
  void _layPages() {
    if (_open) return;
    final seen = _seenPage ?? _sheets.first, stood = _sheets.indexOf(seen);
    _sheets = {
      ..._pagesOf([for (final leg in _legs) leg.part]),
      if (_upcoming case final next?) tasmeePageOf(next.surah.number, 1),
      seen,
    }.toList()..sort();
    final stands = _sheets.indexOf(seen);
    if (stands == stood) return;
    _layAt(seen);
  }

  /// Lays the pages anew, opened at one of them.
  void _layAt(int page) {
    final old = _pages;
    _standIn = null;
    _pages = PageController(initialPage: _sheets.indexOf(page));
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _seePage(int page) {
    if (_standIn != null) return;
    _update(() => _seenPage = page);
    widget.recital?.page = page;
    // Whoever recites from the Mushaf leaves the place of «تسميع» as it was.
    if (widget.recital != null || widget.passage != null) return;
    unawaited(
      SharedPreferences.getInstance()
          .then((prefs) => prefs.setInt(TasmeeScreen._lastPageKey, page))
          .then((_) {}, onError: (Object _) {}),
    );
  }

  Future<void> _openPage(int page) async {
    final turn = ++_turn;
    _turning++;
    try {
      await _prepare(page);
      // Pages laid anew are there with the next frame.
      if (mounted && !_pages.hasClients) {
        await WidgetsBinding.instance.endOfFrame;
      }
      final target = _sheets.indexOf(page);
      if (!mounted || turn != _turn || target < 0 || !_pages.hasClients) return;
      final shown = _pages.page?.round();
      if (shown == null) return;
      if (shown != target) {
        if (MediaQuery.disableAnimationsOf(context)) {
          _pages.jumpToPage(target);
        } else {
          if ((shown - target).abs() > 1) {
            // The page seen goes on being seen, but now beside the other.
            final beside = shown < target ? target - 1 : target + 1;
            _update(
              () => _standIn = (
                index: beside,
                page: _standIn?.index == shown
                    ? _standIn!.page
                    : _sheets[shown],
              ),
            );
            _pages.jumpToPage(beside);
            await WidgetsBinding.instance.endOfFrame;
            if (!mounted || turn != _turn || !_pages.hasClients) return;
          }
          await _pages.animateToPage(
            target,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeInOutCubic,
          );
        }
      }
      if (turn != _turn || _left) return;
      _standIn = null;
      // A touch may have held it at another.
      if (_pages.hasClients) _seePage(_sheets[_pages.page!.round()]);
    } finally {
      _turning--;
      _update(() {});
    }
  }

  Future<void> _finish() {
    if (_stopping case final pending?) return pending;
    if (_starting == null && !_listening && !_ownsAudio) return Future.value();
    _generation++;
    _ending?.cancel();
    _quiet?.cancel();
    _pause?.cancel();
    _coming?.cancel();
    _doubt?.cancel();
    _telling?.cancel();
    _found = null;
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
      final started = _startedAt;
      if (_legs.isNotEmpty && started != null) {
        _seconds = DateTime.now().difference(started).inSeconds;
        _finished = true;
        try {
          await _closeLeg();
        } finally {
          await _openResult();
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
        _upcoming = null;
        _upcomingShown = false;
        _loadingAyah = false;
        _listening = false;
        _stopping = null;
        _endFinding();
      });
    }
  }

  /// Saves the surah being recited. One of which nothing was recited leaves
  /// no trace beside the others.
  Future<void> _closeLeg() async {
    await _resaving;
    final leg = _leg;
    if (leg == null) return;
    if (leg.isEmpty) {
      for (final take in leg.takes) {
        if (!take.isDescribed) unawaited(take.drop());
      }
      leg.takes.clear();
      if (_legs.length == 1) return;
      _legs.removeLast();
      final part = _leg!.part;
      _surah = part.surah;
      _first = part.first;
      _last = part.last;
      return;
    }
    final started = leg.started ??= DateTime.now();
    leg.seconds = math.max(0, DateTime.now().difference(started).inSeconds);
    await _save(leg);
  }

  /// The surahs of the session as the Mushaf orders them.
  List<_Leg> get _ordered =>
      [..._legs]..sort((a, b) => a.surah.number - b.surah.number);

  /// Readies the page the result opens at, so that nothing blinks.
  Future<void> _openResult() async {
    final pages = [
      for (final leg in _legs)
        for (final ayah in {
          ...leg.progress.mistakenAyahs,
          for (final m in leg.progress.errors.values) m.ayah,
        })
          tasmeePageOf(leg.surah.number, ayah),
    ];
    final sheets = _pagesOf([for (final leg in _legs) leg.part]);
    final page = pages.isNotEmpty
        ? pages.reduce(math.min)
        : sheets.contains(_shownPage)
        ? _shownPage!
        : sheets.first;
    await _prepare(page);
    if (_left) return;
    _resultPages.dispose();
    _resultPages = PageController(initialPage: sheets.indexOf(page));
    _resultSheets = sheets;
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
    try {
      await _closeSession();
    } finally {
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

  /// Ends the engine's session and its microphone, and takes its last words.
  Future<void> _closeSession() async {
    final mic = _microphone;
    final session = _session;
    final take = _take;
    _microphone = null;
    _session = null;
    _take = null;
    var ended = false;
    try {
      // Without a stop, disposing the session closes the microphone at once.
      if (mic != null && !_discard) {
        for (final event in await mic.stop()) {
          _apply(event);
        }
        ended = true;
      }
    } catch (_) {
      _update(() => _error ??= 'انقطع الميكروفون أثناء الجلسة.');
    } finally {
      try {
        // The last piece comes once the session ends, and what is closed
        // without ending gives no more.
        if (ended) await take?.finish();
        await session?.dispose();
        if (!ended) await take?.finish();
        // Where no place was found there is nothing to tell of it, and one
        // found by the last words still has to hold its recording.
        if (_legs.isEmpty) {
          unawaited(take?.drop());
        } else if (take != null &&
            !_legs.any((leg) => leg.takes.contains(take))) {
          _legs.last.takes.add(take);
        }
      } finally {
        unawaited(_events?.cancel());
        _events = null;
      }
    }
  }

  Future<void> _save(_Leg leg) async {
    final progress = leg.progress;
    final before = leg.saved;
    // Nothing was recited, so there is nothing to keep.
    if (before == null && leg.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    const key = 'tasmee_sessions_v1';
    final history = prefs.getStringList(key) ?? [];
    final clean = [
      if (!leg.assisted)
        for (final ayah in progress.cleanAyahs)
          if (!leg.hinted.contains(ayah) && !leg.replayed.contains(ayah)) ayah,
    ];
    final mistakes = progress.errors.values
        .where((m) => !pronunciationLabels.containsKey(m.kind))
        .toSet();
    final passage = progress.passage;
    final entry = jsonEncode({
      'date': leg.started!.toIso8601String(),
      'seconds': leg.seconds,
      'lag': leg.lag,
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
      'errors': [
        for (final mistake in mistakes)
          {'ayah': mistake.ayah, 'token': mistake.token, 'kind': mistake.kind},
      ],
    });
    final weakBefore = before?.weak ?? _weak;
    final reviewed = reviewedWeak(
      weakBefore,
      passage.surah,
      mistaken: progress.mistakenAyahs.toList()..sort(),
      clean: clean,
    );
    // Saved again, it leaves alone what the surahs after it changed.
    final weak = before == null
        ? reviewed
        : [
            ...reviewed.where((ref) => ref.surah == passage.surah),
            ..._weak.where((ref) => ref.surah != passage.surah),
          ];
    if (!await prefs.setStringList(weakKey, encodeWeak(weak))) {
      throw StateError('Could not save the ayahs to review');
    }
    _weak = weak;
    final saved = before != null && history.contains(before.entry)
        ? [for (final old in history) old == before.entry ? entry : old]
        : [entry, ...history.take(99)];
    if (!await prefs.setStringList(key, saved)) {
      throw StateError('Could not save Tasmee session');
    }
    _history = saved;
    leg.saved = (entry: entry, weak: weakBefore);
    for (final (n, take) in leg.takes.indexed) {
      await take.describe(leg, {
        'part': n + 1,
        'parts': leg.takes.length,
        if (n == 0 && leg.takenFrom > 0) 'fromMs': leg.takenFrom,
        'tajweed': _tajweed,
        'stops': _stopAtMistakes,
        'helped': leg.helped,
        'shown': {...jsonDecode(entry) as Map<String, Object?>}..remove('date'),
        'denied': [
          for (final m in leg.denied)
            {'ayah': m.ayah, 'token': m.token, 'kind': m.kind},
        ],
      });
    }
  }

  void _dismissMistake(_Leg leg, SavedMistake mistake) {
    void save() {
      _resaving = _resaving.then((_) async {
        if (leg.saved != null && _legs.contains(leg)) await _saveQuietly(leg);
      });
    }

    unawaited(_stopAyah());
    late final void Function() undo;
    setState(() {
      _openMistake = null;
      undo = leg.progress.dismiss(mistake);
    });
    leg.denied.add(mistake);
    save();
    showAppMessage(
      context,
      'أُزيل من أخطائك',
      done: true,
      action: 'تراجع',
      onAction: () {
        if (!mounted || !_legs.contains(leg) || !_finished) return;
        setState(undo);
        leg.denied.remove(mistake);
        save();
      },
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
    unawaited(
      _finish().whenComplete(TasmeeEngine.release).whenComplete(VoiceShare.send),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Back returns first to where the surah was chosen; during a session it
    // ends and leaves.
    canPop: (_finding == null || widget.recital != null) &&
        (_surah == null &&
                (!_choosing || widget.passage != null || widget.recital != null) ||
            _listening ||
            _busy ||
            (widget.passage != null || widget.recital != null) &&
                !(_finished && (_details || _openMistake != null))),
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (_finding != null) {
        unawaited(_stopFinding());
      } else if (_finished && _details) {
        _toggleDetails();
      } else if (_finished && _openMistake != null) {
        _closeMistake();
      } else if (_surah == null) {
        setState(_rest);
      } else {
        _pickSurah();
      }
    },
    child: _scaffold(context),
  );

  /// The same few choices for every recitation, wherever it is started from.
  Future<void> _openSettings() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => StatefulBuilder(
      builder: (context, refresh) {
        Future<void> save(void Function() change, List<String> keys, bool on) async {
          setState(change);
          refresh(() {});
          final prefs = await SharedPreferences.getInstance();
          for (final key in keys) {
            await prefs.setBool(key, on);
          }
        }

        const line = Divider(height: 1, indent: 16, endIndent: 16);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              children: [
                Text(
                  'إعدادات التسميع',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text('التوقف عند الخطأ'),
                  subtitle: Text(
                    _stopAtMistakes
                        ? 'يطلب إعادة الكلمة عند الخطأ أو الشك.'
                        : 'تكمل القراءة ويُسجَّل الخطأ.',
                  ),
                  value: _stopAtMistakes,
                  onChanged: (v) => save(
                    () => _stopAtMistakes = v,
                    const ['tasmee_stop_at_mistakes'],
                    v,
                  ),
                ),
                line,
                SwitchListTile(
                  title: const Text('التنبيه عند الخطأ'),
                  subtitle: const Text('جرس قصير واهتزاز.'),
                  value: _bell || _vibrate,
                  onChanged: (v) {
                    if (v) unawaited(ringMistakeBell());
                    unawaited(
                      save(
                        () => _bell = _vibrate = v,
                        const ['tasmee_bell', 'tasmee_haptic'],
                        v,
                      ),
                    );
                  },
                ),
                line,
                SwitchListTile(
                  title: const Text('فحص التجويد'),
                  subtitle: const Text('للحركات والمدود، ولا يغني عن المعلم.'),
                  value: _tajweed,
                  onChanged: (v) =>
                      save(() => _tajweed = v, const ['tasmee_tajweed'], v),
                ),
                if (VoiceShare.available) ...[
                  line,
                  ValueListenableBuilder(
                    valueListenable: VoiceShare.allowed,
                    builder: (context, on, _) => SwitchListTile(
                      title: const Text('إرسال تسجيلي لتحسين التسميع'),
                      subtitle: Text(
                        on
                            ? 'إيقافه يحذف ما أرسلته من قبل.'
                            : 'يُرسل تسجيل تسميعك إلينا بموافقتك.',
                      ),
                      value: on,
                      onChanged: (v) {
                        // Its message needs the page itself.
                        Navigator.pop(context);
                        unawaited(changeVoice(this.context, v));
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );

  /// Whether the Mushaf page of a session fills the screen.
  bool get _reciting => _listening && _finding == null && _progress != null;

  /// Whether the Mushaf itself does, from the first moment on.
  bool get _onMushaf =>
      _open &&
      (_finding != null ||
          _reciting ||
          _resting ||
          widget.recital != null && _opening);

  Widget _scaffold(BuildContext context) => Scaffold(
    appBar: _reciting || _onMushaf ? null : AppBar(
      title: Text(
        _finished && _legs.length > 3
            ? surahsCount(_legs.length)
            : _finished && _legs.length > 1
            ? [for (final leg in _ordered) leg.surah.name].join(' · ')
            : _finding == null && _surah != null
            ? _surah!.displayName
            : 'اختر سورة',
      ),
      actions: [
        if (_surah != null) ...[
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'إعدادات التسميع',
            onPressed: _busy ? null : _openSettings,
          ),
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'جلسات التسميع',
            onPressed: _busy ? null : _openHistory,
          ),
        ],
      ],
    ),
    body: FutureBuilder<TasmeeQuran>(
      future: _quran,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return const Center(child: Text('تعذر قراءة فهرس القرآن للتسميع.'));
        final quran = snapshot.data;
        if (_onMushaf) return _mushafView(quran);
        if (quran == null || _opening) return const QuietLoading();
        final enabled = !_busy && !_listening;
        if (_surah == null) {
          context.watch<RecitationsProvider>();
          return _SurahPicker(
            _surahsOf(quran),
            quran,
            _history,
            (surah) => _select(quran, surah),
          );
        }
        final progress = _progress;
        if (_listening && progress != null)
          return _sessionView(quran, progress);
        if (_finished && progress != null) return _result(quran);
        return _setup(quran, enabled);
      },
    ),
  );

  List<SurahModel> _surahsOf(TasmeeQuran quran) =>
      _recitations.surahs
          .where((surah) => quran.verseCount(surah.number) > 0)
          .toList()
        ..sort((a, b) => a.number.compareTo(b.number));

  Future<void> _openHistory() async {
    await _finish();
    final TasmeeQuran quran;
    try {
      quran = await _quran;
    } catch (_) {
      return; // The screen already says why.
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => _TasmeeHistory(quran)),
    );
    final prefs = await SharedPreferences.getInstance();
    _update(() => _readHistory(prefs));
  }

  /// The ayahs mistaken before, to choose one and recite it again.
  Future<void> _openWeak(TasmeeQuran quran) async {
    final surahs = {for (final s in _surahsOf(quran)) s.number: s};
    final weak = [
      for (final ref in _weak)
        if (surahs.containsKey(ref.surah) &&
            ref.ayah >= 1 &&
            ref.ayah <= quran.verseCount(ref.surah))
          ref,
    ];
    if (weak.isEmpty) {
      return _tell('لا أخطاء تراجعها. ما تخطئ فيه عند التسميع يظهر هنا.');
    }
    final picked = await showWeakAyahs(context, quran, weak, surahs);
    if (picked != null && mounted) {
      _select(quran, surahs[picked.surah]!, picked.ayah);
    }
  }

  Future<void> _openQuiz(TasmeeQuran quran) async {
    final review = await Navigator.of(context).push(
      MaterialPageRoute<WeakAyah>(
        builder: (_) =>
            TasmeeQuizScreen(quran: quran, history: _history, weak: _weak),
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _update(() => _readHistory(prefs));
    if (review == null) return;
    if (_surahOf(review.surah) case final surah?) {
      _select(quran, surah, review.ayah);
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

  Widget _result(TasmeeQuran quran) {
    final surah = _surah!;
    final legs = _ordered;
    final several = legs.length > 1;
    // The surah reached last, which the reader can go on with.
    final progress = _progress!;
    List<(_Leg, SavedMistake)> all(
      Map<String, SavedMistake> Function(TasmeeProgress) from,
      bool Function(String kind) which,
    ) => [
      for (final leg in legs)
        for (final m in from(leg.progress).values.toSet())
          if (which(m.kind)) (leg, m),
    ];
    final memorization = all((p) => p.errors, (kind) => !_isTajweed(kind));
    final tajweed = all((p) => p.errors, _isTajweed);
    final corrected = all((p) => p.corrected, (_) => true);
    final score = scoreOf(legs.map((leg) => leg.progress));
    final complete = legs.every((leg) => leg.progress.isComplete);
    final helped = legs.any((leg) => leg.helped);
    String place(_Leg leg, int ayah) =>
        several ? 'الآية $ayah من ${leg.surah.name}' : 'الآية $ayah';
    final (title, subtitle) = score == null
        ? ('لم تُتابَع أي كلمة', 'اقرأ بصوت واضح وقرّب الجهاز منك.')
        : memorization.isNotEmpty
        ? ('أحسنت، واصل', 'راجع المواضع التالية ثم أعد تسميعها.')
        : !complete && progress.reachedEnd
        ? ('أحسنت', 'بلغت آخر المقطع، وبقيت كلمات لم يسمعها التسميع بوضوح.')
        : !complete
        ? ('أحسنت، أكمل', 'لم يُرصد خطأ فيما تلوته، وبقي جزء من المقطع.')
        : (
            helped ? 'أحسنت' : 'ما شاء الله',
            'أتممت المقطع، ولم يُرصد خطأ في الحفظ.',
          );
    String ayahs(_Leg leg, Set<int> set) =>
        '${set.length == 1 ? 'الآية' : 'الآيات'} '
        '${(set.toList()..sort()).join('، ')}'
        '${several ? ' من ${leg.surah.name}' : ''}';
    final notes = [
      if (score != null)
        [
          'النسبة لدقة الكلمات المتابَعة',
          if (!complete) 'لا لإكمال المقطع',
          if (progress.tajweed) 'ولا تشمل ملاحظات التجويد',
        ].join('، '),
      if (legs.any((leg) => leg.assisted))
        'ظهرت لك الآيات أثناء الجلسة، فلا تُعد محفوظة غيبًا.',
      for (final leg in legs)
        if (!leg.assisted) ...[
          if (leg.hinted.isNotEmpty)
            'ظهرت لك الكلمة التالية في ${ayahs(leg, leg.hinted)}، فلا تُعد محفوظة غيبًا.',
          if (leg.replayed.isNotEmpty)
            'استمعت إلى ${ayahs(leg, leg.replayed)} أثناء الجلسة، فلا تُعد محفوظة غيبًا.',
        ],
    ];
    final reached = progress.currentAyah;
    final resume = !progress.reachedEnd && reached != null && reached <= _last
        ? reached
        : null;
    // Less than one ayah says nothing of how well it is known.
    final brief =
        score != null &&
        !complete &&
        memorization.isEmpty &&
        tajweed.isEmpty &&
        legs.every((leg) => leg.progress.cleanAyahs.isEmpty);
    // Going on from the first mistake ends where the chosen ayahs do, also
    // when that mistake was practised alone.
    final mistaken = switch (legs
        .where((leg) => leg.progress.mistakenAyahs.isNotEmpty)
        .firstOrNull) {
      final leg? => _onFrom(leg, leg.progress.mistakenAyahs.reduce(math.min)),
      null => null,
    };
    final onward = resume == null ? null : _onFrom(_leg!, resume);
    Widget row(_Leg leg, SavedMistake m, String state) {
      final surah = leg.surah;
      final id = (leg, m, state);
      final clip = _ayahTimes?.clipFor(surah, m.ayah);
      final playing = _playingAyah && _openMistake == id;
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TasmeeMistakeCard(
          mark: _MistakeMark(m.kind),
          verse: quran.verse(surah.number, m.ayah),
          token: m.token,
          start: switch (quran.basmalaTokens(surah.number, m.ayah)) {
            0 => 0,
            final basmala =>
              quran.verse(surah.number, m.ayah).tokens[basmala].start,
          },
          details: '${place(leg, m.ayah)} · ${_mistakeLabel(m.kind)} · $state',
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
              : () => _dismissMistake(leg, m),
        ),
      );
    }

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
    final busy = _busy;
    final followed = legs.fold(0, (sum, leg) => sum + leg.progress.followed);
    final total = legs.fold(0, (sum, leg) => sum + leg.progress.total);
    // Where nothing was followed there is no page to show.
    final pageable = legs.any((leg) => !leg.isEmpty);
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
        child: score == null || brief
            ? Icon(
                brief ? Icons.mic_none_rounded : Icons.mic_off,
                color: AppColors.softGold,
              )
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
              brief
                  ? 'قرأت ${wordsCount(followed)}'
                  : mistakeCountLabel(memorization.length),
              durationLabel(_seconds),
            ].join(' · '),
    );
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      children: [
        if (!pageable) ...[hero, const SizedBox(height: 10)],
        Row(
          children: [
            several
                ? TasmeeStat(value: '${legs.length}', label: 'السور')
                : TasmeeStat(value: '$_first–$_last', label: 'الآيات'),
            const SizedBox(width: 8),
            TasmeeStat(
              value: '$followed/$total',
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
        for (final (leg, m) in memorization) row(leg, m, 'للمراجعة'),
        if (progress.tajweed) ...[
          heading('ملاحظات التجويد: ${tajweed.length}'),
          for (final (leg, m) in tajweed) row(leg, m, 'للمراجعة'),
        ],
        if (corrected.isNotEmpty) ...[
          heading('صححتها أثناء التسميع: ${corrected.length}'),
          for (final (leg, m) in corrected) row(leg, m, 'صُحح'),
        ],
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            if (onward != null)
              TextButton.icon(
                icon: const Icon(Icons.mic_none_rounded),
                onPressed: busy
                    ? null
                    : () {
                        _range(onward, then: _queue, part: true);
                        _start(quran);
                      },
                label: Text('أكمل من ${place(_leg!, onward.first)}'),
              ),
            if (memorization.isNotEmpty && _queue.isEmpty)
              TextButton.icon(
                icon: const Icon(Icons.replay),
                label: const Text('مواضع الخطأ فقط'),
                onPressed: busy
                    ? null
                    : () {
                        final [first, ...rest] = [
                          for (final leg in legs)
                            for (final (from, to) in mistakeRanges(
                              leg.progress.mistakenAyahs,
                            ))
                              (surah: leg.surah, first: from, last: to),
                        ];
                        _range(first, then: rest, part: true);
                        _practice = true;
                        _start(quran);
                      },
              ),
            TextButton.icon(
              icon: const Icon(Icons.headphones),
              onPressed: surah.available && !busy ? _listen : null,
              label: const Text('استماع للسورة'),
            ),
            TextButton.icon(
              icon: const Icon(Icons.menu_book_outlined),
              onPressed: _choose,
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
          child: paged
              ? _resultPage(quran, row, mistaken ?? onward)
              : list,
        ),
        TasmeeActionBar(
          children: [
            _resultButtons(quran, mistaken: mistaken, resume: onward),
          ],
        ),
      ],
    );
  }

  /// From [ayah] of a surah in the result to where its recitation should end:
  /// with the ayahs chosen, though only a part of them was recited last. The
  /// places to review are still taken one by one.
  _Part _onFrom(_Leg leg, int ayah) => (
    surah: leg.surah,
    first: ayah,
    last: switch (_chosen) {
      final chosen?
          when _queue.isEmpty && chosen.surah.number == leg.surah.number =>
        math.max(chosen.last, leg.part.last),
      _ => leg.part.last,
    },
  );

  /// To go on from where it matters, or to begin the passage again.
  Widget _resultButtons(TasmeeQuran quran, {_Part? mistaken, _Part? resume}) {
    void recite(_Part to, {List<_Part> then = const []}) {
      _range(to, then: then, part: true);
      _start(quran);
    }

    void again() {
      // One of the places to review is repeated alone.
      if (_chosen case final chosen? when _queue.isEmpty) _range(chosen);
      _start(quran);
    }

    // Named where it is not the surah the reader sees.
    String of(_Part part) =>
        _legs.length > 1 || part.surah.number != _surah!.number
        ? ' من ${part.surah.name}'
        : '';
    final (String, VoidCallback)? main = switch ((_queue, mistaken, resume)) {
      ([final next, ...final rest], _, _) => (
        next.first == next.last
            ? 'الموضع التالي: الآية ${next.first}${of(next)}'
            : 'الموضع التالي: الآيات ${next.first}–${next.last}${of(next)}',
        () => recite(next, then: rest),
      ),
      (_, final from?, _) => ('من عند الخطأ', () => recite(from)),
      (_, _, final from?) => (
        'أكمل من الآية ${from.first}${of(from)}',
        () => recite(from),
      ),
      _ => null,
    };
    Widget label(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text));
    if (main == null) {
      return FilledButton(
        style: tasmeePrimaryStyle,
        onPressed: _busy ? null : again,
        child: const Text('إعادة التسميع'),
      );
    }
    final padding = WidgetStateProperty.all<EdgeInsetsGeometry>(
      const EdgeInsets.symmetric(horizontal: 12),
    );
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            style: tasmeePrimaryStyle.copyWith(padding: padding),
            icon: Icon(
              _queue.isEmpty
                  ? Icons.mic_none_rounded
                  : Icons.navigate_next_rounded,
            ),
            label: label(main.$1),
            onPressed: _busy ? null : main.$2,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            style: tasmeeSecondaryStyle.copyWith(padding: padding),
            icon: const Icon(Icons.replay),
            label: label(_queue.isEmpty ? 'من جديد' : 'إعادة هذا الموضع'),
            onPressed: _busy ? null : again,
          ),
        ),
      ],
    );
  }

  /// The result on the Mushaf pages: each place to review is coloured, and
  /// touching it opens the same card as in the list.
  Widget _resultPage(
    TasmeeQuran quran,
    Widget Function(_Leg, SavedMistake, String) card,
    _Part? from,
  ) {
    // The ayah to go on from, to be heard before it is recited.
    final clip = from == null
        ? null
        : _ayahTimes?.clipFor(from.surah, from.first);
    const hearing = 'next';
    final heard = _playingAyah && _openMistake == hearing;
    final text = Theme.of(context).textTheme;
    final colors = _reviewColors;
    final places = <(int, int, int), (_Leg, SavedMistake, String)>{};
    // A memorization mistake wins over a tajweed note on the same word.
    for (final note in const [false, true]) {
      for (final leg in _legs) {
        for (final MapEntry(key: id, value: m) in leg.progress.errors.entries) {
          if (_isTajweed(m.kind) != note) continue;
          for (final ref in {
            (ayah: m.ayah, token: m.token),
            ...leg.progress.skippedWords(id),
          }) {
            places.putIfAbsent((
              leg.surah.number,
              ref.ayah,
              ref.token,
            ), () => (leg, m, 'للمراجعة'));
          }
        }
      }
    }
    final certain = places.values.any((place) => !_isTajweed(place.$2.kind));
    final unsure = places.values.any((place) => _isTajweed(place.$2.kind))
        ? 'تجويد'
        : '';
    final past = _legs.any((leg) => leg.past.isNotEmpty);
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
                if (certain || unsure.isNotEmpty || past)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      spacing: 16,
                      children: [
                        if (certain) sample(dots(colors.red), 'خطأ'),
                        if (unsure.isNotEmpty)
                          sample(dots(colors.gold), unsure),
                        if (past)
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
                    _looks(quran, result: true),
                    pages: _resultPages,
                    sheets: _resultSheets,
                    onWord: (word) {
                      if (!_inRange(word.surah, word.ayah)) return;
                      final verse = quran.verse(word.surah, word.ayah);
                      final place =
                          places[(
                            word.surah,
                            word.ayah,
                            _tokenOf(verse, word.word),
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
                    (clip == null || box.maxHeight > 480))
                  Text(
                    'اضغط على الكلمة الملوّنة لتفتح الآية',
                    style: text.bodySmall,
                  ),
                if (clip != null)
                  TextButton.icon(
                    style: _statusButton,
                    icon: Icon(
                      heard ? Icons.stop_rounded : Icons.headphones_rounded,
                    ),
                    onPressed: _busy
                        ? null
                        : () => heard
                              ? _stopAyah()
                              : _playAyah(hearing, clip, from!.surah),
                    label: Text(heard ? 'إيقاف' : 'استمع للآية ${from!.first}'),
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
                              card(open.$1, open.$2, open.$3),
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
    if (progress.held ?? progress.coming case final word?) return word;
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

  _Leg? _legOf(int surah, int ayah) =>
      _legs.where((leg) => leg.has(surah, ayah)).firstOrNull;

  bool _inRange(int surah, int ayah) =>
      _onMushaf ||
      _legOf(surah, ayah) != null ||
      _upcoming?.surah.number == surah;

  /// Whether the page is a dark one: the reader's own in the Mushaf, that of
  /// the app elsewhere.
  bool get _dark => _onMushaf
      ? normalizeMushafAppearance(_appearance) == MushafAppearance.emerald
      : Theme.of(context).brightness == Brightness.dark;

  MushafPageColors get _pageColors => MushafPageColors.of(
    _onMushaf
        ? _appearance
        : _dark
        ? MushafAppearance.emerald
        : MushafAppearance.daytime,
  );

  ({Color red, Color gold, Color green, Color past}) get _reviewColors {
    final here = Theme.of(context);
    final theme = _dark == (here.brightness == Brightness.dark)
        ? here
        : _dark
        ? AppTheme.dark
        : AppTheme.light;
    return _dark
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
    TasmeeQuran quran, {
    bool result = false,
  }) {
    final looks = {
      for (final leg in _legs)
        leg.surah.number: _legLooks(quran, leg, result: result),
    };
    return (word) {
      if (looks[word.surah] case final look?
          when _legOf(word.surah, word.ayah) != null) {
        return look(word);
      }
      final next = _upcoming?.surah.number == word.surah;
      final prompted =
          next && _upcomingShown && word.ayah == 1 && word.word == 1;
      return (
        visible: prompted || (next || _onMushaf) && _assist,
        tone: prompted ? _promptTone : null,
        ink: prompted ? _reviewColors.green : null,
        mark: null,
      );
    };
  }

  static final _promptTone = AppColors.emerald.withValues(alpha: .16);

  TasmeeLook Function(TasmeeWord) _legLooks(
    TasmeeQuran quran,
    _Leg leg, {
    required bool result,
  }) {
    final surah = leg.surah.number;
    final progress = leg.progress;
    final live = !result && leg == _leg;
    final colors = _reviewColors;
    // True for a memorization mistake, which wins when a word also has a
    // tajweed note.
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
    return (word) {
      final ref = (
        ayah: word.ayah,
        token: _tokenOf(quran.verse(surah, word.ayah), word.word),
      );
      final recited = result
          ? progress.revealed.contains(ref)
          : progress.shows(ref);
      final prompted = live && _hint == ref && !recited;
      final current = live && ref == progress.place;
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
            ? _promptTone
            : visible && leg.past.contains(ref)
            ? colors.past
            : current && _onMushaf
            ? _promptTone
            : null,
        ink: mark ?? (current || prompted ? colors.green : null),
        mark: mark,
      );
    };
  }

  /// Reads out what the page shows, and which words need review.
  String _describe(
    TasmeeQuran quran,
    TasmeePage page,
    TasmeeLook Function(TasmeeWord) look,
  ) {
    final marked = {
      for (final leg in _legs)
        for (final m in leg.progress.errors.values)
          (leg.surah.number, m.ayah, m.token),
    };
    final ayahs = <(int, int), List<String>>{};
    for (final row in page.rows) {
      if (row is! TasmeeLineRow) continue;
      for (final word in row.words) {
        if (!_inRange(word.surah, word.ayah)) continue;
        final verse = quran.verse(word.surah, word.ayah);
        final token = _tokenOf(verse, word.word);
        (ayahs[(word.surah, word.ayah)] ??= []).add(
          (look(word).visible ? verse.tokens[token].group(0)! : 'كلمة مخفية') +
              (marked.contains((word.surah, word.ayah, token))
                  ? ' تحتاج مراجعة'
                  : ''),
        );
      }
    }
    return [
      'الصفحة ${page.number}',
      for (final MapEntry(key: (_, ayah), value: words) in ayahs.entries)
        words.every((word) => word == 'كلمة مخفية')
            ? 'الآية $ayah مخفية'
            : 'الآية $ayah: ${words.join(' ')}',
    ].join('، ');
  }

  /// The place reached, with the word counted as the page counts it.
  (int, int, int)? _currentWord(TasmeeQuran quran, TasmeeProgress progress) {
    final at = _nextWord(quran, progress);
    if (at == null) {
      final next = _following?.surah.number;
      return next == null ? null : (next, 1, 1);
    }
    final mapping = quran.verse(_surah!.number, at.ayah).mapping;
    final word = mapping == null ? at.token : mapping.indexOf(at.token);
    return (_surah!.number, at.ayah, word + 1);
  }

  static final _statusButton = TextButton.styleFrom(
    minimumSize: const Size(0, 34),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  /// The pages the reader may be at: a word at the foot of one page is
  /// followed by the first of the next.
  Set<int> _placePages(TasmeeQuran quran, TasmeeProgress progress) => {
    _placePage,
    if (_nextWord(quran, progress) case final next?)
      tasmeePageOf(_surah!.number, next.ayah),
    if (_following case final next?) tasmeePageOf(next.surah.number, 1),
  };

  static String _strayedNote(int ayah) =>
      'ذهبت إلى آية أخرى، ارجع إلى الآية ${arabicDigits(ayah)}';

  /// What the session has to say, beside the page's number.
  Widget _note(TasmeeQuran quran, TasmeeProgress progress) {
    // Those of the whole session, as its result will count them.
    final alerted = _alerted;
    final alert = alerted?.progress.lastAlert;
    final colors = _reviewColors;
    final mistakes = _mistakeCount;
    if (_hearing case final ayah?) {
      return TasmeeNote('تستمع إلى الآية $ayah', color: colors.green);
    }
    if (_unheard) {
      return TasmeeNote(
        'لا أسمعك',
        color: colors.red,
        action: 'أعد الاتصال',
        onAction: _busy ? null : () => _reconnect(quran),
      );
    }
    if (progress.held != null) {
      return TasmeeNote(
        'أعد الكلمة',
        color: colors.red,
        action: 'تخطَّ',
        onAction: _busy ? null : () => _skipMistake(progress),
      );
    }
    if (progress.strayed case final strayed?) {
      return TasmeeNote(_strayedNote(strayed.ayah), color: colors.red);
    }
    final places = _placePages(quran, progress);
    if (_turning == 0 &&
        _stopping == null &&
        !places.contains(_seenPage ?? places.first)) {
      return TasmeeNote.back(onAction: () => _openPage(places.last));
    }
    if (_found case final ayah?) {
      return TasmeeNote(
        'وجدنا موضعك: الآية $ayah',
        icon: Icons.place_outlined,
        color: colors.green,
      );
    }
    if (_sayAgain case final ayah?) {
      return TasmeeNote('أعد الآية $ayah ثم أكمل', color: colors.green);
    }
    if (_following case final next?) {
      return TasmeeNote(
        'أكمل سورة ${next.surah.name}',
        color: colors.green,
        onTap: () => _openPage(tasmeePageOf(next.surah.number, 1)),
      );
    }
    if (progress.followed == 0 && alert == null && !_leg!.found) {
      return const SizedBox();
    }
    if (progress.isComplete && alert == null) {
      return TasmeeNote('أتممت المقطع', color: colors.green);
    }
    // A word is judged after the next one, when the page may have turned: a
    // touch goes back to the last place alerted.
    return TasmeeNote(
      mistakeCountLabel(mistakes),
      icon: mistakes > 0 ? Icons.error_outline : Icons.check_circle_outline,
      color: mistakes > 0 ? colors.red : colors.green,
      hint: alert == null
          ? null
          : 'آخرها الآية ${alert.ayah}، ${_mistakeLabel(alert.kind)}',
      onTap: alert == null
          ? null
          : () => _openPage(tasmeePageOf(alerted!.surah.number, alert.ayah)),
    );
  }

  /// The Mushaf pages of the passage, as the session and its result show them.
  Widget _mushaf(
    TasmeeQuran? quran,
    TasmeeLook Function(TasmeeWord) look, {
    required PageController pages,
    required List<int> sheets,
    (int, int, int)? current,
    ValueChanged<TasmeeWord>? onWord,
    void Function(int surah, int ayah)? onAyah,
    ValueChanged<int>? onPage,
  }) {
    // The bar of the session names the page itself.
    final session = onPage != null;
    final colors = _pageColors;
    return PageView.builder(
      key: ValueKey(pages),
      controller: pages,
      allowImplicitScrolling: true,
      onPageChanged: (index) => onPage?.call(sheets[index]),
      physics: _onMushaf ? const MushafPagePhysics() : null,
      itemCount: sheets.length,
      itemBuilder: (_, index) {
        final standIn = session && _standIn?.index == index ? _standIn : null;
        final number = standIn?.page ?? sheets[index];
        return Column(
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: session ? 0 : 14),
                child: TasmeePageView(
                  key: ValueKey(number),
                  colors: colors,
                  number: number,
                  look: look,
                  inRange: _inRange,
                  current: current,
                  onWord: onWord,
                  onAyah: onAyah,
                  semanticLabel: (page) => quran == null
                      ? 'الصفحة ${page.number}'
                      : _describe(quran, page, look),
                  fallback: (_) => ListView(
                    padding: const EdgeInsets.all(6),
                    children: [
                      for (final leg in _ordered)
                        for (
                          var ayah = leg.part.first;
                          ayah <= leg.part.last;
                          ayah++
                        )
                          if (tasmeePageOf(leg.surah.number, ayah) == number)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _verse(
                                quran!,
                                ayah,
                                leg: leg,
                                large: true,
                              ),
                            ),
                    ],
                  ),
                ),
              ),
            ),
            if (!session)
              ExcludeSemantics(
                child: Text(
                  arabicDigits(number),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: AppFonts.sacred,
                    fontSize: 19,
                    height: 1.4,
                    color: colors.ink,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// The whole Mushaf, from the moment the reader is to begin.
  Widget _mushafView(TasmeeQuran? quran) {
    final progress = _finding == null ? _progress : null;
    final seen = _seenPage ?? _placePage;
    final ranges = fullMushafCatalog.page(seen)!.ranges;
    final name = ranges
        .firstWhere(
          (range) => range.surah == _surah?.number,
          orElse: () => ranges.first,
        )
        .name;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: TasmeeOnMushaf(
        colors: _pageColors,
        heading: 'سورة $name · صفحة ${arabicDigits(seen)}',
        arrived: progress == null || _found == null
            ? null
            : 'سورة ${_surah!.name} · الآية ${arabicDigits(_found!)}',
        page: _mushaf(
          quran,
          quran == null || progress == null
              ? (_) => (
                  visible: _assist || _resting,
                  tone: null,
                  ink: null,
                  mark: null,
                )
              : _looks(quran),
          pages: _pages,
          sheets: _sheets,
          current: quran == null || progress == null
              ? null
              : _currentWord(quran, progress),
          onAyah: quran == null || progress == null
              ? null
              : (surah, ayah) => _touchAyah(quran, surah, ayah),
          onPage: _seePage,
        ),
        strip: _resting
            ? TasmeeStart(onTap: quran == null ? null : () => _find(quran))
            : quran == null || progress == null
            ? _findingStrip()
            : _recitalStrip(quran, progress),
        onSettings: _resting ? _openSettings : null,
        choices: !_resting
            ? null
            : [
                (
                  icon: Icons.menu_book_rounded,
                  label: 'اختر سورة',
                  tip: 'اختر سورة أو آيات منها',
                  gold: false,
                  onTap: quran == null ? null : _choose,
                ),
                (
                  icon: Icons.quiz_outlined,
                  label: 'اختبرني',
                  tip: 'أسئلة من حفظك',
                  gold: false,
                  onTap: quran == null ? null : () => _openQuiz(quran),
                ),
                (
                  icon: Icons.replay_rounded,
                  label: 'أخطاؤك',
                  tip: 'مواضع تحتاج مراجعة',
                  gold: true,
                  onTap: quran == null ? null : () => _openWeak(quran),
                ),
                (
                  icon: Icons.history_rounded,
                  label: 'جلساتك',
                  tip: 'جلسات التسميع',
                  gold: true,
                  onTap: _openHistory,
                ),
              ],
      ),
    );
  }

  void _toggleAyahs() => setState(() {
    _assist = !_assist;
    _leg?.assisted |= _assist;
  });

  Widget _strip({
    required String text,
    required VoidCallback? onStop,
    Color? textColor,
    VoidCallback? onText,
    String? detail,
    String? mistakes,
    VoidCallback? onMistakes,
    (String, VoidCallback?)? action,
  }) => TasmeeStrip(
    dark: _dark,
    text: text,
    textColor: textColor,
    onText: onText,
    detail: detail,
    since: _startedAt,
    mistakes: mistakes,
    onMistakes: onMistakes,
    onStop: onStop,
    action: action?.$1 ?? (_assist ? 'أخفِ الآيات' : 'أظهر الآيات'),
    actionIcon: action != null
        ? null
        : _assist
        ? Icons.visibility_off_outlined
        : Icons.visibility_outlined,
    onAction: action == null ? _toggleAyahs : action.$2,
  );

  Widget _findingStrip() {
    final download = TasmeeEngine.download.value;
    final loading = !TasmeeEngine.isLoaded && !_modelReady;
    return _strip(
      text: _listening
          ? 'اقرأ من أي آية'
          : loading && _starting != null
          ? 'يُنزَّل نموذج التسميع'
          : 'لحظة ثم اقرأ',
      detail: _listening
          ? _unheard
                ? 'لا أسمع قراءة الآن'
                : _unclear
                ? 'أكمل القراءة، لم يتضح الموضع بعد'
                : 'نبحث عن موضعك…'
          : loading && _starting != null
          ? download != null && download.total > 0
                ? 'مرة واحدة فقط · ${(download.fraction.clamp(0.0, 1.0) * 100).round()}%'
                : 'مرة واحدة فقط، نحو 34 ميجابايت'
          : 'نجهّز الميكروفون',
      onStop: _stopping != null
          ? null
          : widget.recital != null || _starting != null
          ? _stopFinding
          : _finish,
    );
  }

  Widget _recitalStrip(TasmeeQuran quran, TasmeeProgress progress) {
    final note = _note(quran, progress);
    final asks = note is TasmeeNote && note.action != null ? note : null;
    final strayed = asks == null ? progress.strayed : null;
    final next = asks == null && strayed == null ? _following : null;
    final alerted = _alerted;
    final alert = alerted?.progress.lastAlert;
    final mistakes = _mistakeCount;
    return _strip(
      text:
          asks?.text ??
          (strayed != null
              ? _strayedNote(strayed.ayah)
              : next != null
              ? 'أكمل سورة ${next.surah.name}'
              : progress.followed == 0 && alert == null && !_leg!.found
              ? 'اقرأ من الآية ${arabicDigits(_leg!.part.first)}'
              : _assist
              ? 'يتابع قراءتك'
              : 'تظهر كلما قرأت'),
      textColor: strayed != null ? _reviewColors.red : asks?.color,
      onText: next == null
          ? null
          : () => _openPage(tasmeePageOf(next.surah.number, 1)),
      mistakes: mistakes == 0 ? null : mistakeCountLabel(mistakes),
      // A word is judged after the next one, when the page may have turned: a
      // touch goes back to the last place alerted.
      onMistakes: alert == null
          ? null
          : () => _openPage(tasmeePageOf(alerted!.surah.number, alert.ayah)),
      action: asks == null ? null : (asks.action!, asks.onAction),
      onStop: _stopping != null || _busy && _hearing == null ? null : _finish,
    );
  }

  /// The surah of the last mistake told, and all those of the session.
  _Leg? get _alerted =>
      _legs.where((leg) => leg.progress.lastAlert != null).lastOrNull;

  int get _mistakeCount => _legs.fold(
    0,
    (sum, leg) =>
        sum +
        leg.progress.errors.values
            .where((m) => !_isTajweed(m.kind))
            .toSet()
            .length,
  );

  Widget _sessionView(TasmeeQuran quran, TasmeeProgress progress) {
    final surah = _surah!;
    final page = _seenPage ?? _sheets.first, at = _sheets.indexOf(page);
    // Pages turned back may be those of a surah recited before this one.
    final named = [?_upcoming, for (final leg in _legs) leg.part]
        .where((part) => _pagesOf([part]).contains(page))
        .lastOrNull
        ?.surah ?? surah;
    final begins =
        !_leg!.found &&
        progress.followed == 0 &&
        progress.lastAlert == null &&
        _hearing == null &&
        _found == null &&
        _sayAgain == null &&
        !_unheard;
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: _pageColors.paper,
        child: Column(
          children: [
            // The safe area leaves room below the island, which a page needs not.
            SizedBox(height: ios && top >= 44 ? top - 10 : top),
            Expanded(
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  _mushaf(
                    quran,
                    _looks(quran),
                    pages: _pages,
                    sheets: _sheets,
                    current: _currentWord(quran, progress),
                    onAyah: (surah, ayah) => _touchAyah(quran, surah, ayah),
                    onPage: _seePage,
                  ),
                  // Nothing below the reader's place shows yet, so it hides none.
                  if (begins)
                    IgnorePointer(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: TasmeeChip(
                            children: [
                              Text(
                                'اقرأ من الآية $_first، أو المس آية أخرى',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            TasmeeSessionBar(
              title: '${named.name} ${arabicDigits(page)}',
              onPrevious: at > 0 ? () => _openPage(_sheets[at - 1]) : null,
              onNext: at < _sheets.length - 1
                  ? () => _openPage(_sheets[at + 1])
                  : null,
              note: _note(quran, progress),
              score: scoreOf(_legs.map((leg) => leg.progress)),
              words: _legs.fold(
                0,
                (sum, leg) => sum + leg.progress.revealed.length,
              ),
              hearing: _hearing != null,
              since: _startedAt,
              color: _reviewColors.green,
              before: [
                TasmeeControl(
                  slim: true,
                  flex: 5,
                  icon: _assist
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  label: _assist ? 'إخفاء' : 'إظهار',
                  onPressed: () => setState(() {
                    _assist = !_assist;
                    _leg!.assisted |= _assist;
                  }),
                ),
                TasmeeControl(
                  slim: true,
                  flex: 7,
                  icon: Icons.lightbulb_outline,
                  label: 'الكلمة التالية',
                  onPressed: _hearing != null
                      ? null
                      : () => _showNextWord(quran, progress),
                ),
              ],
              after: [
                if (_hearing != null)
                  TasmeeControl(
                    slim: true,
                    flex: 6,
                    icon: Icons.pause_rounded,
                    label: 'إيقاف',
                    onPressed: _hush,
                  )
                else
                  TasmeeControl(
                    slim: true,
                    flex: 6,
                    icon: Icons.headphones,
                    label: 'استماع',
                    onPressed: !_busy && surah.available
                        ? () => _hear(quran, progress)
                        : null,
                  ),
                TasmeeControl(
                  slim: true,
                  flex: 6,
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
      ),
    );
  }

  void _showNextWord(TasmeeQuran quran, TasmeeProgress progress) {
    final next = _nextWord(quran, progress);
    if (next == null) {
      final following = _following;
      if (following == null) return;
      setState(() => _upcomingShown = true);
      unawaited(_openPage(tasmeePageOf(following.surah.number, 1)));
      return;
    }
    setState(() {
      _hint = next;
      _leg!.hinted.add(next.ayah);
    });
    unawaited(_openPage(tasmeePageOf(_surah!.number, next.ayah)));
  }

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
        onTap: enabled ? _choose : null,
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
                  fontSize: AppText.row,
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
                      onSelected: () =>
                          _range((surah: surah, first: 1, last: count)),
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
                    VoiceShare.allowed.value
                        ? 'يُنزَّل نموذج التسميع مرة واحدة (نحو 34 ميجابايت).'
                        : 'يُنزَّل نموذج التسميع مرة واحدة (نحو 34 ميجابايت)، وصوتك يبقى على جهازك.',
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
        onPressed: _stopping != null ? null : _finish,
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

  Widget _verse(TasmeeQuran quran, int ayah, {_Leg? leg, bool large = false}) {
    final surah = (leg?.surah ?? _surah!).number;
    final progress = leg?.progress ?? _progress;
    final verse = quran.verse(surah, ayah);
    final basmala = quran.basmalaTokens(surah, ayah);
    final start = basmala == 0 ? 0 : verse.tokens[basmala].start;
    final errors =
        progress?.errors.values
            .where((value) => value.ayah == ayah)
            .toList() ??
        [];
    final scheme = Theme.of(context).colorScheme;
    final spans = <InlineSpan>[];
    if (_assist && errors.isEmpty) {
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
            ? null
            : kinds.every(_isTajweed)
            ? AppColors.goldAccent
            : scheme.errorContainer;
        // A mistake marks the place without showing a word not yet recited.
        // Al-Fatihah's basmala is shown like that of the other surahs.
        final visible =
            _assist ||
            surah == 1 && ayah == 1 ||
            index < (verse.mapping?.firstOrNull ?? 0) ||
            progress == _progress && _hint == (ayah: ayah, token: index) ||
            progress?.revealed.contains((ayah: ayah, token: index)) == true;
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
                backgroundColor: mark,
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
                fontFamily: AppFonts.sacred,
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
              fontFamily: AppFonts.sacred,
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

  /// Opens other ayahs to recite. They may be a [part] of those chosen, which
  /// are then kept for «من جديد».
  void _range(_Part to, {List<_Part> then = const [], bool part = false}) =>
      setState(() {
        _chosen = part
            ? _chosen ?? (surah: _surah!, first: _first, last: _last)
            : null;
        if (!part) _practice = false;
        _surah = to.surah;
        _first = to.first;
        _last = to.last;
        _queue = then;
        _legs.clear();
        _finished = false;
      });

  Future<void> _pickRange(int count) async {
    final result = await showDialog<(int, int)>(
      context: context,
      builder: (_) => _RangeDialog(_first, _last, count),
    );
    if (mounted && result != null) {
      _range((surah: _surah!, first: result.$1, last: result.$2));
    }
  }
}

bool _isTajweed(String kind) => pronunciationLabels.containsKey(kind);

class _MistakeMark extends StatelessWidget {
  const _MistakeMark(this.kind);
  final String kind;
  @override
  Widget build(BuildContext context) => Icon(
    _isTajweed(kind)
        ? Icons.graphic_eq
        : Icons.error_outline,
    color: _isTajweed(kind)
        ? AppColors.goldAccent
        : Theme.of(context).colorScheme.error,
    semanticLabel: _isTajweed(kind)
        ? 'ملاحظة تجويد'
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
  Widget build(BuildContext context) => AppDialog(icon: Icons.format_list_numbered_rounded,
    title: 'نطاق الآيات',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          initialValue: '$_first',
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'من الآية'),
          onChanged: (value) => _first = int.tryParse(_digits(value)) ?? 0,
        ),
        const SizedBox(height: 10),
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

/// Asks which of the ayahs mistaken before to recite again.
Future<WeakAyah?> showWeakAyahs(
  BuildContext context,
  TasmeeQuran quran,
  List<WeakAyah> weak,
  Map<int, SurahModel> surahs,
) => showModalBottomSheet<WeakAyah>(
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
          for (final ref in weak)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: StarNumberBadge(number: ref.ayah, size: 38),
                  title: Text(
                    '${surahs[ref.surah]!.displayName} · الآية ${ref.ayah}',
                  ),
                  subtitle: Text(
                    ayahText(quran, ref.surah, ref.ayah),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppFonts.sacred,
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

class _SurahPicker extends StatefulWidget {
  const _SurahPicker(this.surahs, this.quran, this.history, this.select);
  final void Function(SurahModel surah) select;
  final List<SurahModel> surahs;
  final TasmeeQuran quran;
  final List<String> history;
  @override
  State<_SurahPicker> createState() => _SurahPickerState();
}

class _SurahPickerState extends State<_SurahPicker> {
  String _query = '';
  late Map<int, DateTime> _dates = lastSessions(widget.history);

  @override
  void didUpdateWidget(_SurahPicker old) {
    super.didUpdateWidget(old);
    if (old.history != widget.history) _dates = lastSessions(widget.history);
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
    final small = theme.textTheme.bodyMedium?.copyWith(
      fontSize: AppText.small,
    );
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
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      final last = _dates[row.number];
                      return JoinedRow(
                        index: index,
                        count: rows.length,
                        child: ListTile(
                          minTileHeight: 54,
                          minVerticalPadding: 2,
                          contentPadding: const EdgeInsetsDirectional.fromSTEB(
                            12, 0, 14, 0,
                          ),
                          leading: StarNumberBadge(
                            number: row.number,
                            size: 38,
                            numberFontSize: 14,
                          ),
                          title: Text(
                            'سورة ${row.displayName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: AppText.card,
                              height: 1.5,
                            ),
                          ),
                          subtitle: last == null
                              ? null
                              : Text(
                                  'آخر تسميع ${arabicDayMonth(last)}',
                                  style: small,
                                ),
                          trailing: Text(
                            ayahCountLabel(widget.quran.verseCount(row.number)),
                            style: small,
                          ),
                          onTap: () => widget.select(row),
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
                        (notes, ''),
                        (corrected, ' · صُحح'),
                      ])
                        for (final error in list)
                          ListTile(
                            leading: _MistakeMark(error.kind),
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
