import '../../../core/theme/app_theme.dart';
import '../data/mushaf_marker_geometry.dart';
import '../data/mushaf_ayah_geometry.dart';
import '../data/mushaf_review_marks.dart';
import 'mushaf_review_overlay.dart';
import 'mushaf_ayah_overlay.dart';
import 'mushaf_marker_preview.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'mushaf_remote_page.dart';
import '../data/mushaf_remote_store.dart';
import '../data/mushaf_remote_appearance_store.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mushaf_vector_view/mushaf_vector_view.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/mushaf_appearance.dart';
import '../data/mushaf_marks.dart';
import '../data/mushaf_side_marks.dart';
import '../hifz/hifz_card.dart';
import '../hifz/hifz_setup_sheet.dart';
import '../../../widgets/text_size_choice.dart';
import '../data/mushaf_books.dart';
import 'mushaf_ayah_bar.dart';
import 'mushaf_card.dart';
import 'mushaf_meaning_overlay.dart';
import 'mushaf_tafsir_sheet.dart';
import 'mushaf_marks_sheet.dart';
import 'mushaf_appearance_picker.dart';
import '../data/mushaf_trial_index.dart';
import '../data/mushaf_catalog.dart';
import '../data/mushaf_verse_search.dart';
import '../data/mushaf_lines.dart';
import '../data/mushaf_tajweed.dart';
import '../data/mushaf_safe_fit_bounds.dart';
import 'mushaf_trial_index_sheet.dart';
import 'mushaf_audio_controls.dart';
import '../../tasmee/tasmee_strip.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/hifz_repeat.dart';
import '../../../providers/player_provider.dart';
import '../../../widgets/app_layout.dart';

typedef Qcf4PageBuilder = Widget Function(BuildContext context, int page);

class ProfessionalMushafScreen extends StatefulWidget {
  const ProfessionalMushafScreen({
    super.key,
    this.onExit,
    this.pageBuilder,
    this.preferencesLoader,
    this.onListen,
    this.onRepeat,
    this.onRecite,
    this.onRecitePage,
    this.catalog,
    this.onConfirmRead,
    this.onConfirmPartialRead,
    this.onReadingSessionChanged,
    this.initialKhatmaRangeStart,
    this.initialKhatmaPage,
    this.verseLoader,
    this.initialIndexTarget,
    this.reviewGeometryLoader,
    this.reviewMarkerForPage,
    this.booksLoader,
  });

  final MushafIndexTarget? initialIndexTarget;
  @visibleForTesting
  final Future<MushafReviewPageGeometry?> Function(int page)? reviewGeometryLoader;
  @visibleForTesting
  final MushafMarkerPage? Function(int page)? reviewMarkerForPage;
  @visibleForTesting
  final Future<MushafBooks> Function()? booksLoader;

  final MushafCatalog? catalog;
  final Future<String> Function(int first, int last)? onConfirmRead;

  final Future<String> Function(
    int first,
    int last,
    int current,
  )? onConfirmPartialRead;

  final Future<void> Function(int first, int current)?
      onReadingSessionChanged;

  final int? initialKhatmaRangeStart;
  final int? initialKhatmaPage;

  @visibleForTesting
  final Future<MushafVerseSearchIndex> Function(MushafCatalog)? verseLoader;
  final VoidCallback? onExit;
  @visibleForTesting
  final Qcf4PageBuilder? pageBuilder;
  @visibleForTesting
  final Future<SharedPreferences> Function()? preferencesLoader;
  final Future<String?> Function(int surahNumber)? onListen;

  /// Starts repeating a range of ayahs. Returns a message for the reader.
  final Future<String?> Function(HifzPlan plan)? onRepeat;

  /// Opens Tasmee for these ayahs, and comes back to the page.
  final void Function(int surah, int first, int last)? onRecite;

  /// Follows the reader on the page itself, and returns once they are done.
  final Future<void> Function(RecitalInMushaf recital)? onRecitePage;

  @override
  State<ProfessionalMushafScreen> createState() =>
      _ProfessionalMushafScreenState();
}

class _ProfessionalMushafScreenState extends State<ProfessionalMushafScreen> with WidgetsBindingObserver {
  final PageController _pages = PageController();
  final ScrollController _vertical = ScrollController();
  Rect _fitBounds(int page) => mushafSafeFitBounds[page]!;
  MushafCatalog get _catalog => widget.catalog ?? trialCatalog;
  int get _pageCount => _catalog.pages.length;
  bool get _fullEdition => _pageCount > 4;
  MushafPageEntry _entry(int page) => _catalog.page(page)!;
  int _page = 1;
  MushafIndexTarget? _selectedVerseTarget;

  bool _validVerseTarget(MushafIndexTarget? target) {
    if (target == null ||
        target.surah == null ||
        target.verse == null) {
      return false;
    }

    final entry = _catalog.page(target.page);
    if (entry == null) return false;

    return entry.ranges.any(
      (range) => range.surah == target.surah &&
          target.verse! >= range.firstVerse &&
          target.verse! <= range.lastVerse,
    );
  }

  String get _readingHeading {
    final target = _selectedVerseTarget;
    final entry = _entry(_page);

    if (target != null &&
        target.page == _page &&
        _validVerseTarget(target)) {
      final range = entry.ranges.firstWhere(
        (item) => item.surah == target.surah,
      );

      return '${range.name} · صفحة $_page · الآية ${target.verse}';
    }

    return '${entry.ranges.first.name} · صفحة $_page';
  }

  void _openIndexTarget(MushafIndexTarget target) {
    if (_confirmingRead || _catalog.page(target.page) == null) return;

    _changePage(target.page, discontinuous: true);
    _jumpTo(target.page);

    if (!mounted) return;

    setState(() {
      _selectedVerseTarget =
          target.page == _page && _validVerseTarget(target)
              ? target
              : null;
    });
    _scheduleSave();
  }

 Map<MushafMark, MushafIndexTarget> _marks = const {};

  /// The ayah being repeated, and its page.
  PlayerProvider? _hifzPlayer;
  MushafIndexTarget? _hifzTarget;

  /// Set when a range is chosen here, so that the reader is taken to it.
  bool _openHifzPage = false;
  bool _bookmarkBusy = false;
  bool _confirmingRead = false;
  int? _khatmaRangeStart;
  bool _khatmaSessionDirty = false;
  int _khatmaSaveRevision = 0;
  Timer? _saveTimer;
  SharedPreferences? _preferences;
  bool _restoringOffset = false;
  double? _landscapeOffsetPerWidth;
  double _pageWidth = 1;
  double _viewportHeight = 0;
  double _toolbarHeight = 0;
  final GlobalKey _toolbarKey = GlobalKey();
  bool _showControls = true;
  MushafAppearance _appearance = MushafAppearance.daytime;
  bool _appearanceChanged = false;
  bool _tajweed = false;

  /// Whether the unusual words are shaded, and the one that was tapped: with
  /// its place in the body, so that its meaning never covers it.
  bool _meanings = false;
  (MushafWordMeaning, Rect)? _openedWord;

  /// The card that tells what the colours of tajweed mean.
  bool _colourKey = false;
  final GlobalKey _bodyKey = GlobalKey();

  MushafBooks? _books;
  Orientation? _orientation;
  int _pageRevision = 0;

  List<double>? _cachedPageOffsets;
  double? _cachedOffsetWidth;
  MushafCatalog? _cachedOffsetCatalog;

  // The footer of the page number. In landscape it grows with the width, just
  // like the page above it.
  static const double _portraitNumberHeight = 26;
  double get _landscapeNumberHeight => _pageWidth * 0.035;

  double _pageHeight(int page) =>
      _pageArtworkHeight(page) + _landscapeNumberHeight;

  /// The page number, the same on every page, and beside it what the Mushaf
  /// prints in the margin.
  Widget _fitPageNumber(int page, Color foreground) {
    final mark = _fullEdition ? mushafSideMark(page) : null;
    return IgnorePointer(
      child: SizedBox(
        key: ValueKey('mushaf-fit-page-number-$page'),
        height: _orientation == Orientation.landscape
            ? _landscapeNumberHeight : _portraitNumberHeight,
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            Expanded(child: mark == null ? const SizedBox.shrink() : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                key: ValueKey('mushaf-side-mark-$page'),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: AppColors.emerald.withValues(alpha: .22),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(mark, style: TextStyle(
                  color: foreground, fontFamily: AppFonts.sacred, fontSize: 14.5, height: 1.5,
                )),
              ),
            )),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Semantics(
                  label: '\u0635\u0641\u062d\u0629 $page',
                  excludeSemantics: true,
                  child: Text(arabicDigits(page), style: TextStyle(
                    color: foreground, fontFamily: AppFonts.sacred,
                    fontSize: 17, height: 1.2,
                  )),
                ),
              ),
            ),
            const Expanded(child: SizedBox.shrink()),
          ]),
        ),
      ),
    );
  }

  // Older builds saved offsets with no landscape footer. Convert that
  // coordinate before jumping, retaining the original position in the page.
  double _legacyFitOffset(double offset) {
    var remaining = offset;
    for (var page = 1; page < _pageCount; page++) {
      final height = _pageArtworkHeight(page);
      if (remaining < height - 0.000001) {
        return offset + (page - 1) * _landscapeNumberHeight;
      }
      remaining -= height;
    }
    return offset + (_pageCount - 1) * _landscapeNumberHeight;
  }

  double _pageArtworkHeight(int page) {
    final canvas = _fitBounds(page).size;
    return _pageWidth * canvas.height / canvas.width;
  }

  List<double> _pageOffsets() {
    final catalog = _catalog;
    final cached = _cachedPageOffsets;

    if (cached != null &&
        _cachedOffsetWidth == _pageWidth &&
        identical(_cachedOffsetCatalog, catalog)) {
      return cached;
    }

    final offsets = List<double>.filled(_pageCount + 1, 0);

    for (var page = 1; page <= _pageCount; page++) {
      offsets[page] = offsets[page - 1] + _pageHeight(page);
    }

    _cachedOffsetWidth = _pageWidth;
    _cachedOffsetCatalog = catalog;
    _cachedPageOffsets = offsets;

    return offsets;
  }

  double _pageOffset(int page) {
    final index = (page - 1).clamp(0, _pageCount);
    return _pageOffsets()[index];
  }

  int _pageAtOffset(double offset) {
    final offsets = _pageOffsets();

    var low = 1;
    var high = _pageCount;

    while (low < high) {
      final middle = (low + high) ~/ 2;

      if (offset >= offsets[middle]) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }

    return low;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vertical.addListener(_trackVerticalPage);
    _restoreReading();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final player = context.read<PlayerProvider?>();
    if (player != _hifzPlayer) {
      _hifzPlayer?.hifz.removeListener(_followHifz);
      _hifzPlayer = player?..hifz.addListener(_followHifz);
      // A repetition already running is shown without moving the reader.
      _hifzTarget = _hifzPlace();
    }

    // The menu of an ayah belongs to its page, not to what opens over it.
    if (ModalRoute.isCurrentOf(context) == false) _putAyahBarAway();

    final orientation = MediaQuery.orientationOf(context);

    if (_orientation != null && _orientation != orientation) {
      final page = _page;
      _openedWord = null;

      MushafVectorView.moving = false;
      _restoringOffset = true;
      _landscapeOffsetPerWidth = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _orientation != orientation) return;

        _jumpTo(page);

        if (orientation == Orientation.landscape &&
            _vertical.hasClients &&
            _pageWidth > 0) {
          _landscapeOffsetPerWidth =
              _vertical.offset / _pageWidth;
        }

        _restoringOffset = false;
        _scheduleSave();
      });
    }

    _orientation = orientation;
  }

  // The page was once shown whole or larger than the screen as the reader chose.
  static const _oldFitKey = 'mushaf_reading_fit_text_v224';
  static const _oldZoomKey = 'mushaf_preferred_zoom';

  /// Where the reader was in landscape. A place kept on a page of another size
  /// would be wrong on this one: the reader is then taken to the page itself.
  double? _savedOffset(SharedPreferences preferences, Map<String, dynamic>? position) {
    final fitted = position?['fitFooterVersion'] == 2 ||
        preferences.getBool(_oldFitKey) == true &&
            (preferences.getDouble(_oldZoomKey) ?? 1) <= 1.001;
    return fitted ? (position?['landscapeOffsetPerWidth'] as num?)?.toDouble() : null;
  }

  Future<void> _restoreReading() async {
    final revision = _pageRevision;
    final preferences = await (widget.preferencesLoader?.call() ??
        SharedPreferences.getInstance());
    _preferences = preferences;
    Map<String, dynamic>? position;
    try {
      final raw = preferences.getString('mushaf_reading_position');
      if (raw != null) position = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) { position = null; }
    final saved = (_isKhatmaReader
        ? (widget.initialKhatmaPage ??
            widget.initialKhatmaRangeStart ??
            1)
        : ((position?['page'] as num?)?.toInt() ??
            preferences.getInt('qcf4_last_page') ??
            1)).clamp(1, _pageCount);
    final savedOffset = _isKhatmaReader ? null : _savedOffset(preferences, position);
    _landscapeOffsetPerWidth = savedOffset;
    unawaited(preferences.remove(_oldFitKey));
    unawaited(preferences.remove(_oldZoomKey));
    if (!mounted) return;
    setState(() {
      if (_pageRevision == revision) {
        _page = saved;
        final target = widget.initialIndexTarget;

        if (!_isKhatmaReader &&
            target != null &&
            target.page == _page &&
            _validVerseTarget(target)) {
          _selectedVerseTarget = target;
        } else if (!_isKhatmaReader &&
            position?['surah'] is int && position?['verse'] is int) {
          final restored = MushafIndexTarget(saved,
              surah: position!['surah'] as int,
              verse: position['verse'] as int);
          if (_validVerseTarget(restored)) _selectedVerseTarget = restored;
        }
      }
      if (widget.onConfirmRead != null) {
        final restoredStart = widget.initialKhatmaRangeStart;

        _khatmaRangeStart =
            _pageRevision == revision &&
                    restoredStart != null &&
                    restoredStart >= 1 &&
                    restoredStart <= _page
                ? restoredStart
                : _page;
      }
      _marks = _readMarks(preferences);
      _tajweed = preferences.getBool(mushafTajweedKey) ?? false;
      _meanings = preferences.getBool(mushafMeaningsKey) ?? false;
      if (!_appearanceChanged) {
        _appearance = savedMushafAppearance(preferences);
      }
    });
    if (MushafRemoteStore.pilotEnabled && widget.pageBuilder == null) {
      _prefetchReadingPage(_page);
    }
    unawaited(_loadBooks());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageRevision == revision) {
        if (_orientation == Orientation.landscape && savedOffset != null && savedOffset.isFinite && savedOffset >= 0 && _vertical.hasClients) {
          _restoringOffset = true;
          final storedPixels = savedOffset * _pageWidth;
          final restoredPixels = position?['fitFooterVersion'] == null
              ? _legacyFitOffset(storedPixels) : storedPixels;
          _vertical.jumpTo(restoredPixels.clamp(0, _lastOffset));
          if (_pageWidth > 0) {
            _landscapeOffsetPerWidth = _vertical.offset / _pageWidth;
          }
          _restoringOffset = false;
        } else {
          _jumpTo(saved);
        }
        _saveKhatmaSession();
      }
    });
  }

  /// Where the pages end. The list only guesses it from the pages it has built,
  /// and the short opening pages make that guess fall short.
  double get _lastOffset => !_fullEdition
      ? _vertical.position.maxScrollExtent
      : math.max(0, _pageOffsets().last - _vertical.position.viewportDimension);

  void _jumpTo(int page) {
    if (_orientation == Orientation.landscape && _vertical.hasClients) {
      _vertical.jumpTo(_pageOffset(page).clamp(0, _lastOffset));
    } else if (_pages.hasClients) {
      _pages.jumpToPage(page - 1);
    }
  }

  void _changePage(int page, {bool discontinuous = false}) {
    if (_confirmingRead) return;
    final start = _khatmaRangeStart;

    if (widget.onConfirmRead != null && start != null) {
      if (discontinuous ||
          (page - _page).abs() > 1 ||
          page < start) {
        _khatmaRangeStart = page;
      }
    }

    if (_page == page) {
      if (discontinuous && start != _khatmaRangeStart) {
        _saveKhatmaSession();
      }
      return;
    }
    _pageRevision++;
    setState(() {
      _page = page;
      _selectedVerseTarget = null;
      _openedWord = null;
    });
    if (MushafRemoteStore.pilotEnabled && widget.pageBuilder == null) {
      _prefetchReadingPage(page);
    }
    _scheduleSave();
    _saveKhatmaSession();
  }

  void _trackVerticalPage() {
    if (_confirmingRead ||
        _orientation != Orientation.landscape ||
        !_vertical.hasClients ||
        _restoringOffset) {
      return;
    }

    if (_pageWidth > 0) {
      _landscapeOffsetPerWidth =
          _vertical.offset / _pageWidth;
    }

    final middle =
        _vertical.offset + _viewportHeight / 2;

    final page = _pageAtOffset(middle);

    _changePage(page);
    _scheduleSave();
  }

  void _saveKhatmaSession() {
    final callback = widget.onReadingSessionChanged;
    final first = _khatmaRangeStart;
    final current = _page;

    if (callback == null ||
        first == null ||
        first > current ||
        _confirmingRead) {
      return;
    }

    final revision = ++_khatmaSaveRevision;
    _khatmaSessionDirty = true;

    unawaited(() async {
      try {
        await callback(first, current);

        if (revision == _khatmaSaveRevision) {
          _khatmaSessionDirty = false;
        }
      } catch (_) {
        if (revision == _khatmaSaveRevision) {
          _khatmaSessionDirty = true;
        }

        debugPrint('Khatma session save failed; retry pending.');
      }
    }());
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), _saveReadingPosition);
  }

  void _saveReadingPosition() {
    if (_isKhatmaReader) return;
    final prefs = _preferences;
    if (prefs == null) return;
    final position = <String, Object>{'page': _page};
    final selected = _selectedVerseTarget;
    if (selected != null && selected.page == _page && _validVerseTarget(selected)) {
      position['surah'] = selected.surah!;
      position['verse'] = selected.verse!;
    }
    if (_orientation == Orientation.landscape && _landscapeOffsetPerWidth != null) {
      position['landscapeOffsetPerWidth'] = _landscapeOffsetPerWidth!;
      position['fitFooterVersion'] = 2;
    }
    prefs.setString('mushaf_reading_position', jsonEncode(position));
    prefs.setInt('qcf4_last_page', _page);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _saveTimer?.cancel();
      _saveReadingPosition();

      if (_khatmaSessionDirty) {
        _saveKhatmaSession();
      }
    }
  }

  Map<MushafMark, MushafIndexTarget> _readMarks(SharedPreferences prefs) => {
        for (final mark in MushafMark.values)
          if (mark.read(prefs, _catalog) case final place?) mark: place,
      };

  Future<void> _writeMark(MushafMark mark, MushafIndexTarget? place) async {
    final prefs = _preferences;

    if (!mounted ||
        prefs == null ||
        _bookmarkBusy ||
        _confirmingRead) {
      return;
    }

    setState(() => _bookmarkBusy = true);

    try {
      await mark.write(prefs, place);

      if (!mounted) return;

      final onPage = !_isKhatmaReader && place?.page == _page && place?.verse != null;
      setState(() {
        _marks = _readMarks(prefs);
        if (onPage) _selectedVerseTarget = place;
      });

      if (onPage) _saveReadingPosition();

      _bookmarkNotice(
        place == null
            ? 'حُذف فاصل ${mark.label(prefs)}'
            : 'وُضع فاصل ${mark.label(prefs)}',
        done: true,
      );
    } catch (_) {
      if (mounted) {
        _bookmarkNotice('تعذر حفظ الفاصل، حاول مرة أخرى.');
      }
    } finally {
      if (mounted) {
        setState(() => _bookmarkBusy = false);
      }
    }
  }

  Future<void> _openMarks() async {
    final prefs = _preferences;
    if (prefs == null) return;
    final selected = _selectedVerseTarget;
    final choice = await showMushafMarks(
      context,
      prefs: prefs,
      catalog: _catalog,
      here: selected != null && selected.page == _page && _validVerseTarget(selected)
          ? MushafIndexTarget(_page, surah: selected.surah, verse: selected.verse)
          : MushafIndexTarget(_page),
    );
    if (!mounted) return;
    if (choice == null) {
      // A marker may have another colour now.
      setState(() {});
      return;
    }

    switch (choice.action) {
      case MushafMarkAction.open:
        _openIndexTarget(choice.place!);
      case MushafMarkAction.delete:
        await _writeMark(choice.mark, null);
      case MushafMarkAction.place:
        await _writeMark(choice.mark, choice.place);
    }
  }

  MushafIndexTarget? _hifzPlace() {
    final ayah = _hifzPlayer?.hifz.value?.ayah;
    final surah = _hifzPlayer?.hifz.value?.surah;
    if (ayah == null || surah == null) return null;
    for (final entry in _catalog.pages) {
      if (entry.ranges.any((range) => range.surah == surah &&
          ayah >= range.firstVerse && ayah <= range.lastVerse)) {
        return MushafIndexTarget(entry.page, surah: surah, verse: ayah);
      }
    }
    return null;
  }

  /// Turns the page with the recitation, unless the reader has left it.
  void _followHifz() {
    if (!mounted) return;
    final before = _hifzTarget;
    final target = _hifzPlace();
    if (!_openHifzPage && before?.surah == target?.surah && before?.verse == target?.verse) return;
    final follow = _openHifzPage || before == null || before.page == _page;
    _openHifzPage = false;
    setState(() => _hifzTarget = target);
    if (target == null || target.page == _page || _confirmingRead || !follow) return;
    _changePage(target.page, discontinuous: target.page != _page + 1);
    _jumpTo(target.page);
  }

  Future<void> _openHifzSetup({int? surah, int? verse, HifzPlan? current, bool listen = false}) async {
    final prefs = _preferences;
    if (prefs == null || widget.onRepeat == null) return;
    final selected = _selectedVerseTarget;
    final range = _entry(_page).ranges.first;
    final usesSelected = selected != null && selected.page == _page && _validVerseTarget(selected);
    final plan = await showHifzSetup(
      context,
      catalog: _catalog,
      prefs: prefs,
      surah: surah ?? (usesSelected ? selected.surah! : range.surah),
      verse: verse ?? (usesSelected ? selected.verse! : range.firstVerse),
      current: current,
      listen: listen,
    );
    if (plan == null || !mounted) return;
    _openHifzPage = true;
    final message = await widget.onRepeat!(plan);
    _openHifzPage = false;
    if (mounted && message != null) _bookmarkNotice(message);
  }

  bool get _isKhatmaReader =>
      widget.onReadingSessionChanged != null &&
      widget.onConfirmRead != null &&
      widget.onExit != null;

  Future<void> _requestExit() async {
    if (_confirmingRead) return;

    final first = _khatmaRangeStart;

    if (!_isKhatmaReader ||
        first == null ||
        first > _page) {
      widget.onExit?.call();
      return;
    }

    await _confirmRead(exiting: true);
  }

  Future<void> _confirmRead({bool exiting = false}) async {
    if (_confirmingRead ||
        widget.onConfirmRead == null ||
        _khatmaRangeStart == null) {
      return;
    }

    final page = _page;
    final revision = _pageRevision;
    final anchor = _khatmaRangeStart!;
    final first = anchor > page ? page : anchor;
    final partial = widget.onConfirmPartialRead;
    final canConfirmPrevious =
        partial != null && first < page;

    var leave = false;

    setState(() => _confirmingRead = true);

    try {
      if (_orientation == Orientation.landscape &&
          _vertical.hasClients) {
        _vertical.jumpTo(
          _vertical.offset.clamp(
            0.0,
            _vertical.position.maxScrollExtent,
          ),
        );
      } else if (_pages.hasClients) {
        _pages.jumpToPage(page - 1);
      }

      final choice = await showDialog<int>(
        context: context,
        builder: (dialogContext) => AppDialog(
          icon: Icons.auto_stories_outlined,
          title: exiting
              ? 'قبل أن تغادر'
              : 'تسجيل تقدم القراءة',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                first == page
                    ? 'هل أتممت قراءة الصفحة $page؟'
                    : 'هل أتممت قراءة الصفحات من $first إلى $page؟',
                key: const ValueKey('khatma_range_summary'),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 8),

              Text(
                'الصفحة الحالية: $page',
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 20),

              FilledButton(
                key: ValueKey(
                  exiting
                      ? 'khatma_confirm_exit'
                      : 'khatma_confirm_range',
                ),
                onPressed: () =>
                    Navigator.pop(dialogContext, 1),
                child: Text(
                  exiting
                      ? 'تأكيد حتى صفحة $page والخروج'
                      : 'أتممت القراءة حتى صفحة $page',
                  textAlign: TextAlign.center,
                ),
              ),

              if (canConfirmPrevious) ...[
                const SizedBox(height: 8),

                OutlinedButton(
                  key: ValueKey(
                    exiting
                        ? 'khatma_confirm_partial_exit'
                        : 'khatma_confirm_partial_range',
                  ),
                  onPressed: () =>
                      Navigator.pop(dialogContext, 3),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          exiting
                              ? 'تأكيد حتى صفحة ${page - 1} والخروج'
                              : 'أتممت الصفحات السابقة فقط',
                          textAlign: TextAlign.center,
                        ),
                        if (!exiting)
                          Text(
                            'حتى صفحة ${page - 1}',
                            textAlign: TextAlign.center,
                          ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 8),

              if (exiting) ...[
                TextButton(
                  key: const ValueKey(
                    'khatma_exit_without_confirmation',
                  ),
                  onPressed: () =>
                      Navigator.pop(dialogContext, 2),
                  child: const Text(
                    'الخروج دون تأكيد',
                  ),
                ),

                TextButton(
                  key: const ValueKey(
                    'khatma_continue_reading',
                  ),
                  onPressed: () =>
                      Navigator.pop(dialogContext, 0),
                  child: const Text('مواصلة القراءة'),
                ),
              ] else
                TextButton(
                  key: const ValueKey(
                    'khatma_cancel_range',
                  ),
                  onPressed: () =>
                      Navigator.pop(dialogContext, 0),
                  child: const Text('إلغاء'),
                ),
            ],
          ),
        ),
      );

      if (!mounted || _pageRevision != revision) {
        return;
      }

      if (exiting && choice == 2) {
        // Explicit exit must preserve the pending session.
        await widget.onReadingSessionChanged!(
          first,
          page,
        );

        if (mounted && _pageRevision == revision) {
          _khatmaSaveRevision++;
          _khatmaSessionDirty = false;
          leave = true;
        }
      } else if (choice == 1 || choice == 3) {
        final String message;

        if (choice == 3) {
          if (partial == null || first >= page) return;

          // Save only completed previous pages.
          // Keep the current page as the pending session.
          message = await partial(
            first,
            page - 1,
            page,
          );
        } else {
          message = await widget.onConfirmRead!(
            first,
            page,
          );
        }

        if (mounted) {
          if (_pageRevision == revision) {
            _khatmaRangeStart =
                choice == 3 ? page : page + 1;

            _khatmaSaveRevision++;
            _khatmaSessionDirty = false;
            leave = exiting;
          }

          if (!leave) {
            _bookmarkNotice(message, done: true);
          }
        }
      }
    } catch (_) {
      if (mounted) {
        _bookmarkNotice(
          'تعذر حفظ تقدم الختمة، حاول مرة أخرى.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _confirmingRead = false);

        if (_pageRevision != revision ||
            _khatmaSessionDirty) {
          _saveKhatmaSession();
        }
      }
    }

    if (leave && mounted) {
      widget.onExit?.call();
    }
  }

  void _bookmarkNotice(String message, {bool done = false}) {
    showAppMessage(context, message, done: done, duration: const Duration(seconds: 2));
  }

  /// Tells the pages when they move, so that nothing heavy runs meanwhile.
  Widget _followMotion(Widget child) => NotificationListener<ScrollNotification>(
        onNotification: (event) {
          if (event.depth != 0) return false;
          if (event is ScrollStartNotification) {
            MushafVectorView.moving = true;
            // The word moves away from under its meaning.
            _closeWord();
          }
          if (event is ScrollEndNotification) MushafVectorView.moving = false;
          return false;
        },
        child: child,
      );

  /// The place and its own actions, and apart from them the reading tools:
  /// listening, highlighting and what the page shows. They stand at the foot,
  /// under the thumb, and beside the place where the screen is low.
  ({Widget heading, Widget tools}) _toolbar(
      Color paper, Color foreground, bool dark, bool landscape) {
    final button = IconButton.styleFrom(
      foregroundColor: foreground,
      disabledForegroundColor: foreground.withValues(alpha: .35),
      fixedSize: const Size.square(42),
      minimumSize: const Size.square(42),
      padding: EdgeInsets.only(top: _rise(landscape).reach),
      iconSize: 23,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final line = foreground.withValues(alpha: .14);
    const toolHeight = 36.0;
    // What is switched on is filled: green on a light page, gold on a dark one.
    final onFill = dark ? AppColors.softGold : AppColors.forestGreen;
    final onInk = dark ? AppColors.forestGreen : AppColors.softGold;
    ButtonStyle toolStyle([bool on = false]) => TextButton.styleFrom(
      foregroundColor: on ? onInk : foreground,
      disabledForegroundColor: foreground.withValues(alpha: .35),
      backgroundColor: on ? onFill : dark ? const Color(0x12ffffff) : const Color(0xbfffffff),
      minimumSize: const Size(0, toolHeight),
      maximumSize: const Size.fromHeight(toolHeight),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: on ? onFill : line),
      ),
    );
    final tool = toolStyle();
    Widget toolChild(Widget icon, String text, [bool on = false]) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min, spacing: 4, children: [
          IconTheme.merge(data: const IconThemeData(size: 17), child: icon),
          Text(text, style: TextStyle(fontSize: 14, height: 1.3, color: on ? onInk : foreground,
              fontWeight: on ? FontWeight.w700 : null)),
        ]),
    );
    Widget toggle(String tip, String label, Widget icon, bool on, ValueChanged<bool> change) => Tooltip(
      message: tip,
      child: Semantics(toggled: on, child: TextButton(
        style: toolStyle(on),
        onPressed: _preferences == null ? null : () => change(!on),
        child: toolChild(icon, label, on),
      )),
    );
    final tajweed = toggle('تلوين التجويد', 'التجويد', const _TajweedSign(), _tajweed, _setTajweed);
    final meanings = !_fullEdition ? null : toggle('تظليل الكلمات الغريبة، ومعناها عند الضغط',
        'معاني الكلمات', const Icon(Icons.menu_book_rounded), _meanings, _setMeanings);
    final listen = Tooltip(message: 'استمع للسورة', child: TextButton(
      style: tool,
      child: toolChild(const MushafAudioIcon(), 'استمع'),
      onPressed: widget.onListen == null ? null : () async {
        final ranges = _entry(_page).ranges;
        final repeat = widget.onRepeat != null && _preferences != null;
        // Zero stands for repeating ayahs, and -1 for hearing a range.
        final number = ranges.length == 1 && !repeat ? ranges.first.surah :
            await showModalBottomSheet<int>(
              context: context,
              showDragHandle: true,
              builder: (context) => SafeArea(child: ListView(
                shrinkWrap: true,
                children: [
                  if (repeat)
                    ListTile(
                      leading: const Icon(Icons.linear_scale_rounded),
                      title: const Text('استمع لنطاق'),
                      subtitle: const Text('من أي سورة وآية إلى أي سورة وآية'),
                      onTap: () => Navigator.pop(context, -1)),
                  if (repeat)
                    ListTile(
                      leading: const Icon(Icons.repeat_rounded),
                      title: const Text('كرّر للحفظ'),
                      subtitle: const Text('اختر الآيات واسمعها أكثر من مرة'),
                      onTap: () => Navigator.pop(context, 0)),
                  for (final range in ranges)
                    ListTile(
                      leading: repeat ? const Icon(Icons.headphones_outlined) : null,
                      title: Text('${repeat ? 'استمع إلى ' : ''}سورة ${range.name}'),
                      onTap: () => Navigator.pop(context, range.surah)),
                ],
              )),
            );
        if (!mounted || number == null) return;
        if (number <= 0) return _openHifzSetup(listen: number < 0);
        final error = await widget.onListen!(number);
        if (mounted && error != null) {
          showAppMessage(context, error);
        }
      },
    ));
    final search = IconButton(
      tooltip: 'البحث والفهرس', style: button, icon: const Icon(Icons.search_rounded),
      onPressed: () async {
        final target = await showMushafIndex(
          context,
          catalog: _catalog,
          verseLoader: widget.verseLoader,
        );

        if (target != null && mounted) {
          _openIndexTarget(target);
        }
      },
    );
    final pen = !_reviewMarksEnabled ? null : Tooltip(message: 'قلم التظليل', child: TextButton(
        style: tool,
        child: toolChild(const Icon(Icons.edit_outlined), 'ظلّل'),
        onPressed: _preferences == null ? null : () => setState(() {
          _reviewPen = !_reviewPen;
          _reviewEraser = false;
          _openedWord = null;
          _colourKey = false;
          if (_reviewPen) {
            _reviewStore ??= MushafReviewMarkStore(_preferences!);
            _reviewCurrent ??= {for (final mark in _reviewStore!.read()) mark.id: mark};
            final savedColor = _preferences!.getString(_reviewColorKey);
            _reviewColor = switch (savedColor) {
              'green' => MushafReviewColor.green,
              'pink' => MushafReviewColor.pink,
              _ => MushafReviewColor.gold,
            };
          }
        }),
      ));
    final onPage = _marks.entries.where((mark) => mark.value.page == _page).firstOrNull;
    final bookmark = IconButton(
      tooltip: 'فواصل المصحف',
      style: button,
      onPressed: _bookmarkBusy || _confirmingRead || _preferences == null ? null : _openMarks,
      // Filled on a page that has a marker, in the colour of that marker.
      icon: Icon(onPage == null ? Icons.bookmark_border : Icons.bookmark,
          color: onPage?.key.color(_preferences!)),
    );
    final look = IconButton(
      tooltip: 'لون المصحف',
      style: button,
      onPressed: () async {
        final selected = await showMushafAppearancePicker(context, _appearance);
        if (selected == null || !mounted) return;
        setState(() { _appearanceChanged = true; _appearance = selected; });
        _prefetchReadingPage(_page);
        await MushafAppearancePreferences().write(selected);
      },
      icon: DayNightSign(ink: foreground),
    );
    final target = _selectedVerseTarget;
    final verse = target != null && target.page == _page && _validVerseTarget(target)
        ? target.verse
        : null;
    final place = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(children: [
        Text(_readingHeading.split(' · ').first,
            style: TextStyle(fontFamily: AppFonts.title, fontSize: 21, height: 1.3,
                fontWeight: FontWeight.w700, color: foreground)),
        const SizedBox(width: 10),
        Container(
          key: const ValueKey('mushaf-page-chip'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: foreground.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text('صفحة $_page${verse == null ? '' : ' · الآية $verse'}',
              style: TextStyle(fontSize: 12.5, color: foreground)),
        ),
      ]),
    );
    // The first of the tools, and the one that is always green.
    final recite = widget.onRecitePage == null || _hifzTarget != null ? null : Tooltip(
      message: 'سمّع من المصحف',
      child: TextButton(
        style: toolStyle().copyWith(
          backgroundColor: const WidgetStatePropertyAll(AppColors.forestGreen),
          side: const WidgetStatePropertyAll(BorderSide(color: AppColors.goldAccent, width: 1.3)),
        ),
        onPressed: _recitePage,
        child: const FittedBox(fit: BoxFit.scaleDown, child: Row(spacing: 3, children: [
          Icon(Icons.mic_rounded, size: 18, color: AppColors.softGold),
          Text('سمّع', style: TextStyle(fontSize: 14, height: 1.3,
              fontWeight: FontWeight.w700, color: Colors.white)),
        ])),
      ),
    );
    final tools = Row(spacing: 5, children: [
      for (final (item, width) in [
        (recite, 15), (listen, 16), (pen, 13), (tajweed, 18), (meanings, 26),
      ])
        if (item != null) Expanded(flex: width, child: item),
    ]);
    final safe = MediaQuery.paddingOf(context);
    final (:lift, :reach) = _rise(landscape);
    final row = landscape ? 43.0 : safe.top > 40 ? 33.0 : 30.0;
    final heading = Material(
      key: _toolbarKey,
      color: paper,
      elevation: landscape ? 5 : 0,
      shadowColor: dark ? Colors.black : const Color(0x8014503f),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(landscape ? 24 : 0)),
        // A shadow cannot be seen on a dark page.
        side: dark && landscape ? BorderSide(color: line) : BorderSide.none,
      ),
      child: LayoutBuilder(builder: (context, box) {
        final wide = landscape && box.maxWidth >= 720;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(height: row + reach, child: Row(children: [
              IconButton(
                onPressed: widget.onExit == null ? null : _requestExit,
                style: button,
                icon: const Icon(Icons.arrow_back),
                tooltip: 'رجوع',
              ),
              const SizedBox(width: 4),
              Expanded(child: Padding(
                padding: EdgeInsets.only(top: reach),
                child: Align(alignment: AlignmentDirectional.centerStart, child: place),
              )),
              if (wide && !_reviewPen) ...[
                SizedBox(width: math.min(520, box.maxWidth - 345), child: tools), const SizedBox(width: 8),
              ],
              look,
              search,
              bookmark,
            ])),
            if (_reviewPen) Wrap(alignment: WrapAlignment.center, children: [
              for (final item in const [
                (MushafReviewColor.gold, Color(0xffe8c34b), 'أصفر ذهبي'),
                (MushafReviewColor.green, Color(0xffa8d5a2), 'أخضر'),
                (MushafReviewColor.pink, Color(0xffe5a1a1), 'وردي'),
              ])
                IconButton(tooltip: item.$3, icon: Icon(
                  _reviewColor == item.$1 && !_reviewEraser ? Icons.check_circle : Icons.circle,
                  color: item.$2), onPressed: () {
                  setState(() { _reviewColor = item.$1; _reviewEraser = false; });
                  unawaited(_preferences!.setString(_reviewColorKey, item.$1.name));
                }),
              TextButton.icon(onPressed: () => setState(() => _reviewEraser = false),
                icon: Icon(Icons.edit, color: !_reviewEraser ? const Color(0xffb98a2e) : foreground),
                label: const Text('قلم')),
              TextButton.icon(onPressed: () => setState(() => _reviewEraser = true),
                icon: Icon(Icons.auto_fix_off, color: _reviewEraser ? const Color(0xffb98a2e) : foreground),
                label: const Text('ممحاة')),
              TextButton.icon(onPressed: _reviewUndo.isEmpty ? null : _undoReviewStroke,
                icon: const Icon(Icons.undo), label: const Text('تراجع')),
              TextButton(onPressed: () => setState(() { _reviewPen = false; _reviewEraser = false; }),
                child: const Text('تم')),
            ])
            else if (landscape) ...[
              if (!wide) Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: tools,
              ),
              const MushafAudioControls(),
            ],
          ]),
        );
      }),
    );
    return (heading: heading, tools: tools);
  }

  /// How far the heading rises into the safe area, which is deeper than it
  /// needs, and how far above it its buttons can still be touched.
  ({double lift, double reach}) _rise(bool landscape) {
    final top = MediaQuery.paddingOf(context).top;
    if (landscape) return (lift: 0, reach: 0);
    // It ends just where the page begins, so that no line is below it.
    final lift = top > 40 ? 9.0 : top >= 20 ? 6.0 : 0.0;
    return (lift: lift, reach: math.min(9, top - lift));
  }

  void _measureToolbar() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final (:lift, :reach) = _rise(_orientation == Orientation.landscape);
      final height = _toolbarKey.currentContext?.size?.height;
      if (height != null) _toolbarHeight = height - lift - reach;
      _placePage();
    });
  }

  /// Where the page begins. The toolbar comes and goes over it, so nothing in
  /// it moves. Only the pen, which must reach the first line, puts it below.
  static const double _restingTop = 24;
  double _pageTop = _restingTop;
  bool _movingPage = false;

  void _placePage() {
    final top = _reviewPen ? _toolbarHeight : _restingTop;
    if (_movingPage || (top - _pageTop).abs() <= .5) return;
    void apply() => setState(() { _pageTop = top; _openedWord = null; });
    final drawing = _preparePage(_viewportHeight + _pageTop - top);
    if (drawing == null) return apply();
    _movingPage = true;
    // The lines take their new places in one frame, already drawn.
    unawaited(drawing
        .timeout(const Duration(milliseconds: 700), onTimeout: () {})
        .whenComplete(() {
      _movingPage = false;
      if (!mounted) return;
      apply();
      _measureToolbar();
    }));
  }

  Future<void>? _preparePage(double height) {
    if (_orientation == Orientation.landscape ||
        _pageWidth <= 1 || (_page > 2 && MushafLines.of(_page) == null)) return null;
    return MushafVectorView.prepare(
      'assets/mushaf-vector/${_page.toString().padLeft(3, '0')}.aiz',
      readingBounds: _fitBounds(_page), size: Size(_pageWidth, height));
  }

  void _toggleControls() {
    if (_confirmingRead ||
        _restoringOffset) {
      return;
    }
    // What is open over the page is put away first.
    if (_openedWord != null || _colourKey) return _closeWord();
    if (_ayahBar case final bar?) return bar.close();
    setState(() => _showControls = !_showControls);
  }

  void _setTajweed(bool value) {
    if (!mounted || _tajweed == value) return;
    if (value) _ayahBar?.close();
    setState(() {
      _tajweed = _colourKey = value;
      if (value) _openedWord = null;
    });
    unawaited(_preferences?.setBool(mushafTajweedKey, value));
  }

  void _setMeanings(bool value) {
    if (!mounted || _meanings == value) return;
    setState(() { _meanings = value; _openedWord = null; _colourKey = false; });
    unawaited(_preferences?.setBool(mushafMeaningsKey, value));
    if (value) {
      unawaited(_loadBooks().then((books) {
        if (books == null && mounted) _bookmarkNotice('تعذر فتح معاني الكلمات الآن');
      }));
    }
  }

  /// The books are read when the Mushaf opens, so the first tap finds them.
  Future<MushafBooks?> _loadBooks() async {
    if (_books != null) return _books;
    if (widget.pageBuilder != null && widget.booksLoader == null) return null;
    try {
      final books = await (widget.booksLoader ?? MushafBooks.load)();
      if (mounted) setState(() => _books = books);
      return books;
    } catch (_) {
      return null;
    }
  }

  void _openWord(int page, MushafWordMeaning word, Rect place) {
    final body = _bodyKey.currentContext?.findRenderObject();
    if (page != _page && _orientation != Orientation.landscape || body is! RenderBox) return;
    _ayahBar?.close();
    setState(() {
      _colourKey = false;
      _openedWord = _openedWord?.$1 == word ? null
          : (word, body.globalToLocal(place.topLeft) & place.size);
      // The tools would lie over the word or over its meaning.
      if (_openedWord != null && !_reviewPen) _showControls = false;
    });
  }

  void _closeWord() {
    if ((_openedWord != null || _colourKey) && mounted) {
      setState(() { _openedWord = null; _colourKey = false; });
    }
  }

  /// What the colours mean, above the button that puts them on.
  Widget _colourCard(BuildContext outside, bool dark, EdgeInsets safe) => Padding(
    padding: EdgeInsets.fromLTRB(9 + safe.left, 0, 9 + safe.right, 8),
    child: ConstrainedBox(
      constraints: BoxConstraints(
          maxWidth: 560, maxHeight: math.max(120, MediaQuery.sizeOf(outside).height - safe.vertical - 125)),
      // Words to read, so they follow the size chosen for the app.
      child: MediaQuery(
        data: MediaQuery.of(outside),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          builder: (context, shown, card) => Opacity(opacity: shown,
              child: Transform.translate(offset: Offset(0, (1 - shown) * 10), child: card)),
          child: MushafTajweedCard(darkPage: dark, onClose: _closeWord),
        ),
      ),
    ),
  );

  /// Its meaning, at the foot of the page or at its head, never over the word.
  Widget _wordCard(BuildContext outside, Size body, bool landscape) {
    final (word, place) = _openedWord!;
    final top = _pageTop;
    final bottom = landscape ? 0.0 : _portraitNumberHeight;
    final above = place.top - top, below = body.height - bottom - place.bottom;
    // Below the word, unless there is no room there for what it says.
    final low = below < above && below < 130 + 30 * (word.meaning.length / 36).ceil();
    return Positioned(
      left: 12, right: 12,
      top: low ? top + 8 : null,
      bottom: low ? null : bottom + 8,
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxWidth: 560, maxHeight: math.max(96, (low ? above : below) - 18)),
          // Words to read, so they follow the size chosen for the app.
          child: MediaQuery(
            data: MediaQuery.of(outside),
            child: TweenAnimationBuilder<double>(
              key: ObjectKey(word),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              builder: (context, shown, card) => Opacity(opacity: shown,
                  child: Transform.translate(
                      offset: Offset(0, (1 - shown) * (low ? -10 : 10)), child: card)),
              child: MushafMeaningCard(word: word, onClose: _closeWord),
            ),
          ),
        ),
      ),
    );
  }

  Widget _withMeanings(Widget child, int page) => FutureBuilder<MushafMarkerGeometry>(
    future: widget.reviewMarkerForPage == null ? _markerGeometry : null,
    builder: (context, markers) {
      final appearance = normalizeMushafAppearance(_appearance);
      return MushafMeaningOverlay(
        page: page,
        markerPage: widget.reviewMarkerForPage?.call(page) ?? markers.data?.pages[page],
        // The pen has shades of its own, so these make room for them.
        words: !_meanings || _reviewPen ? const [] : _books?.words[page] ?? const [],
        readingBounds: _fitBounds(page),
        opened: _openedWord?.$1,
        dark: appearance == MushafAppearance.emerald || appearance == MushafAppearance.black,
        inkLoader: widget.reviewGeometryLoader,
        onTap: (word, place) => _openWord(page, word, place),
        child: child,
      );
    });

  /// The ayah [step] away from another one, on its page.
  MushafIndexTarget? _ayahBeside(MushafIndexTarget ayah, int step) {
    final ranges = [
      for (var page = ayah.page - 1; page <= ayah.page + 1; page++)
        for (final range in _catalog.page(page)?.ranges ?? const <MushafVerseRange>[]) (page, range),
    ];
    final at = ranges.indexWhere((item) => item.$1 == ayah.page && item.$2.surah == ayah.surah &&
        ayah.verse! >= item.$2.firstVerse && ayah.verse! <= item.$2.lastVerse);
    if (at < 0) return null;
    final (page, range) = ranges[at];
    final verse = ayah.verse! + step;
    if (verse >= range.firstVerse && verse <= range.lastVerse) {
      return MushafIndexTarget(page, surah: range.surah, verse: verse);
    }
    if (at + step < 0 || at + step >= ranges.length) return null;
    final (nextPage, next) = ranges[at + step];
    return MushafIndexTarget(nextPage, surah: next.surah, verse: step > 0 ? next.firstVerse : next.lastVerse);
  }

  void _openTafsir(MushafBooks books, MushafIndexTarget ayah) {
    unawaited(showMushafTafsir(
      context,
      books: books,
      ayah: ayah,
      surahName: (ayah) => _entry(ayah.page).ranges.firstWhere((range) => range.surah == ayah.surah).name,
      next: _ayahBeside,
      onMove: (to) {
        if (!mounted || _confirmingRead) return;
        if (to.page != _page) {
          _changePage(to.page);
          _jumpTo(to.page);
        }
        setState(() => _selectedVerseTarget = to);
        _scheduleSave();
      },
    ));
  }

  @override
  void dispose() {
    if (MushafRemoteStore.pilotEnabled && widget.pageBuilder == null) {
      MushafRemoteStore.instance.stopPrefetch();
      if (const bool.fromEnvironment('MUSHAF_REMOTE_APPEARANCES')) {
        MushafRemoteAppearanceStore.instance.stopPrefetch();
      }
    }
    _saveTimer?.cancel();
    _saveReadingPosition();

    if (_khatmaSessionDirty) {
      _saveKhatmaSession();
    }

    WidgetsBinding.instance.removeObserver(this);
    _putAyahBarAway();
    _hifzPlayer?.hifz.removeListener(_followHifz);
    MushafVectorView.moving = false;
    _pagesDrawn.dispose();
    _pages.dispose();
    _vertical.removeListener(_trackVerticalPage);
    _vertical.dispose();
    super.dispose();
  }

  void _prefetchReadingPage(int page) {
    if (!mounted ||
        !MushafRemoteStore.pilotEnabled ||
        widget.pageBuilder != null) {
      return;
    }

    MushafRemoteStore.instance.prefetchAfter(page);

    if (!const bool.fromEnvironment('MUSHAF_REMOTE_APPEARANCES')) {
      return;
    }

    final theme = normalizeMushafAppearance(_appearance).name;

    final store = MushafRemoteAppearanceStore.instance;

    if (theme == 'daytime') {
      store.stopPrefetch();
    } else {
      store.prefetchAfter(page, theme);
    }
  }

  static const _markerPreviewEnabled =
      bool.fromEnvironment('MUSHAF_MARKER_PREVIEW');
  static const _ayahHighlightEnabled =
      bool.fromEnvironment('MUSHAF_AYAH_HIGHLIGHT');
  static const _reviewMarksEnabled =
      bool.fromEnvironment('MUSHAF_REVIEW_MARKS');
  MushafReviewMarkStore? _reviewStore;
  bool _reviewPen = false;
  bool _reviewEraser = false;
  static const _reviewColorKey = 'mushaf_review_pen_color_v1';
  MushafReviewColor _reviewColor = MushafReviewColor.gold;
  Map<String, MushafReviewMark>? _reviewCurrent;
  Map<String, MushafReviewMark> _strokeBefore = {};
  final Set<String> _strokeVisited = {};
  final List<Map<String, MushafReviewMark?>> _reviewUndo = [];
  Map<String, MushafReviewMark?> _strokeUndo = {};

  void _beginReviewStroke() {
    final store = _reviewStore;
    if (store == null) return;
    _reviewCurrent ??= {for (final mark in store.read()) mark.id: mark};
    _strokeBefore = Map.of(_reviewCurrent!);
    _strokeVisited.clear();
    _strokeUndo = {};
  }

  void _markReviewWord(int page, MushafReviewWordGeometry word) {
    final store = _reviewStore;
    if (!_reviewPen || store == null || !word.verified || page != _page ||
        !_strokeVisited.add(word.id)) return;
    final previous = _strokeBefore[word.id];
    if (_reviewEraser && previous == null) return;
    if (!_reviewEraser && previous?.color == _reviewColor) return;
    _strokeUndo[word.id] = previous;
    final mark = MushafReviewMark(page: page, surah: word.surah, verse: word.verse,
        word: word.word, color: _reviewColor);
    if (_reviewEraser) { _reviewCurrent?.remove(word.id); }
    else { _reviewCurrent?[word.id] = mark; }
    final future = _reviewEraser ? store.remove(word.id) : store.save(mark);
    unawaited(future.then((_) { if (mounted) setState(() {}); }).catchError((Object _) {
      if (mounted) _bookmarkNotice('تعذر حفظ علامة المراجعة');
    }));
  }

  void _endReviewStroke() {
    if (_strokeUndo.isEmpty) return;
    _reviewUndo.add(Map.of(_strokeUndo));
    if (_reviewUndo.length > 30) _reviewUndo.removeAt(0);
    _strokeUndo = {};
    if (mounted) setState(() {});
  }

  Future<void> _undoReviewStroke() async {
    final store = _reviewStore;
    if (store == null || _reviewUndo.isEmpty) return;
    final changes = _reviewUndo.removeLast();
    try {
      for (final entry in changes.entries) {
        if (entry.value == null) { _reviewCurrent?.remove(entry.key); await store.remove(entry.key); }
        else { _reviewCurrent?[entry.key] = entry.value!; await store.save(entry.value!); }
      }
      if (mounted) setState(() {});
    } catch (_) { if (mounted) _bookmarkNotice('تعذر التراجع عن التظليل'); }
  }

  Widget _withReviewOverlay(Widget child, int page) {
    if (!_reviewMarksEnabled || _preferences == null ||
        (widget.pageBuilder != null && widget.reviewGeometryLoader == null)) return child;
    final store = _reviewStore ??= MushafReviewMarkStore(_preferences!);
    final marks = store.read();
    // The shapes of the words are large. Only a page that shows or takes
    // highlights needs them.
    final needed = (_reviewPen && page == _page) || marks.any((mark) => mark.page == page);
    if (!needed) _reviewWords.remove(page);
    final words = !needed ? null : _reviewWords[page] ??=
        widget.reviewGeometryLoader?.call(page) ?? ExperimentalReviewGeometryStore.instance.load(page);
    return FutureBuilder<MushafMarkerGeometry>(future: widget.reviewMarkerForPage == null ? _markerGeometry : null,
      builder: (context, snapshot) => FutureBuilder<MushafReviewPageGeometry?>(
        future: words,
        builder: (context, words) => MushafReviewOverlay(
          page: page,
          markerPage: widget.reviewMarkerForPage?.call(page) ?? snapshot.data?.pages[page],
          geometry: words.data, marks: marks,
          readingBounds: _fitBounds(page), penEnabled: _reviewPen && page == _page,
          onStrokeStart: _beginReviewStroke, onStrokeEnd: _endReviewStroke,
          onWord: (word, point) => _markReviewWord(page, word),
          child: child)));
  }
  final Map<int, Future<MushafReviewPageGeometry?>> _reviewWords = {};

  final Set<String> _firstDrawKeys = {};

  /// Changes when a page was drawn, so only the ayah signs are built again.
  final ValueNotifier<int> _pagesDrawn = ValueNotifier(0);

  String _drawKey(BuildContext context, int page) =>
      '$page:${normalizeMushafAppearance(_appearance).name}:$_orientation';

  void _markFirstDraw(String key, int page) {
    if (!mounted || _firstDrawKeys.contains(key)) return;
    _firstDrawKeys.add(key);
    if (_firstDrawKeys.length > 8) _firstDrawKeys.remove(_firstDrawKeys.first);
    _pagesDrawn.value++;
  }

  late final Future<MushafMarkerGeometry> _markerGeometry =
      MushafMarkerGeometry.load();
  late final Future<MushafAyahGeometry> _ayahGeometry = MushafAyahGeometry.load();

  bool _openingRecital = false;

  /// The page is recited where it is. The reader comes back to the one reached.
  Future<void> _recitePage() async {
    if (_openingRecital || _confirmingRead) return;
    _openingRecital = true;
    _closeWord();
    _ayahBar?.close();
    final recital = RecitalInMushaf(_page, _appearance);
    try {
      await widget.onRecitePage!(recital);
    } finally {
      _openingRecital = false;
    }
    if (!mounted) return;
    setState(() => _showControls = false);
    if (recital.page != _page) {
      if (recital.inOrder) {
        // Read on to there, so a portion of a khatma still begins where it did.
        final step = recital.page > _page ? 1 : -1;
        while (_page != recital.page) {
          _changePage(_page + step);
        }
        _jumpTo(recital.page);
      } else {
        _openIndexTarget(MushafIndexTarget(recital.page));
      }
    }
    if (recital.message case final message?) showAppMessage(context, message);
  }

  Future<void> _selectAyah(int page, int surah, int verse) async {
    final target = MushafIndexTarget(
      page, surah: surah, verse: verse,
    );
    if (page != _page || !_validVerseTarget(target) || _bookmarkBusy) return;
    setState(() {
      _selectedVerseTarget = target;
      _openedWord = null;
      _colourKey = false;
      // Its own actions come to the foot, in the place of the tools.
      if (_orientation != Orientation.landscape) _showControls = false;
    });
    _scheduleSave();
    final books = _books ?? await _loadBooks();
    if (!mounted || page != _page || _selectedVerseTarget != target) return;
    final tafsir = books?.tafsir(surah, verse);
    final messenger = ScaffoldMessenger.of(context)..removeCurrentSnackBar();
    void then(VoidCallback action) {
      messenger.hideCurrentSnackBar();
      if (mounted && _page == page) action();
    }

    final repeat = widget.onRepeat != null;
    _ayahBarHome = messenger;
    final bar = _ayahBar = messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      clipBehavior: Clip.none,
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      // Long enough to read what it says.
      duration: Duration(seconds: tafsir == null ? 8 : 25),
      content: MushafAyahBar(
        tafsir: tafsir,
        onTafsir: tafsir == null ? null : () => then(() => _openTafsir(books!, target)),
        surah: _entry(page).ranges.firstWhere((range) => range.surah == surah).name,
        ayah: verse,
        onListen: repeat ? () => then(() => _openHifzSetup(surah: surah, verse: verse, listen: true)) : null,
        onRepeat: repeat ? () => then(() => _openHifzSetup(surah: surah, verse: verse)) : null,
        onRecite: widget.onRecite == null ? null : () => then(() => widget.onRecite!(surah, verse,
            _entry(page).ranges.firstWhere((range) => range.surah == surah).lastVerse)),
        onMark: () => then(_openMarks),
        onClose: () => then(() {
          setState(() => _selectedVerseTarget = null);
          _scheduleSave();
        }),
      ),
    ));
    unawaited(bar.closed.then((_) {
      if (_ayahBar == bar) _ayahBar = null;
    }));
  }

  /// The actions of the chosen ayah, while they are on the screen.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _ayahBar;

  ScaffoldMessengerState? _ayahBarHome;

  /// Once the frame is done, for the menu is not part of this screen.
  void _putAyahBarAway() {
    final messenger = _ayahBarHome;
    if (_ayahBar == null || messenger == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // It may have gone with the screen.
      if (messenger.mounted) _ayahBar?.close();
    });
  }

  Widget _pageContent(BuildContext context, int page) {
    final content = _rawPageContent(context, page);

    if (!_fullEdition || (widget.pageBuilder != null && widget.booksLoader == null)) {
      return _withReviewOverlay(content, page);
    }
    if (!_markerPreviewEnabled && !_ayahHighlightEnabled) {
      return _withReviewOverlay(_withMeanings(content, page), page);
    }

    final repeated = _hifzTarget?.page == page;
    final target = repeated ? _hifzTarget : _selectedVerseTarget;

    final selected = target != null &&
        target.page == page &&
        (repeated || page == _page) &&
        _validVerseTarget(target);

    Widget pageContent = content;
    if (_ayahHighlightEnabled) {
      final appearance = normalizeMushafAppearance(_appearance);
      pageContent = MushafAyahOverlay(
        page: page,
        markers: _markerGeometry,
        geometry: _ayahGeometry,
        // Internal experiment: tile readiness and polygon accuracy require iOS validation.
        ready: _ayahHighlightEnabled,
        readingBounds: _fitBounds(page),
        surah: selected ? target.surah : null,
        ayah: selected ? target.verse : null,
        dark: appearance == MushafAppearance.emerald || appearance == MushafAppearance.black,
        child: content,
      );
    }

    return _withReviewOverlay(ValueListenableBuilder<int>(
      valueListenable: _pagesDrawn,
      child: _withMeanings(pageContent, page),
      builder: (context, _, pageContent) => MushafMarkerPreview(
      page: page,
      geometry: _markerGeometry,
      surah: selected ? target.surah : null,
      verse: selected ? target.verse : null,
      readingBounds: _fitBounds(page),
      rendererReady: widget.pageBuilder != null ||
          _firstDrawKeys.contains(_drawKey(context, page)),
      onMarkerTap: (marker) => _selectAyah(page, marker.surah, marker.verse),
      child: pageContent!,
    )), page);
  }

  Widget _rawPageContent(BuildContext context, int page) {
    final drawKey = _drawKey(context, page);
    void onFirstDraw() {
      if (mounted && _drawKey(this.context, page) == drawKey) {
        _markFirstDraw(drawKey, page);
      }
    }
    return widget.pageBuilder?.call(context, page) ??
      (MushafRemoteStore.pilotEnabled
        ? MushafRemotePage(
            key: ValueKey('remote-page-$page'), page: page,
            readingBounds: _fitBounds(page),
            lineCuts: MushafLines.of(page)?.cuts, frameSides: MushafLines.of(page)?.frame,
            tajweed: _tajweed,
            appearance: normalizeMushafAppearance(_appearance).name,
             onFirstDraw: (_markerPreviewEnabled || _ayahHighlightEnabled) ? onFirstDraw : null,
          )
        : MushafVectorView(
        key: ValueKey('vector-page-$page'),
        asset: 'assets/mushaf-vector/${page.toString().padLeft(3, '0')}.aiz',
        readingBounds: _fitBounds(page),
        lineCuts: MushafLines.of(page)?.cuts, frameSides: MushafLines.of(page)?.frame,
        tajweed: _tajweed,
        appearance: normalizeMushafAppearance(_appearance).name,
        onFirstDraw: (_markerPreviewEnabled || _ayahHighlightEnabled) ? onFirstDraw : null,
      ));
  }

  Widget _portraitPage(int page) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _reviewPen ? null : _toggleControls,
        child: SizedBox.expand(child: _pageContent(context, page)),
      );

  /// What stands at the foot over the page, and comes and goes with the
  /// heading: the reading tools, what is playing, the repetition and the
  /// khatma button.
  Widget _foot(Widget tools, bool landscape, Color paper, bool dark) {
    final repeating = _hifzTarget != null && !landscape;
    final confirm = widget.onConfirmRead == null ? null : Padding(
            padding: EdgeInsets.fromLTRB(12, landscape ? 2 : 0, 12, landscape ? 2 : 6),
            child: FilledButton.icon(
              key: const ValueKey('khatma_record_progress'),
              style: FilledButton.styleFrom(
                minimumSize: Size.fromHeight(
                  landscape ? 40 : 48,
                ),
              ),
              onPressed: _confirmingRead ||
                      _khatmaRangeStart == null
                  ? null
                  : _confirmRead,
              icon: const Icon(Icons.check_circle_outline),
              label: Text('تسجيل تقدمي · صفحة $_page'),
            ),
          );
    if (landscape && confirm == null) return const SizedBox.shrink();
    return Material(
      color: paper,
      elevation: 5,
      shadowColor: dark ? Colors.black : const Color(0x8014503f),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: (dark ? Colors.white : AppColors.forestGreen).withValues(alpha: .14)),
      ),
      child: SafeArea(top: false, bottom: false, child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (!landscape) Padding(
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              tools,
              const SizedBox(height: 7),
              const MushafAudioControls(),
            ]),
          ),
        ),
        if (repeating) HifzCard(
          onSettings: widget.onRepeat == null ? null
              : () => _openHifzSetup(current: _hifzPlayer?.hifzPlan,
                  listen: _hifzPlayer?.hifzPlan?.flows ?? false),
        ),
        ?confirm,
        // The tools have some of it below them already.
        SizedBox(height: footRoom(MediaQuery.viewPaddingOf(context).bottom)
            - (landscape || repeating || confirm != null ? 0 : 7)),
      ])),
    );
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final resolved = normalizeMushafAppearance(_appearance);
    final palette = mushafNightPalettes[resolved];
    final dark = resolved == MushafAppearance.emerald || resolved == MushafAppearance.black;
    final paper = palette?.background ?? const Color(0xfff2ede1);
    final foreground = palette?.ink ?? const Color(0xff102a20);
    final bar = _toolbar(paper, foreground, dark, landscape);
    // The pen must reach the last lines too, so the foot makes way for it.
    final tools = _showControls && !_reviewPen;
    final rise = _rise(landscape), safe = MediaQuery.paddingOf(context);
    _measureToolbar();
    return AppTextSize.withoutIt(context, child: PopScope(
      canPop: !_isKhatmaReader,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isKhatmaReader) {
          unawaited(_requestExit());
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
      backgroundColor: paper,
      // The tools stand at the very foot, also over the line of the repetition.
      extendBody: true,
      // The page must not be drawn again behind a dialog with a keyboard.
      resizeToAvoidBottomInset: false,
      // One line for the repetition, in the same place with the tools or without.
      bottomNavigationBar: _hifzTarget == null ? null
          : SafeArea(top: false, child: SizedBox(height: 56, child: _QuietFade(
              shown: landscape || !tools, child: const HifzCard(compact: true)))),
      body: AbsorbPointer(
        key: const ValueKey('mushaf_confirmation_lock'),
        absorbing: _confirmingRead,
        child: Stack(children: [
        SafeArea(
        child: LayoutBuilder(builder: (_, body) => Stack(
          key: _bodyKey,
          children: [
            Positioned(
              top: _pageTop,
              bottom: landscape ? 0 : _portraitNumberHeight,
              left: 0, right: 0,
              child: LayoutBuilder(builder: (context, box) {
                _pageWidth = box.maxWidth;
                _viewportHeight = box.maxHeight;
                if (landscape) {
                  return _followMotion(ListView.builder(
                    key: const ValueKey('qcf4-landscape'),
                    controller: _vertical,
                    physics: _confirmingRead || _reviewPen
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    itemExtentBuilder: _fullEdition
                        ? (index, dimensions) => _pageHeight(index + 1)
                        : null,
                    itemCount: _pageCount,
                    // A page is longer than the screen. The whole next one is ready.
                    scrollCacheExtent: ScrollCacheExtent.pixels(
                        math.max(box.maxHeight, _pageHeight(_page))),
                    padding: EdgeInsets.zero,
                    itemBuilder: (context, index) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _reviewPen ? null : _toggleControls,
                      child: SizedBox(
                        width: box.maxWidth,
                        height: _pageHeight(index + 1),
                        child: Column(
                          children: [
                            Expanded(child: _pageContent(context, index + 1)),
                            _fitPageNumber(index + 1, foreground),
                          ],
                        ),
                      ),
                    ),
                  ));
                }
                return _followMotion(PageView.builder(
                    controller: _pages,
                    allowImplicitScrolling: true,
                    // Two pages on each side are ready for quick turning.
                    scrollCacheExtent: ScrollCacheExtent.viewport(_fullEdition ? 2 : 1),
                    reverse: false,
                    itemCount: _pageCount,
                    physics: _confirmingRead || _reviewPen
                        ? const NeverScrollableScrollPhysics()
                        : const MushafPagePhysics(),
                    onPageChanged: (index) {
                      _ayahBar?.close();
                      if (!_restoringOffset && !_confirmingRead) {
                        // A new page is read whole, without the tools over it.
                        if (index + 1 != _page && !_reviewPen) {
                          setState(() => _showControls = false);
                        }
                        _changePage(index + 1);
                      }
                    },
                    itemBuilder: (context, index) => _fullEdition
                        ? _portraitPage(index + 1)
                        : _KeepReadingPageAlive(
                            child: _portraitPage(index + 1),
                          ),
                ));
              })),
              if (!landscape)
                Positioned(
                  bottom: 0, left: 0, right: 0,
                  child: _fitPageNumber(_page, foreground),
                ),
              PositionedDirectional(
                  top: 0, start: 8, end: 8,
                  child: _QuietFade(shown: !_showControls, child: SizedBox(height: _restingTop, child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fullEdition ? 'الجزء ${_entry(_page).juz}' : 'الجزء ١', style: TextStyle(color: foreground, fontSize: 13)),
                      const SizedBox(width: 12),
                      // A page with several surahs has a long heading.
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(_readingHeading,
                          style: TextStyle(color: foreground, fontSize: 13)))),
                    ],
                  ))),
                ),
              if (_openedWord != null) _wordCard(context, body.biggest, landscape),
          ],
        )),
      ),
        // Outside the safe area, where all of their buttons can be touched.
        Positioned(
          top: safe.top - rise.lift - rise.reach,
          left: safe.left, right: safe.right,
          child: NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) { _measureToolbar(); return false; },
            child: SizeChangedLayoutNotifier(child: _QuietFade(
                shown: _showControls, slide: -1, child: bar.heading)),
          ),
        ),
        // Only the upper edge of its outline is seen.
        Positioned(left: -1, right: -1,
          // In landscape the line of the repetition stays below it.
          bottom: landscape && _hifzTarget != null ? 56 + safe.bottom : -1,
          child: _QuietFade(
            shown: tools, slide: 1, child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_colourKey) _colourCard(context, dark, safe),
              _foot(bar.tools, landscape, paper, dark),
            ]))),
      ])),
      ))));
  }
}

/// Comes and goes softly in its place. It is not there at all once it has gone.
class _QuietFade extends StatefulWidget {
  const _QuietFade({required this.shown, required this.child, this.slide = 0});
  final bool shown;

  /// The side it comes from: -1 from above, 1 from below, by its own height.
  final double slide;
  final Widget child;

  @override
  State<_QuietFade> createState() => _QuietFadeState();
}

class _QuietFadeState extends State<_QuietFade> with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(vsync: this,
      duration: Duration(milliseconds: widget.slide == 0 ? 200 : 340), value: widget.shown ? 1 : 0)
    ..addStatusListener((status) {
      if (mounted && status.isDismissed) setState(() {});
    });

  @override
  void didUpdateWidget(_QuietFade old) {
    super.didUpdateWidget(old);
    if (widget.shown != old.shown) widget.shown ? _fade.forward() : _fade.reverse();
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !widget.shown && _fade.isDismissed
      ? const SizedBox.shrink()
      : IgnorePointer(ignoring: !widget.shown,
          child: FadeTransition(
              opacity: _fade.drive(CurveTween(curve: Curves.easeOut)),
              child: widget.slide == 0 ? widget.child : SlideTransition(
                  position: _fade.drive(Tween(begin: Offset(0, widget.slide), end: Offset.zero)
                      .chain(CurveTween(curve: Curves.easeOutCubic))),
                  child: widget.child)));
}

/// Three of the colours that tajweed gives the letters.
class _TajweedSign extends StatelessWidget {
  const _TajweedSign();

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, spacing: 3, children: [
    for (final color in const [Color(0xFFF04A3E), Color(0xFF35B24A), Color(0xFF3AA9F5)])
      Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
  ]);
}

/// Turns a page as before, but it settles sooner and can be turned again at
/// once. The usual movement of Flutter is slower than that of a phone.
class MushafPagePhysics extends PageScrollPhysics {
  const MushafPagePhysics({super.parent});

  @override
  MushafPagePhysics applyTo(ScrollPhysics? ancestor) =>
      MushafPagePhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring =>
      SpringDescription.withDampingRatio(mass: .5, stiffness: 240, ratio: 1);
}

// Retain visited native views during portrait paging to avoid recreating them
// when the reader returns. The preview has at most four pages.
class _KeepReadingPageAlive extends StatefulWidget {
  const _KeepReadingPageAlive({required this.child});
  final Widget child;

  @override
  State<_KeepReadingPageAlive> createState() => _KeepReadingPageAliveState();
}

class _KeepReadingPageAliveState extends State<_KeepReadingPageAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
